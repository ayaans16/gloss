import Foundation
import GlossCore
import GRDB

extension CollectionID: DatabaseValueConvertible {}
extension DocumentID: DatabaseValueConvertible {}
extension PageID: DatabaseValueConvertible {}
extension ChunkID: DatabaseValueConvertible {}
extension ChatID: DatabaseValueConvertible {}
extension QuestionID: DatabaseValueConvertible {}
extension Document.Kind: DatabaseValueConvertible {}
extension Document.Status: DatabaseValueConvertible {}

extension DocumentCollection: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "collection"

    public enum Columns {
        static let id = Column("id")
        static let name = Column("name")
        static let createdAt = Column("createdAt")
    }

    public init(row: Row) throws {
        self.init(
            id: row[Columns.id],
            name: row[Columns.name],
            createdAt: row[Columns.createdAt]
        )
    }

    public func encode(to container: inout PersistenceContainer) {
        container[Columns.id] = id
        container[Columns.name] = name
        container[Columns.createdAt] = createdAt
    }
}

extension Document: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "document"

    public enum Columns {
        static let id = Column("id")
        static let collectionID = Column("collectionId")
        static let title = Column("title")
        static let fileName = Column("fileName")
        static let kind = Column("kind")
        static let sha256 = Column("sha256")
        static let pageCount = Column("pageCount")
        static let status = Column("status")
        static let errorMessage = Column("errorMessage")
        static let importedAt = Column("importedAt")
        static let indexedAt = Column("indexedAt")
    }

    public init(row: Row) throws {
        self.init(
            id: row[Columns.id],
            collectionID: row[Columns.collectionID],
            title: row[Columns.title],
            fileName: row[Columns.fileName],
            kind: row[Columns.kind],
            sha256: row[Columns.sha256],
            pageCount: row[Columns.pageCount],
            status: row[Columns.status],
            errorMessage: row[Columns.errorMessage],
            importedAt: row[Columns.importedAt],
            indexedAt: row[Columns.indexedAt]
        )
    }

    public func encode(to container: inout PersistenceContainer) {
        container[Columns.id] = id
        container[Columns.collectionID] = collectionID
        container[Columns.title] = title
        container[Columns.fileName] = fileName
        container[Columns.kind] = kind
        container[Columns.sha256] = sha256
        container[Columns.pageCount] = pageCount
        container[Columns.status] = status
        container[Columns.errorMessage] = errorMessage
        container[Columns.importedAt] = importedAt
        container[Columns.indexedAt] = indexedAt
    }
}

extension Page: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "page"

    public enum Columns {
        static let id = Column("id")
        static let documentID = Column("documentId")
        static let number = Column("number")
        static let text = Column("text")
        static let isOCR = Column("isOCR")
    }

    public init(row: Row) throws {
        self.init(
            id: row[Columns.id],
            documentID: row[Columns.documentID],
            number: row[Columns.number],
            text: row[Columns.text],
            isOCR: row[Columns.isOCR]
        )
    }

    public func encode(to container: inout PersistenceContainer) {
        container[Columns.id] = id
        container[Columns.documentID] = documentID
        container[Columns.number] = number
        container[Columns.text] = text
        container[Columns.isOCR] = isOCR
    }
}

extension Chunk: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "chunk"

    public enum Columns {
        static let id = Column("id")
        static let documentID = Column("documentId")
        static let pageID = Column("pageId")
        static let pageNumber = Column("pageNumber")
        static let ordinal = Column("ordinal")
        static let text = Column("text")
        static let charStart = Column("charStart")
        static let charEnd = Column("charEnd")
        static let tokenEstimate = Column("tokenEstimate")
    }

    public init(row: Row) throws {
        let start: Int = row[Columns.charStart]
        let end: Int = row[Columns.charEnd]
        self.init(
            id: row[Columns.id],
            documentID: row[Columns.documentID],
            pageID: row[Columns.pageID],
            pageNumber: row[Columns.pageNumber],
            ordinal: row[Columns.ordinal],
            text: row[Columns.text],
            characterRange: start..<end,
            tokenEstimate: row[Columns.tokenEstimate]
        )
    }

    public func encode(to container: inout PersistenceContainer) {
        container[Columns.id] = id
        container[Columns.documentID] = documentID
        container[Columns.pageID] = pageID
        container[Columns.pageNumber] = pageNumber
        container[Columns.ordinal] = ordinal
        container[Columns.text] = text
        container[Columns.charStart] = characterRange.lowerBound
        container[Columns.charEnd] = characterRange.upperBound
        container[Columns.tokenEstimate] = tokenEstimate
    }
}

extension LoggedQuestion: FetchableRecord, PersistableRecord {
    public static let databaseTableName = "question_log"

    public enum Columns {
        static let id = Column("id")
        static let chatID = Column("chatId")
        static let collectionID = Column("collectionId")
        static let question = Column("question")
        static let answerJSON = Column("answerJSON")
        static let createdAt = Column("createdAt")
    }

    public init(row: Row) throws {
        let answerJSON: String = row[Columns.answerJSON]
        self.init(
            id: row[Columns.id],
            chatID: row[Columns.chatID],
            collectionID: row[Columns.collectionID],
            question: row[Columns.question],
            reply: try JSONDecoder().decode(SavedReply.self, from: Data(answerJSON.utf8)),
            createdAt: row[Columns.createdAt]
        )
    }

    public func encode(to container: inout PersistenceContainer) throws {
        container[Columns.id] = id
        container[Columns.chatID] = chatID
        container[Columns.collectionID] = collectionID
        container[Columns.question] = question
        container[Columns.answerJSON] = String(decoding: try JSONEncoder().encode(reply), as: UTF8.self)
        container[Columns.createdAt] = createdAt
    }
}
