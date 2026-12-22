import Foundation
import GlossCore
import Testing

@testable import GlossIndex

@Suite struct VectorCacheTests {
    static let model = EmbeddingModel(id: "test", revision: 1)

    let temporary: TemporaryStore
    let cache: VectorCache
    var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
        cache = VectorCache(store: temporary.store)
    }

    /// Adds one chunk per vector and returns their IDs.
    func addChunks(
        _ vectors: [[Float]],
        model: EmbeddingModel = model,
        in collectionID: CollectionID? = nil
    ) async throws -> [ChunkID] {
        let document = try await temporary.addDocument(
            named: "\(UUID()).txt",
            // Different text each time, so the import isn't a duplicate.
            pages: vectors.map { _ in "Page \(UUID())" },
            in: collectionID
        )
        let chunks = try await store.chunks(of: document.id)
        let embeddings = zip(chunks, vectors).map { ($0.id, Embedding(model: model, vector: $1)) }
        try await store.saveEmbeddings(Dictionary(uniqueKeysWithValues: embeddings))
        return chunks.map(\.id)
    }

    func nearest(_ vector: [Float], in scope: SearchScope = .allDocuments, limit: Int = 20) async throws -> [VectorCache.Match] {
        try await cache.nearest(to: Embedding(model: Self.model, vector: vector), in: scope, limit: limit)
    }

    @Test func ordersByCosineSimilarity() async throws {
        let ids = try await addChunks([[0, 1], [1, 0], [3, 3]])

        let matches = try await nearest([2, 0])

        #expect(matches.map(\.chunkID) == [ids[1], ids[2], ids[0]])
        #expect(abs(matches[0].similarity - 1) < 1e-6)
        #expect(abs(matches[1].similarity - Float(0.5).squareRoot()) < 1e-6)
        #expect(abs(matches[2].similarity) < 1e-6)
    }

    @Test func keepsToTheLimit() async throws {
        _ = try await addChunks([[0, 1], [1, 0], [1, 1]])
        #expect(try await nearest([1, 0], limit: 2).count == 2)
        #expect(try await nearest([1, 0], limit: 0).isEmpty)
    }

    @Test func comparesOnlyVectorsFromTheSameModel() async throws {
        let ids = try await addChunks([[1, 0]])
        _ = try await addChunks([[1, 0]], model: EmbeddingModel(id: "test", revision: 2))
        _ = try await addChunks([[1, 0, 0]])

        #expect(try await nearest([1, 0]).map(\.chunkID) == ids)
    }

    @Test func searchesOnlyTheCollectionInScope() async throws {
        let course = try await store.addCollection(named: "CIS3760")
        _ = try await addChunks([[1, 0]])
        let inCourse = try await addChunks([[0, 1]], in: course.id)

        #expect(try await nearest([1, 0], in: .collection(course.id)).map(\.chunkID) == inCourse)
    }

    @Test func ignoresZeroVectors() async throws {
        let ids = try await addChunks([[0, 0], [1, 0]])
        #expect(try await nearest([1, 0]).map(\.chunkID) == [ids[1]])
        #expect(try await nearest([0, 0]).isEmpty)
    }

    @Test func picksUpChangesAfterLoading() async throws {
        let first = try await addChunks([[1, 0]])
        #expect(try await nearest([1, 0]).map(\.chunkID) == first)

        let second = try await addChunks([[0, 1]])
        #expect(try await nearest([0, 1]).map(\.chunkID) == second + first)

        let course = try await store.addCollection(named: "CIS3760")
        let document = try #require(try await store.passages(for: second).first?.document)
        try await store.moveDocument(document.id, to: course.id)
        #expect(try await nearest([0, 1], in: .collection(course.id)).map(\.chunkID) == second)

        try await store.deleteDocument(document.id)
        #expect(try await nearest([0, 1]).map(\.chunkID) == first)
    }

    @Test func reusesTheMatrixUntilSomethingChanges() async throws {
        _ = try await addChunks([[1, 0]])
        let before = store.changes.value
        _ = try await nearest([1, 0])
        _ = try await nearest([1, 0])
        #expect(store.changes.value == before)

        try await store.setStatus(.ready, for: try #require(try await store.documents().first).id)
        #expect(store.changes.value != before)
    }
}
