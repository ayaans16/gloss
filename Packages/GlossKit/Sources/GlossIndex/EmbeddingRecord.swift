import Foundation
import GlossCore
import GRDB

struct EmbeddingRecord: FetchableRecord, PersistableRecord {
    static let databaseTableName = "embedding"

    enum Columns {
        static let chunkID = Column("chunkId")
        static let modelID = Column("modelId")
        static let modelRevision = Column("modelRevision")
        static let dimension = Column("dimension")
        static let vector = Column("vector")
    }

    let chunkID: ChunkID
    let embedding: Embedding

    init(chunkID: ChunkID, embedding: Embedding) {
        self.chunkID = chunkID
        self.embedding = embedding
    }

    init(row: Row) throws {
        chunkID = row[Columns.chunkID]
        embedding = Embedding(
            model: EmbeddingModel(id: row[Columns.modelID], revision: row[Columns.modelRevision]),
            vector: [Float](float32Data: row[Columns.vector])
        )
    }

    func encode(to container: inout PersistenceContainer) {
        container[Columns.chunkID] = chunkID
        container[Columns.modelID] = embedding.model.id
        container[Columns.modelRevision] = embedding.model.revision
        container[Columns.dimension] = embedding.vector.count
        container[Columns.vector] = embedding.vector.float32Data
    }
}

extension [Float] {
    init(float32Data data: Data) {
        self.init(unsafeUninitializedCapacity: data.count / MemoryLayout<Float>.stride) { buffer, count in
            count = data.copyBytes(to: buffer) / MemoryLayout<Float>.stride
        }
    }

    var float32Data: Data {
        withUnsafeBytes { Data($0) }
    }
}
