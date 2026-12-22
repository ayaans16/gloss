import Foundation
import GlossCore
import GlossRetrieve

/// A question and the answer it got, for a follow-up to build on.
public struct Exchange: Hashable, Sendable {
    public let question: String
    public let answer: String

    public init(question: String, answer: String) {
        self.question = question
        self.answer = answer
    }

    public init(question: String, outcome: AnswerOutcome) {
        let answer = switch outcome {
        case .answered(let answer), .unsupported(let answer): answer.plainText
        case .notFound: "The documents don’t say."
        }
        self.init(question: question, answer: answer)
    }
}

public enum AnswerOutcome: Hashable, Sendable {
    case answered(CitedAnswer)
    /// The model wrote an answer but cited none of the passages it was given,
    /// or it contains names or numbers that aren't in them.
    case unsupported(CitedAnswer)
    case notFound
}

public enum AnswerEvent: Hashable, Sendable {
    /// What was searched for, which differs from what was asked for a
    /// follow-up, and what the search returned.
    case retrieved(question: String, RetrievalResult)
    /// The answer so far. Replaces the one before it.
    case partial(CitedAnswer)
    case finished(AnswerOutcome)
}

/// Answers a question from the user's documents: rewrite if it's a follow-up,
/// retrieve, generate, then validate the citations.
public struct AnswerEngine: Sendable {
    public struct Configuration: Hashable, Sendable {
        /// Most tokens a prompt can take up. Nil uses all the model has room
        /// for.
        public var tokenBudget: Int?

        public init() {}
    }

    public var configuration: Configuration

    private let retriever: any Retriever
    private let generator: any Generator
    private let validator = CitationValidator()

    public init(
        retriever: any Retriever,
        generator: any Generator,
        configuration: Configuration = Configuration()
    ) {
        self.retriever = retriever
        self.generator = generator
        self.configuration = configuration
    }

    public var availability: GeneratorAvailability { generator.availability }

    public func prewarm() {
        generator.prewarm(instructions: PromptBuilder.instructions)
    }

    /// Ends with `.finished`, or throws a `GeneratorError` if the model fails.
    public func answer(
        _ question: String,
        in scope: SearchScope,
        after previous: Exchange? = nil
    ) -> AsyncThrowingStream<AnswerEvent, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let outcome = try await run(question, in: scope, after: previous) { continuation.yield($0) }
                    continuation.yield(.finished(outcome))
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func run(
        _ question: String,
        in scope: SearchScope,
        after previous: Exchange?,
        report: (AnswerEvent) -> Void
    ) async throws -> AnswerOutcome {
        var question = question
        if let previous {
            question = try await FollowUpRewriter(generator: generator).standaloneQuestion(for: question, after: previous)
        }

        let result = try await retriever.retrieve(question, in: scope)
        report(.retrieved(question: question, result))
        guard result.isRelevant, !result.passages.isEmpty else { return .notFound }

        let room = generator.contextSize - generator.responseTokenLimit
        let prompt = try await PromptBuilder().prompt(
            question: question,
            passages: result.passages.map(\.passage),
            budget: min(configuration.tokenBudget ?? room, room),
            tokenCount: generator.tokenCount
        )

        let grounding = GroundingCheck(sources: prompt.sources)
        guard !grounding.isAboutSomethingElse(question) else { return .notFound }

        var latest = GlossAnswer(answer: "", citations: [], notFound: true)
        for try await answer in generator.answer(instructions: prompt.instructions, prompt: prompt.text) {
            latest = answer
            report(.partial(validator.validate(answer, sources: prompt.sources, isPartial: true)))
        }
        // A cancelled stream just ends, which would pass for a short answer.
        try Task.checkCancellation()

        let answer = validator.validate(latest, sources: prompt.sources)
        if latest.notFound || answer.plainText.isEmpty { return .notFound }
        if answer.sources.isEmpty { return .unsupported(answer) }
        guard grounding.supports(answer.plainText) else {
            return .unsupported(CitedAnswer(segments: [.text(answer.plainText)], sources: []))
        }
        return .answered(answer)
    }
}
