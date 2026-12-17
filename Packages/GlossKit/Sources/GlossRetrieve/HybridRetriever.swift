public struct HybridRetriever: Sendable {
    /// Number of passages kept after the keyword and vector results are fused.
    public var topK: Int

    public init(topK: Int = 5) {
        self.topK = topK
    }
}
