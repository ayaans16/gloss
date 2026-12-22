import GlossCore
import Testing

@testable import GlossIndex

@Suite struct SearchTests {
    let temporary: TemporaryStore
    var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func ranksChunksByBM25() async throws {
        let document = try await temporary.addDocument(named: "Design.txt", pages: [
            "Cohesion keeps related code together.",
            "Coupling, coupling and more coupling.",
            "Loose coupling is good.",
        ])
        let chunks = try await store.chunks(of: document.id)

        let matches = try await store.keywordMatches(for: "coupling", in: .allDocuments, limit: 20)

        #expect(matches == [chunks[1].id, chunks[2].id])
    }

    @Test func matchesAnyWord() async throws {
        try await temporary.addDocument(named: "Design.txt", pages: ["Cohesion.", "Coupling.", "Testing."])
        let matches = try await store.keywordMatches(for: "coupling cohesion", in: .allDocuments, limit: 20)
        #expect(matches.count == 2)
    }

    @Test func keepsToTheLimit() async throws {
        try await temporary.addDocument(named: "Design.txt", pages: ["Coupling one.", "Coupling two.", "Coupling three."])
        #expect(try await store.keywordMatches(for: "coupling", in: .allDocuments, limit: 2).count == 2)
    }

    @Test func searchesOnlyTheCollectionInScope() async throws {
        let course = try await store.addCollection(named: "CIS3760")
        try await temporary.addDocument(named: "Other.txt", pages: ["Coupling elsewhere."])
        let inCourse = try await temporary.addDocument(named: "Course.txt", pages: ["Coupling in the course."], in: course.id)

        let matches = try await store.keywordMatches(for: "coupling", in: .collection(course.id), limit: 20)

        #expect(try await matches == store.chunks(of: inCourse.id).map(\.id))
    }

    @Test(arguments: ["", "   ", "?!", "\"", "coupling AND (", "NEAR(", "-coupling*", "c++ OR"])
    func toleratesAnyInput(text: String) async throws {
        try await temporary.addDocument(named: "Design.txt", pages: ["Coupling and c code."])
        _ = try await store.keywordMatches(for: text, in: .allDocuments, limit: 20)
    }

    @Test func findsThePageAPassageCameFrom() async throws {
        let document = try await temporary.addDocument(named: "Design.txt", pages: ["Cohesion.", "Coupling."])
        let chunk = try #require(try await store.chunks(of: document.id).last)

        let page = try #require(try await store.page(chunk.pageID))

        #expect(page.number == 2)
        #expect(page.text == "Coupling.")
        #expect(try await store.page(PageID()) == nil)
    }

    @Test func passagesKeepTheOrderAskedForAndSkipMissingChunks() async throws {
        let document = try await temporary.addDocument(named: "Design.txt", pages: ["One.", "Two."])
        let chunks = try await store.chunks(of: document.id)

        let passages = try await store.passages(for: [chunks[1].id, ChunkID(), chunks[0].id])

        #expect(passages.map(\.chunk) == [chunks[1], chunks[0]])
        #expect(passages.allSatisfy { $0.document.id == document.id })
    }
}
