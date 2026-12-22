import FoundationModels
import GlossCore

/// Generates with the model built into the system. Nothing leaves the device.
public struct FoundationModelGenerator: Generator {
    /// Fields are generated in this order. With `notFound` last, the model has
    /// already written an answer, often from memory, and rarely takes it back.
    @Generable
    struct GeneratedAnswer {
        @Guide(description: "True if the sources do not state the answer to the question.")
        var notFound: Bool

        @Guide(description: """
            Answer in 1 to 4 sentences, using only the sources, with labels such as [S1] after each claim. \
            Empty if notFound is true.
            """)
        var answer: String

        @Guide(description: "Labels of the sources that support the answer, such as S1 or S3.", .maximumCount(5))
        var citations: [String]
    }

    /// Used when the system can't say how large its context is.
    static let fallbackContextSize = 4096

    public let responseTokenLimit = 600

    private var model: SystemLanguageModel { .default }

    public init() {}

    public var availability: GeneratorAvailability {
        switch model.availability {
        case .available: .available
        case .unavailable(.deviceNotEligible): .deviceNotEligible
        case .unavailable(.appleIntelligenceNotEnabled): .appleIntelligenceOff
        case .unavailable(.modelNotReady): .modelNotReady
        case .unavailable: .unavailable
        }
    }

    public var contextSize: Int {
        let size = model.contextSize
        return size > 0 ? size : Self.fallbackContextSize
    }

    public func tokenCount(instructions: String, prompt: String) async -> Int {
        do {
            return try await model.tokenCount(for: Instructions(instructions))
                + model.tokenCount(for: Prompt(prompt))
                + model.tokenCount(for: GeneratedAnswer.generationSchema)
        } catch {
            // English runs at about four characters a token. Three leaves room
            // for denser text and for the schema.
            return (instructions.count + prompt.count) / 3
        }
    }

    public func prewarm(instructions: String) {
        guard model.isAvailable else { return }
        LanguageModelSession(model: model, instructions: instructions).prewarm()
    }

    public func answer(instructions: String, prompt: String) -> AsyncThrowingStream<GlossAnswer, any Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let session = LanguageModelSession(model: model, instructions: instructions)
                    let stream = session.streamResponse(to: prompt, generating: GeneratedAnswer.self, options: options)
                    for try await snapshot in stream {
                        if let answer = Self.answerBeforeStrayBrace(snapshot.content.answer ?? "") {
                            continuation.yield(GlossAnswer(
                                answer: answer,
                                citations: [],
                                notFound: snapshot.content.notFound ?? false
                            ))
                            break
                        }
                        continuation.yield(GlossAnswer(
                            answer: snapshot.content.answer ?? "",
                            citations: snapshot.content.citations ?? [],
                            notFound: snapshot.content.notFound ?? false
                        ))
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: Self.generatorError(for: error))
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func text(instructions: String, prompt: String) async throws -> String {
        do {
            let session = LanguageModelSession(model: model, instructions: instructions)
            return try await session.respond(to: prompt, options: options).content
        } catch {
            throw Self.generatorError(for: error)
        }
    }

    /// The model sometimes closes the whole reply while still inside the answer,
    /// as in "It does [S1].}", and rambles on until the reply can't be parsed.
    /// Returns the answer up to there, or nil if that hasn't happened.
    static func answerBeforeStrayBrace(_ text: String) -> String? {
        guard let match = text.firstMatch(of: /[.!?\])]\s*"?\s*\}/) else { return nil }
        return String(text[...match.range.lowerBound])
    }

    /// Always picks the likeliest token, so the same question gets the same
    /// answer and eval runs can be compared.
    private var options: GenerationOptions {
        GenerationOptions(samplingMode: .greedy, maximumResponseTokens: responseTokenLimit)
    }

    private static func generatorError(for error: any Error) -> any Error {
        if error is CancellationError { return error }
        if #available(iOS 27, macOS 27, *), let error = error as? LanguageModelError {
            return switch error {
            case .contextSizeExceeded: GeneratorError.tooLong
            case .guardrailViolation, .refusal: GeneratorError.refused
            case .unsupportedLanguageOrLocale: GeneratorError.unsupportedLanguage
            case .rateLimited, .timeout: GeneratorError.busy
            default: GeneratorError.failed
            }
        }
        #if os(macOS)
        // What macOS 26 throws, where the eval can also run.
        if let error = error as? LanguageModelSession.GenerationError {
            return switch error {
            case .exceededContextWindowSize: GeneratorError.tooLong
            case .guardrailViolation, .refusal: GeneratorError.refused
            case .unsupportedLanguageOrLocale: GeneratorError.unsupportedLanguage
            case .rateLimited, .concurrentRequests: GeneratorError.busy
            default: GeneratorError.failed
            }
        }
        #endif
        return GeneratorError.failed
    }
}
