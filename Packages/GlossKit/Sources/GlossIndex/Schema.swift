import GRDB

enum Schema {
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1", migrate: createTables)
        migrator.registerMigration("v2", migrate: groupQuestionsIntoChats)
        return migrator
    }

    private static func createTables(_ db: Database) throws {
        try db.create(table: "collection") { t in
            t.primaryKey("id", .blob)
            t.column("name", .text).notNull()
            t.column("createdAt", .datetime).notNull()
        }

        try db.create(table: "document") { t in
            t.primaryKey("id", .blob)
            t.column("collectionId", .blob)
                .indexed()
                .references("collection", onDelete: .setNull)
            t.column("title", .text).notNull()
            t.column("fileName", .text).notNull()
            t.column("kind", .text).notNull()
            t.column("sha256", .text).notNull().unique()
            t.column("pageCount", .integer).notNull()
            t.column("status", .text).notNull()
            t.column("errorMessage", .text)
            t.column("importedAt", .datetime).notNull()
            t.column("indexedAt", .datetime)
        }

        try db.create(table: "page") { t in
            t.primaryKey("id", .blob)
            t.column("documentId", .blob).notNull().references("document", onDelete: .cascade)
            t.column("number", .integer).notNull()
            t.column("text", .text).notNull()
            t.column("isOCR", .boolean).notNull()
            t.uniqueKey(["documentId", "number"])
        }

        try db.create(table: "chunk") { t in
            // The search index points at this. Left implicit, SQLite could
            // renumber it during a VACUUM and break the link.
            t.autoIncrementedPrimaryKey("rowid")
            t.column("id", .blob).notNull().unique()
            t.column("documentId", .blob).notNull().references("document", onDelete: .cascade)
            t.column("pageId", .blob).notNull().indexed().references("page", onDelete: .cascade)
            t.column("pageNumber", .integer).notNull()
            t.column("ordinal", .integer).notNull()
            t.column("text", .text).notNull()
            t.column("charStart", .integer).notNull()
            t.column("charEnd", .integer).notNull()
            t.column("tokenEstimate", .integer).notNull()
            t.uniqueKey(["documentId", "ordinal"])
        }

        // Triggers on the chunk table keep this up to date.
        try db.create(virtualTable: "chunk_fts", using: FTS5()) { t in
            t.synchronize(withTable: "chunk")
            t.tokenizer = .unicode61(diacritics: .remove)
            t.column("text")
        }

        try db.create(table: "embedding") { t in
            t.primaryKey("chunkId", .blob).references("chunk", column: "id", onDelete: .cascade)
            t.column("modelId", .text).notNull()
            t.column("modelRevision", .integer).notNull()
            t.column("dimension", .integer).notNull()
            t.column("vector", .blob).notNull()
        }

        try db.create(table: "question_log") { t in
            t.primaryKey("id", .blob)
            t.column("collectionId", .blob)
                .indexed()
                .references("collection", onDelete: .setNull)
            t.column("question", .text).notNull()
            t.column("answerJSON", .text).notNull()
            t.column("createdAt", .datetime).notNull().indexed()
        }
    }

    private static func groupQuestionsIntoChats(_ db: Database) throws {
        // Nothing was ever written to the first version of this table.
        try db.drop(table: "question_log")
        try db.create(table: "question_log") { t in
            t.primaryKey("id", .blob)
            t.column("chatId", .blob).notNull().indexed()
            t.column("collectionId", .blob)
                .indexed()
                .references("collection", onDelete: .setNull)
            t.column("question", .text).notNull()
            t.column("answerJSON", .text).notNull()
            t.column("createdAt", .datetime).notNull()
        }
    }
}
