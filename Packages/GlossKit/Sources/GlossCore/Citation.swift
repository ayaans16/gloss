/// A link from an answer back to the passage that supports it.
public struct Citation: Hashable, Codable, Sendable {
    public let chunkID: ChunkID
    public let documentID: DocumentID
    public let pageNumber: Int
    /// Character offsets into `Page.text`, used to highlight the passage.
    public let characterRange: Range<Int>

    public init(
        chunkID: ChunkID,
        documentID: DocumentID,
        pageNumber: Int,
        characterRange: Range<Int>
    ) {
        self.chunkID = chunkID
        self.documentID = documentID
        self.pageNumber = pageNumber
        self.characterRange = characterRange
    }

    public init(chunk: Chunk) {
        self.init(
            chunkID: chunk.id,
            documentID: chunk.documentID,
            pageNumber: chunk.pageNumber,
            characterRange: chunk.characterRange
        )
    }
}
