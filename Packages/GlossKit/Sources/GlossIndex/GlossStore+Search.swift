import GlossCore
import GRDB

extension GlossStore {
    /// Chunks containing any word of `text`, best BM25 match first.
    public func keywordMatches(
        for text: String,
        in scope: SearchScope,
        limit: Int
    ) async throws -> [ChunkID] {
        guard let pattern = FTS5Pattern(matchingAnyTokenIn: text) else { return [] }
        return try await database.read { db in
            var sql = """
                SELECT chunk.id
                FROM chunk_fts
                JOIN chunk ON chunk.rowid = chunk_fts.rowid
                JOIN document ON document.id = chunk.documentId
                WHERE chunk_fts MATCH ?
                """
            var arguments: StatementArguments = [pattern]
            if case .collection(let collectionID) = scope {
                sql += " AND document.collectionId = ?"
                arguments += [collectionID]
            }
            sql += " ORDER BY bm25(chunk_fts) LIMIT ?"
            arguments += [limit]
            return try ChunkID.fetchAll(db, sql: sql, arguments: arguments)
        }
    }

    /// In the order of `ids`. Chunks that no longer exist are left out.
    public func passages(for ids: [ChunkID]) async throws -> [Passage] {
        let found = try await database.read { db in
            let chunks = try Chunk.filter(ids.contains(Chunk.Columns.id)).fetchAll(db)
            let documentIDs = Set(chunks.map(\.documentID))
            let documents = try Document.filter(keys: documentIDs).fetchAll(db)
            return (chunks, documents)
        }
        let chunks = Dictionary(uniqueKeysWithValues: found.0.map { ($0.id, $0) })
        let documents = Dictionary(uniqueKeysWithValues: found.1.map { ($0.id, $0) })
        return ids.compactMap { id in
            guard let chunk = chunks[id], let document = documents[chunk.documentID] else { return nil }
            return Passage(chunk: chunk, document: document)
        }
    }

    /// Stored vectors from `model`, with the value of `changeCount` they were read at.
    func vectors(
        from model: EmbeddingModel,
        in scope: SearchScope
    ) async throws -> (changeCount: Int, vectors: [(ChunkID, [Float])]) {
        try await database.read { [changes] db in
            // Read before the query, so a change committed in between makes
            // the next search load again rather than miss it.
            let changeCount = changes.value
            var sql = """
                SELECT embedding.chunkId, embedding.vector
                FROM embedding
                JOIN chunk ON chunk.id = embedding.chunkId
                JOIN document ON document.id = chunk.documentId
                WHERE embedding.modelId = ? AND embedding.modelRevision = ?
                """
            var arguments: StatementArguments = [model.id, model.revision]
            if case .collection(let collectionID) = scope {
                sql += " AND document.collectionId = ?"
                arguments += [collectionID]
            }
            sql += " ORDER BY chunk.rowid"
            let vectors = try Row.fetchAll(db, sql: sql, arguments: arguments).map { row in
                (row[0] as ChunkID, [Float](float32Data: row[1]))
            }
            return (changeCount, vectors)
        }
    }
}
