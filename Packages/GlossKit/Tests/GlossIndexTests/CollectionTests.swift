import GlossCore
import GlossIndex
import Testing

struct CollectionTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func documentsCanBeFilteredByCollection() async throws {
        let course = try await store.addCollection(named: "CIS3760")
        let filed = try await temporary.addDocument(named: "a.txt", pages: ["A"], in: course.id)
        let unfiled = try await temporary.addDocument(named: "b.txt", pages: ["B"])

        #expect(try await store.documents(in: course.id).map(\.id) == [filed.id])
        #expect(try await Set(store.documents().map(\.id)) == [filed.id, unfiled.id])
    }

    @Test func collectionsAreSortedByName() async throws {
        for name in ["math", "CIS3760", "Biology"] {
            _ = try await store.addCollection(named: name)
        }

        #expect(try await store.collections().map(\.name) == ["Biology", "CIS3760", "math"])
    }

    @Test func deletingACollectionKeepsItsDocuments() async throws {
        let course = try await store.addCollection(named: "CIS3760")
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"], in: course.id)

        try await store.deleteCollection(course.id)

        #expect(try await store.collections().isEmpty)
        let kept = try #require(try await store.document(document.id))
        #expect(kept.collectionID == nil)
        #expect(try await store.chunks(of: document.id).count == 1)
    }
}
