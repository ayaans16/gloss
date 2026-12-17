import GlossCore

public struct RetrievalResult: Hashable, Sendable {
    /// Best match first.
    public let chunks: [Chunk]

    public init(chunks: [Chunk]) {
        self.chunks = chunks
    }
}
