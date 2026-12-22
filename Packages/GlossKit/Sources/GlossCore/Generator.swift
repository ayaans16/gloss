public enum GeneratorAvailability: Hashable, Sendable {
    case available
    /// This device can never run the model.
    case deviceNotEligible
    case appleIntelligenceOff
    /// The model is still downloading. Worth checking again later.
    case modelNotReady
    case unavailable
}

public enum GeneratorError: Error, Hashable, Sendable {
    case tooLong
    /// The model declined to answer, or its safety filter stopped it.
    case refused
    case unsupportedLanguage
    case busy
    case failed
}

/// A language model. Requests share nothing: each starts with no memory of the
/// ones before it.
public protocol Generator: Sendable {
    var availability: GeneratorAvailability { get }

    /// Tokens one request can hold, counting both the prompt and the answer.
    var contextSize: Int { get }

    /// Tokens of `contextSize` set aside for the answer.
    var responseTokenLimit: Int { get }

    /// Tokens an answer request takes up before the model writes anything.
    func tokenCount(instructions: String, prompt: String) async -> Int

    /// Loads the model ahead of the first request.
    func prewarm(instructions: String)

    /// Streams the answer as it's generated. Each element is the whole answer
    /// so far and replaces the one before it.
    ///
    /// Citations are the raw labels from the model. Validate them before
    /// showing them.
    func answer(instructions: String, prompt: String) -> AsyncThrowingStream<GlossAnswer, any Error>

    func text(instructions: String, prompt: String) async throws -> String
}
