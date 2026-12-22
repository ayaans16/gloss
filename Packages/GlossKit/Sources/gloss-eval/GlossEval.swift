import Foundation
import GlossAnswer
import GlossCore
import GlossEmbed
import GlossIndex
import GlossRetrieve

@main
struct GlossEval {
    /// Results kept per question, so MRR can see past the top k.
    static let depth = 20

    enum EvalError: Error, CustomStringConvertible {
        case invalidQuestions([String])
        case modelUnavailable(GeneratorAvailability)

        var description: String {
            switch self {
            case .invalidQuestions(let problems):
                "The question set has problems:\n" + problems.map { "  \($0)" }.joined(separator: "\n")
            case .modelUnavailable(.appleIntelligenceOff):
                "Answers need Apple Intelligence. Turn it on in System Settings, then wait for the model to download."
            case .modelUnavailable(.modelNotReady):
                "The answer model is still downloading. Try again later."
            case .modelUnavailable:
                "This Mac can't run the answer model."
            }
        }
    }

    static func main() async {
        do {
            let options = try EvalOptions(arguments: Array(CommandLine.arguments.dropFirst()))
            if options.showsHelp {
                print(EvalOptions.usage)
            } else {
                try await run(options)
            }
        } catch {
            FileHandle.standardError.write(Data("gloss-eval: \(error)\n".utf8))
            exit(1)
        }
    }

    static func run(_ options: EvalOptions) async throws {
        let questions = try JSONDecoder().decode([EvalQuestion].self, from: Data(contentsOf: options.questions))
        try check(questions, corpus: nil)
        let generator = FoundationModelGenerator()
        if options.generatesAnswers, generator.availability != .available {
            throw EvalError.modelUnavailable(generator.availability)
        }

        let directory = FileManager.default.temporaryDirectory.appending(path: "gloss-eval-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try GlossStore(directory: directory)
        let embedder = NLContextualEmbedder()

        print("Indexing \(options.corpus.path(percentEncoded: false))…")
        let (summary, collections) = try await Corpus.index(
            options.corpus,
            into: store,
            embedder: embedder,
            chunker: options.chunker
        )
        let fileNames = Set(try await store.documents().map(\.fileName))
        try check(questions, corpus: (fileNames, Set(collections.keys)))
        print("Indexed \(summary.documents) documents and \(summary.pages) pages in \(String(format: "%.1f", summary.indexingSeconds)) s.")

        var configuration = options.configuration
        configuration.topK = max(options.configuration.topK, depth)
        let retriever = HybridRetriever(
            store: store,
            vectors: VectorCache(store: store),
            embedder: embedder,
            configuration: configuration
        )

        var outcomes: [QuestionOutcome] = []
        for question in questions where question.follows == nil {
            let scope = scope(of: question, in: collections)
            let start = ContinuousClock.now
            let result = try await retriever.retrieve(question.question, in: scope)
            let elapsed = ContinuousClock.now - start
            outcomes.append(QuestionOutcome(
                id: question.id,
                question: question.question,
                answerable: question.answerable,
                expected: question.expected,
                retrieved: result.passages.map {
                    EvalQuestion.Source(file: $0.passage.document.fileName, page: $0.passage.chunk.pageNumber)
                },
                bestSimilarity: result.bestSimilarity,
                keywordMatchCount: result.keywordMatchCount,
                isRelevant: result.isRelevant,
                milliseconds: elapsed.milliseconds
            ))
        }

        var answers: EvalReport.Answers?
        if options.generatesAnswers {
            var configured = retriever
            configured.configuration = options.configuration
            let engine = AnswerEngine(retriever: configured, generator: generator)
            let answered = await AnswerRun(engine: engine).run(questions) { scope(of: $0, in: collections) }
            answers = EvalReport.Answers(system: ProcessInfo.processInfo.operatingSystemVersionString, outcomes: answered)
        }

        let report = EvalReport(
            date: .now,
            commit: Git.shortCommit(),
            hasUncommittedChanges: Git.hasUncommittedChanges(),
            settings: EvalReport.Settings(options.configuration, chunkTokens: options.chunker.targetTokens),
            corpus: summary,
            metrics: RetrievalMetrics(outcomes: outcomes, topK: options.configuration.topK),
            thresholds: ThresholdResult.sweep(outcomes, countingKeywords: true),
            similarityOnlyThresholds: ThresholdResult.sweep(outcomes, countingKeywords: false),
            questions: outcomes,
            answers: answers
        )
        let previous = EvalReport.latest(in: options.results, excluding: report.name)
        print("")
        print(report.markdown(comparedWith: previous))
        if options.writesReport {
            try report.write(to: options.results, comparedWith: previous)
            print("Wrote \(options.results.appending(path: report.name).path(percentEncoded: false)).json and .md")
        }
    }

    private static func scope(of question: EvalQuestion, in collections: [String: CollectionID]) -> SearchScope {
        question.collection.flatMap { collections[$0] }.map(SearchScope.collection) ?? .allDocuments
    }

    /// Checks the questions on their own, and against the corpus if it's given.
    static func check(
        _ questions: [EvalQuestion],
        corpus: (fileNames: Set<String>, collections: Set<String>)?
    ) throws {
        var problems: [String] = []
        var seen: Set<String> = []
        for question in questions {
            if let previous = question.follows, !seen.contains(previous) {
                problems.append("\(question.id) follows \(previous), which doesn't come before it.")
            }
            if !seen.insert(question.id).inserted {
                problems.append("\(question.id) is used more than once.")
            }
            if question.answerable == question.expected.isEmpty {
                problems.append("\(question.id) needs expected pages if and only if it's answerable.")
            }
            if question.expected.contains(where: { $0.page < 1 }) {
                problems.append("\(question.id) has a page number below 1.")
            }
            guard let corpus else { continue }
            if let collection = question.collection, !corpus.collections.contains(collection) {
                problems.append("\(question.id) asks about \(collection), which isn't a collection in the corpus.")
            }
            for source in question.expected where !corpus.fileNames.contains(source.file) {
                problems.append("\(question.id) expects \(source.file), which isn't in the corpus.")
            }
        }
        guard problems.isEmpty else { throw EvalError.invalidQuestions(problems) }
    }
}

extension Duration {
    var milliseconds: Double {
        Double(components.attoseconds) / 1e15 + Double(components.seconds) * 1000
    }
}
