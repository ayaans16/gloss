import Foundation

/// A question from an earlier chat, and the reply it got.
public struct LoggedQuestion: Identifiable, Hashable, Sendable {
    public let id: QuestionID
    public let chatID: ChatID
    /// The collection that was searched. Nil if that was every document, or if
    /// the collection has been deleted.
    public var collectionID: CollectionID?
    public let question: String
    public let reply: SavedReply
    public let createdAt: Date

    public init(
        id: QuestionID,
        chatID: ChatID,
        collectionID: CollectionID?,
        question: String,
        reply: SavedReply,
        createdAt: Date
    ) {
        self.id = id
        self.chatID = chatID
        self.collectionID = collectionID
        self.question = question
        self.reply = reply
        self.createdAt = createdAt
    }
}

/// A reply as it's kept in the history. It points to passages rather than
/// copying them, so deleting a document takes its text out of the history too.
public struct SavedReply: Hashable, Codable, Sendable {
    public enum Outcome: String, Codable, Sendable {
        case answered
        case unsupported
        case notFound
        /// Search-only: there was no written answer.
        case passages
    }

    public let outcome: Outcome
    /// What was searched for, if a follow-up was reworded.
    public let searchedQuestion: String?
    /// The answer, citing `sources` as [S1], [S2] and so on. Empty if there
    /// wasn't one.
    public let text: String
    public let sources: [ChunkID]
    /// What the search returned, best match first.
    public let passages: [ChunkID]
    public let usedVectorSearch: Bool

    public init(
        outcome: Outcome,
        searchedQuestion: String?,
        text: String,
        sources: [ChunkID],
        passages: [ChunkID],
        usedVectorSearch: Bool
    ) {
        self.outcome = outcome
        self.searchedQuestion = searchedQuestion
        self.text = text
        self.sources = sources
        self.passages = passages
        self.usedVectorSearch = usedVectorSearch
    }
}

public struct ChatSummary: Identifiable, Hashable, Sendable {
    public let id: ChatID
    /// The question that started the chat.
    public let title: String
    public let questionCount: Int
    public let lastAskedAt: Date

    public init(id: ChatID, title: String, questionCount: Int, lastAskedAt: Date) {
        self.id = id
        self.title = title
        self.questionCount = questionCount
        self.lastAskedAt = lastAskedAt
    }
}
