import GlossCore
import GlossIndex
import Testing

struct LibraryTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func updatesFollowChanges() async throws {
        var updates = store.libraryUpdates().makeAsyncIterator()
        #expect(try await updates.next()?.documents.isEmpty == true)

        let course = try await store.addCollection(named: "CIS3760")
        #expect(try await updates.next()?.collections == [course])

        let source = try temporary.sourceFile(named: "a.txt", contents: "A")
        guard case .added(let document) = try await store.importFile(at: source) else {
            Issue.record("Expected a new document")
            return
        }
        #expect(try await updates.next()?.documents == [document])

        try await store.moveDocument(document.id, to: course.id)
        #expect(try await updates.next()?.documents.first?.collectionID == course.id)
    }

    @Test func statsCountWhatIsStored() async throws {
        _ = try await temporary.addDocument(named: "a.txt", pages: ["A", "B"])
        _ = try await temporary.addDocument(named: "b.txt", pages: ["C"])

        let stats = try await store.stats()

        #expect(stats.documentCount == 2)
        #expect(stats.pageCount == 3)
        #expect(stats.chunkCount == 3)
        #expect(stats.databaseSize > 0)
    }
}
