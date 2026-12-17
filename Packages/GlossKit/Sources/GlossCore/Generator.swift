public protocol Generator: Sendable {
    /// Streams the answer as it's generated. Each element is the whole answer
    /// so far and replaces the one before it.
    ///
    /// Citations are the raw labels from the model. Validate them before
    /// showing them.
    func answer(instructions: String, prompt: String) -> AsyncThrowingStream<GlossAnswer, any Error>
}
