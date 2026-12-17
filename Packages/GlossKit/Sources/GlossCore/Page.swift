public struct Page: Identifiable, Hashable, Codable, Sendable {
    public let id: PageID
    public let documentID: DocumentID
    /// 1-based, matching what the reader shows.
    public let number: Int
    public let text: String
    public let isOCR: Bool

    public init(id: PageID, documentID: DocumentID, number: Int, text: String, isOCR: Bool) {
        self.id = id
        self.documentID = documentID
        self.number = number
        self.text = text
        self.isOCR = isOCR
    }
}
