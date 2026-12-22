import GlossCore
import GRDB

extension GlossStore {
    /// Every chat, latest first, then a new list after every change.
    public func chatUpdates() -> some AsyncSequence<[ChatSummary], any Error> & Sendable {
        ValueObservation
            .tracking { db in
                try Row.fetchAll(db, sql: """
                    SELECT chatId, count(*) AS questionCount, max(createdAt) AS lastAskedAt, (
                        SELECT first.question
                        FROM question_log AS first
                        WHERE first.chatId = question_log.chatId
                        ORDER BY first.createdAt, first.rowid
                        LIMIT 1
                    ) AS title
                    FROM question_log
                    GROUP BY chatId
                    ORDER BY lastAskedAt DESC
                    """)
                    .map { row in
                        ChatSummary(
                            id: row["chatId"],
                            title: row["title"],
                            questionCount: row["questionCount"],
                            lastAskedAt: row["lastAskedAt"]
                        )
                    }
            }
            .removeDuplicates()
            .values(in: database)
    }

    /// In the order they were asked.
    public func questions(in chatID: ChatID) async throws -> [LoggedQuestion] {
        try await database.read { db in
            try LoggedQuestion
                .filter(LoggedQuestion.Columns.chatID == chatID)
                .order(LoggedQuestion.Columns.createdAt, Column.rowID)
                .fetchAll(db)
        }
    }

    public func log(_ question: LoggedQuestion) async throws {
        try await database.write { db in
            var question = question
            // The collection can be deleted while the answer is being written.
            if let id = question.collectionID, try !DocumentCollection.exists(db, key: id) {
                question.collectionID = nil
            }
            try question.insert(db)
        }
    }

    public func deleteChat(_ id: ChatID) async throws {
        _ = try await database.write { db in
            try LoggedQuestion.filter(LoggedQuestion.Columns.chatID == id).deleteAll(db)
        }
    }

    public func deleteAllChats() async throws {
        _ = try await database.write { db in
            try LoggedQuestion.deleteAll(db)
        }
    }
}
