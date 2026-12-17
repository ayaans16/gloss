import Foundation

/// A group of documents, such as one course. Not named `Collection` to avoid
/// shadowing the standard library protocol.
public struct DocumentCollection: Identifiable, Hashable, Codable, Sendable {
    public let id: CollectionID
    public var name: String
    public var createdAt: Date

    public init(id: CollectionID, name: String, createdAt: Date) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
    }
}

public struct Document: Identifiable, Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case pdf
        case image
        case text
        case markdown

        /// Returns nil for file types Gloss can't import.
        public init?(fileExtension: String) {
            switch fileExtension.lowercased() {
            case "pdf": self = .pdf
            case "png", "jpg", "jpeg", "heic": self = .image
            case "txt": self = .text
            case "md", "markdown": self = .markdown
            default: return nil
            }
        }
    }

    public enum Status: String, Codable, Sendable {
        case queued
        case extracting
        case embedding
        case ready
        case failed
    }

    public let id: DocumentID
    /// Nil if the document isn't in a collection.
    public var collectionID: CollectionID?
    public var title: String
    public var fileName: String
    public var kind: Kind
    public var sha256: String
    public var pageCount: Int
    public var status: Status
    public var errorMessage: String?
    public var importedAt: Date
    public var indexedAt: Date?

    public init(
        id: DocumentID,
        collectionID: CollectionID? = nil,
        title: String,
        fileName: String,
        kind: Kind,
        sha256: String,
        pageCount: Int,
        status: Status,
        errorMessage: String? = nil,
        importedAt: Date,
        indexedAt: Date? = nil
    ) {
        self.id = id
        self.collectionID = collectionID
        self.title = title
        self.fileName = fileName
        self.kind = kind
        self.sha256 = sha256
        self.pageCount = pageCount
        self.status = status
        self.errorMessage = errorMessage
        self.importedAt = importedAt
        self.indexedAt = indexedAt
    }
}
