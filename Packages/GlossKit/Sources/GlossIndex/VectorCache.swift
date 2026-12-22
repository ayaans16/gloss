import Accelerate
import GlossCore

/// Keeps the stored vectors for a scope in one matrix, so a search is a single
/// matrix-vector product. Reloads after the indexed content changes.
public actor VectorCache {
    public struct Match: Hashable, Sendable {
        public let chunkID: ChunkID
        /// Cosine similarity, from -1 to 1.
        public let similarity: Float
    }

    private struct Key: Hashable {
        let scope: SearchScope
        let model: EmbeddingModel
        let dimension: Int
    }

    private struct Matrix {
        let changeCount: Int
        let chunkIDs: [ChunkID]
        /// One unit-length row per chunk.
        let rows: [Float]
    }

    private let store: GlossStore
    private var matrices: [Key: Matrix] = [:]

    public init(store: GlossStore) {
        self.store = store
    }

    /// The chunks whose vectors are closest to `embedding`, most similar first.
    /// Only vectors from the same model are compared.
    public func nearest(to embedding: Embedding, in scope: SearchScope, limit: Int) async throws -> [Match] {
        guard limit > 0, let query = Self.normalized(embedding.vector) else { return [] }
        let key = Key(scope: scope, model: embedding.model, dimension: query.count)
        let matrix = try await matrix(for: key)
        guard !matrix.chunkIDs.isEmpty else { return [] }

        var similarities = [Float](repeating: 0, count: matrix.chunkIDs.count)
        vDSP_mmul(
            matrix.rows, 1,
            query, 1,
            &similarities, 1,
            vDSP_Length(matrix.chunkIDs.count), 1, vDSP_Length(query.count)
        )
        return similarities.indices
            .sorted { similarities[$0] > similarities[$1] }
            .prefix(limit)
            .map { Match(chunkID: matrix.chunkIDs[$0], similarity: similarities[$0]) }
    }

    private func matrix(for key: Key) async throws -> Matrix {
        if let matrix = matrices[key], matrix.changeCount == store.changes.value {
            return matrix
        }
        let loaded = try await store.vectors(from: key.model, in: key.scope)
        var chunkIDs: [ChunkID] = []
        var rows: [Float] = []
        chunkIDs.reserveCapacity(loaded.vectors.count)
        rows.reserveCapacity(loaded.vectors.count * key.dimension)
        for (chunkID, vector) in loaded.vectors where vector.count == key.dimension {
            guard let row = Self.normalized(vector) else { continue }
            chunkIDs.append(chunkID)
            rows.append(contentsOf: row)
        }
        let matrix = Matrix(changeCount: loaded.changeCount, chunkIDs: chunkIDs, rows: rows)
        matrices = matrices.filter { $0.value.changeCount == loaded.changeCount }
        matrices[key] = matrix
        return matrix
    }

    private static func normalized(_ vector: [Float]) -> [Float]? {
        let length = vDSP.sumOfSquares(vector).squareRoot()
        guard length.isFinite, length > 0 else { return nil }
        return vDSP.divide(vector, length)
    }
}
