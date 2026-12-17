/// A passage from a single page. Chunks never cross page boundaries, so each
/// one can be cited by page number.
public struct Chunk: Identifiable, Hashable, Codable, Sendable {
    public let id: ChunkID
    public let documentID: DocumentID
    public let pageID: PageID
    public let pageNumber: Int
    /// Position of the chunk within its document.
    public let ordinal: Int
    public let text: String
    /// Character offsets into `Page.text`.
    public let characterRange: Range<Int>
    public let tokenEstimate: Int

    public init(
        id: ChunkID,
        documentID: DocumentID,
        pageID: PageID,
        pageNumber: Int,
        ordinal: Int,
        text: String,
        characterRange: Range<Int>,
        tokenEstimate: Int
    ) {
        self.id = id
        self.documentID = documentID
        self.pageID = pageID
        self.pageNumber = pageNumber
        self.ordinal = ordinal
        self.text = text
        self.characterRange = characterRange
        self.tokenEstimate = tokenEstimate
    }
}
