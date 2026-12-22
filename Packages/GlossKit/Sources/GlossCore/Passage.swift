/// A chunk, with the document it came from.
public struct Passage: Identifiable, Hashable, Sendable {
    public let chunk: Chunk
    public let document: Document

    public init(chunk: Chunk, document: Document) {
        self.chunk = chunk
        self.document = document
    }

    public var id: ChunkID { chunk.id }
}
