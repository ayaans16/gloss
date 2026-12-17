import Foundation
import GlossCore
import GRDB
import Testing

@testable import GlossIndex

struct DeleteTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func deletingRemovesEverythingFromThatDocumentOnly() async throws {
        let deleted = try await temporary.addDocument(named: "a.txt", pages: ["alpha", "beta"])
        let kept = try await temporary.addDocument(named: "b.txt", pages: ["gamma"])
        try await store.database.write { db in
            try db.execute(sql: """
                INSERT INTO embedding (chunkId, modelId, modelRevision, dimension, vector)
                SELECT id, 'test', 1, 1, x'0000803F' FROM chunk
                """)
        }
        #expect(try await temporary.rowCounts() == ["document": 2, "page": 3, "chunk": 3, "embedding": 3])

        try await store.deleteDocument(deleted.id)

        #expect(try await temporary.rowCounts() == ["document": 1, "page": 1, "chunk": 1, "embedding": 1])
        #expect(try await temporary.search("alpha OR beta").isEmpty)
        #expect(try await temporary.search("gamma") == ["gamma"])
        try await temporary.checkSearchIndex()
        #expect(try temporary.storedFiles == [store.fileURL(for: kept).lastPathComponent])
    }

    @Test func deletingWorksWhenTheFileIsAlreadyGone() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        try FileManager.default.removeItem(at: store.fileURL(for: document))

        try await store.deleteDocument(document.id)

        #expect(try await store.documents().isEmpty)
    }

    @Test func deletedFileCanBeImportedAgain() async throws {
        let first = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        try await store.deleteDocument(first.id)

        let second = try await temporary.addDocument(named: "a.txt", pages: ["A"])

        #expect(second.id != first.id)
        #expect(try await store.documents().map(\.id) == [second.id])
    }
}
