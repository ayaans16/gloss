import GlossCore
import GRDB
import Testing

@testable import GlossIndex

struct EmbeddingTests {
    private let latin = EmbeddingModel(id: "latin", revision: 1)
    private let cyrillic = EmbeddingModel(id: "cyrillic", revision: 1)

    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    private func savedEmbeddings() async throws -> [ChunkID: Embedding] {
        try await store.database.read { db in
            try EmbeddingRecord.fetchAll(db).reduce(into: [:]) { $0[$1.chunkID] = $1.embedding }
        }
    }

    @Test func vectorsReadBackExactly() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        let chunk = try #require(try await store.chunks(of: document.id).first)
        let embedding = Embedding(model: latin, vector: [0.1, -0, .pi, .leastNonzeroMagnitude, 1e30])

        try await store.saveEmbeddings([chunk.id: embedding])

        #expect(try await savedEmbeddings() == [chunk.id: embedding])
        let byteCount = try await store.database.read { db in
            try Int.fetchOne(db, sql: "SELECT length(vector) FROM embedding WHERE dimension = 5")
        }
        #expect(byteCount == 20)
    }

    @Test func chunksNeedEmbeddingUntilTheyHaveACurrentVector() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A", "B", "C"])
        let chunks = try await store.chunks(of: document.id)
        let models: Set = [latin, cyrillic]
        #expect(try await store.chunksNeedingEmbedding(with: models) == chunks)

        try await store.saveEmbeddings([
            chunks[0].id: Embedding(model: latin, vector: [1]),
            chunks[2].id: Embedding(model: cyrillic, vector: [1]),
        ])

        #expect(try await store.chunksNeedingEmbedding(with: models) == [chunks[1]])
    }

    @Test(arguments: [
        EmbeddingModel(id: "latin", revision: 2),
        EmbeddingModel(id: "other", revision: 1),
    ])
    func changingTheModelMakesVectorsOutdated(newModel: EmbeddingModel) async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        let chunk = try #require(try await store.chunks(of: document.id).first)
        try await store.saveEmbeddings([chunk.id: Embedding(model: latin, vector: [1])])
        #expect(try await store.chunksNeedingEmbedding(with: [latin]).isEmpty)
        #expect(try await store.chunksNeedingEmbedding(with: [newModel]) == [chunk])

        let updated = Embedding(model: newModel, vector: [0, 1])
        try await store.saveEmbeddings([chunk.id: updated])

        #expect(try await store.chunksNeedingEmbedding(with: [newModel]).isEmpty)
        #expect(try await savedEmbeddings() == [chunk.id: updated])
    }

    @Test func canLookInOneDocument() async throws {
        _ = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        let second = try await temporary.addDocument(named: "b.txt", pages: ["B"])

        let chunks = try await store.chunksNeedingEmbedding(with: [latin], in: second.id)

        #expect(chunks.map(\.documentID) == [second.id])
        #expect(try await store.chunksNeedingEmbedding(with: [latin]).count == 2)
    }

    @Test func savingNewTextDropsTheOldVectors() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        let chunk = try #require(try await store.chunks(of: document.id).first)
        try await store.saveEmbeddings([chunk.id: Embedding(model: latin, vector: [1])])

        let (pages, chunks) = TemporaryStore.content(["B"], for: document.id)
        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)

        #expect(try await savedEmbeddings().isEmpty)
        #expect(try await store.chunksNeedingEmbedding(with: [latin]) == chunks)
    }

    @Test func vectorsForDeletedChunksAreRefused() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        let chunk = try #require(try await store.chunks(of: document.id).first)
        try await store.deleteDocument(document.id)

        await #expect(throws: DatabaseError.self) {
            try await store.saveEmbeddings([chunk.id: Embedding(model: latin, vector: [1])])
        }
        #expect(try await savedEmbeddings().isEmpty)
    }
}
