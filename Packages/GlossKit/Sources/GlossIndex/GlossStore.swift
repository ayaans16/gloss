import Foundation
import GlossCore
import GRDB

/// The database and the imported files, kept together in one directory.
public final class GlossStore: Sendable {
    public enum ImportResult: Hashable, Sendable {
        case added(Document)
        /// The same file was imported before. Holds the existing document.
        case duplicate(Document)
    }

    public struct Library: Hashable, Sendable {
        public let collections: [DocumentCollection]
        public let documents: [Document]
    }

    public struct Stats: Hashable, Sendable {
        public let documentCount: Int
        public let pageCount: Int
        public let chunkCount: Int
        /// In bytes.
        public let databaseSize: Int64
    }

    public enum StoreError: Error, Equatable {
        case unsupportedFileType
        case documentNotFound
    }

    let database: DatabasePool
    private let filesDirectory: URL
    let changes: ChangeCounter
    private let changeObservation: AnyDatabaseCancellable

    public init(directory: URL) throws {
        filesDirectory = directory.appending(path: "Files", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: filesDirectory, withIntermediateDirectories: true)

        let databaseURL = directory.appending(path: "gloss.sqlite")
        database = try DatabasePool(path: databaseURL.path(percentEncoded: false))
        try Schema.migrator.migrate(database)

        let changes = ChangeCounter()
        self.changes = changes
        changeObservation = DatabaseRegionObservation(
            tracking: Table("document"), Table("chunk"), Table("embedding")
        ).start(in: database) { [changes] _ in
            changes.stopCounting()
        } onChange: { [changes] _ in
            changes.increment()
        }

        #if os(iOS)
        // Lets indexing continue in the background after the first unlock.
        // Imported files take on the protection of their directory.
        for path in ["Files", "gloss.sqlite", "gloss.sqlite-wal", "gloss.sqlite-shm"] {
            let url = directory.appending(path: path)
            guard FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) else { continue }
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                ofItemAtPath: url.path(percentEncoded: false)
            )
        }
        #endif
    }

    // MARK: - Library

    /// The current library, then a new value after every change to it.
    public func libraryUpdates() -> some AsyncSequence<Library, any Error> & Sendable {
        ValueObservation
            .tracking { db in
                Library(
                    collections: try Self.collectionsByName.fetchAll(db),
                    documents: try Self.newestDocuments.fetchAll(db)
                )
            }
            .removeDuplicates()
            .values(in: database)
    }

    public func stats() async throws -> Stats {
        let counts = try await database.read { db in
            (
                documents: try Document.fetchCount(db),
                pages: try Page.fetchCount(db),
                chunks: try Chunk.fetchCount(db)
            )
        }
        let size = ["", "-wal"].reduce(Int64(0)) { total, suffix in
            let attributes = try? FileManager.default.attributesOfItem(atPath: database.path + suffix)
            return total + (attributes?[.size] as? Int64 ?? 0)
        }
        return Stats(
            documentCount: counts.documents,
            pageCount: counts.pages,
            chunkCount: counts.chunks,
            databaseSize: size
        )
    }

    private static var collectionsByName: QueryInterfaceRequest<DocumentCollection> {
        DocumentCollection.order(
            DocumentCollection.Columns.name.collating(.localizedCaseInsensitiveCompare)
        )
    }

    private static var newestDocuments: QueryInterfaceRequest<Document> {
        Document.order(Document.Columns.importedAt.desc)
    }

    // MARK: - Collections

    public func collections() async throws -> [DocumentCollection] {
        try await database.read { db in
            try Self.collectionsByName.fetchAll(db)
        }
    }

    public func addCollection(named name: String) async throws -> DocumentCollection {
        try await database.write { db in
            try DocumentCollection(id: CollectionID(), name: name, createdAt: .now).insertAndFetch(db)
        }
    }

    /// Documents in the collection are kept, outside of any collection.
    public func deleteCollection(_ id: CollectionID) async throws {
        _ = try await database.write { db in
            try DocumentCollection.deleteOne(db, key: id)
        }
    }

    // MARK: - Documents

    /// Returns the newest documents first, from every collection if
    /// `collectionID` is nil.
    public func documents(in collectionID: CollectionID? = nil) async throws -> [Document] {
        try await database.read { db in
            var request = Self.newestDocuments
            if let collectionID {
                request = request.filter(Document.Columns.collectionID == collectionID)
            }
            return try request.fetchAll(db)
        }
    }

    public func document(_ id: DocumentID) async throws -> Document? {
        try await database.read { db in
            try Document.fetchOne(db, key: id)
        }
    }

    /// Copies the file into the store and queues it for indexing, unless the
    /// same file is already there.
    public func importFile(at url: URL, into collectionID: CollectionID? = nil) async throws -> ImportResult {
        guard let kind = Document.Kind(fileExtension: url.pathExtension) else {
            throw StoreError.unsupportedFileType
        }

        let id = DocumentID()
        let copy = fileURL(for: id, fileName: url.lastPathComponent)
        var keepsCopy = false
        defer {
            if !keepsCopy {
                try? FileManager.default.removeItem(at: copy)
            }
        }
        try FileManager.default.copyItem(at: url, to: copy)

        let document = Document(
            id: id,
            collectionID: collectionID,
            title: url.deletingPathExtension().lastPathComponent,
            fileName: url.lastPathComponent,
            kind: kind,
            sha256: try FileHash.sha256(of: copy),
            pageCount: 0,
            status: .queued,
            importedAt: .now
        )
        let result = try await database.write { db -> ImportResult in
            let sameFile = Document.filter(Document.Columns.sha256 == document.sha256)
            if let existing = try sameFile.fetchOne(db) {
                return .duplicate(existing)
            }
            return .added(try document.insertAndFetch(db))
        }

        if case .added = result {
            keepsCopy = true
        }
        return result
    }

    /// Deletes the document, everything indexed from it, and its file.
    public func deleteDocument(_ id: DocumentID) async throws {
        try await database.write { [self] db in
            guard let document = try Document.fetchOne(db, key: id) else { return }
            try document.delete(db)

            // Inside the transaction, so a failure here keeps the document in
            // the library where it can be deleted again.
            do {
                try FileManager.default.removeItem(at: fileURL(for: document))
            } catch CocoaError.fileNoSuchFile {}
        }
    }

    /// Pass nil to take the document out of its collection.
    public func moveDocument(_ id: DocumentID, to collectionID: CollectionID?) async throws {
        try await database.write { db in
            try Self.update(id, in: db) { $0.collectionID = collectionID }
        }
    }

    /// Discards anything read from the document, so it's indexed from scratch.
    public func requeueDocument(_ id: DocumentID) async throws {
        try await database.write { db in
            try Self.update(id, in: db) {
                $0.status = .queued
                $0.errorMessage = nil
                $0.indexedAt = nil
            }
            try Page.filter(Page.Columns.documentID == id).deleteAll(db)
        }
    }

    /// The oldest document that isn't fully indexed, or whose vectors came from
    /// a model that isn't in `models`.
    public func nextDocumentToIndex(
        with models: Set<EmbeddingModel>,
        excluding excludedIDs: Set<DocumentID> = []
    ) async throws -> Document? {
        try await database.read { db in
            let unfinished: [Document.Status] = [.queued, .extracting, .embedding]
            let outdated = Self.chunksNeedingEmbedding(with: models).select(Chunk.Columns.documentID)
            return try Document
                .filter(
                    unfinished.contains(Document.Columns.status)
                        || (Document.Columns.status == Document.Status.ready
                            && outdated.contains(Document.Columns.id))
                )
                .filter(!excludedIDs.contains(Document.Columns.id))
                .order(Document.Columns.importedAt)
                .fetchOne(db)
        }
    }

    public func setStatus(
        _ status: Document.Status,
        for id: DocumentID,
        errorMessage: String? = nil
    ) async throws {
        try await database.write { db in
            try Self.update(id, in: db) {
                $0.status = status
                $0.errorMessage = errorMessage
                $0.indexedAt = status == .ready ? .now : nil
            }
        }
    }

    public func fileURL(for document: Document) -> URL {
        fileURL(for: document.id, fileName: document.fileName)
    }

    private func fileURL(for id: DocumentID, fileName: String) -> URL {
        filesDirectory
            .appending(path: id.rawValue.uuidString)
            .appendingPathExtension((fileName as NSString).pathExtension.lowercased())
    }

    // MARK: - Pages and chunks

    /// Keeps a page while the rest of its document is still being read, so an
    /// interrupted document can pick up where it stopped.
    public func saveExtractedPage(_ page: Page) async throws {
        try await database.write { db in
            try Page
                .filter(Page.Columns.documentID == page.documentID && Page.Columns.number == page.number)
                .deleteAll(db)
            try page.insert(db)
        }
    }

    /// Saves the text of a document, replacing any saved before, and marks the
    /// document as ready for embedding.
    public func saveContent(pages: [Page], chunks: [Chunk], for id: DocumentID) async throws {
        try await database.write { db in
            try Self.update(id, in: db) {
                $0.pageCount = pages.count
                $0.status = .embedding
                $0.errorMessage = nil
                $0.indexedAt = nil
            }
            // Chunks go with their pages.
            try Page.filter(Page.Columns.documentID == id).deleteAll(db)
            for page in pages {
                try page.insert(db)
            }
            for chunk in chunks {
                try chunk.insert(db)
            }
        }
    }

    public func pages(of id: DocumentID) async throws -> [Page] {
        try await database.read { db in
            try Page
                .filter(Page.Columns.documentID == id)
                .order(Page.Columns.number)
                .fetchAll(db)
        }
    }

    public func page(_ id: PageID) async throws -> Page? {
        try await database.read { db in
            try Page.fetchOne(db, key: id)
        }
    }

    public func chunks(of id: DocumentID) async throws -> [Chunk] {
        try await database.read { db in
            try Chunk
                .filter(Chunk.Columns.documentID == id)
                .order(Chunk.Columns.ordinal)
                .fetchAll(db)
        }
    }

    // MARK: - Embeddings

    /// Chunks that have no vector, or one from a model that isn't in `models`.
    /// Looks through every document if `documentID` is nil.
    public func chunksNeedingEmbedding(
        with models: Set<EmbeddingModel>,
        in documentID: DocumentID? = nil
    ) async throws -> [Chunk] {
        try await database.read { db in
            var request = Self.chunksNeedingEmbedding(with: models)
                .order(Chunk.Columns.documentID, Chunk.Columns.ordinal)
            if let documentID {
                request = request.filter(Chunk.Columns.documentID == documentID)
            }
            return try request.fetchAll(db)
        }
    }

    private static func chunksNeedingEmbedding(
        with models: Set<EmbeddingModel>
    ) -> QueryInterfaceRequest<Chunk> {
        let isCurrent = models
            .map { model in
                EmbeddingRecord.Columns.modelID == model.id
                    && EmbeddingRecord.Columns.modelRevision == model.revision
            }
            .joined(operator: .or)
        let embedded = EmbeddingRecord
            .filter(isCurrent)
            .select(EmbeddingRecord.Columns.chunkID)
        return Chunk.filter(!embedded.contains(Chunk.Columns.id))
    }

    /// Replaces any vectors the chunks already have.
    public func saveEmbeddings(_ embeddings: [ChunkID: Embedding]) async throws {
        try await database.write { db in
            for (chunkID, embedding) in embeddings {
                try EmbeddingRecord(chunkID: chunkID, embedding: embedding).upsert(db)
            }
        }
    }

    private static func update(
        _ id: DocumentID,
        in db: Database,
        _ change: (inout Document) -> Void
    ) throws {
        guard var document = try Document.fetchOne(db, key: id) else { throw StoreError.documentNotFound }
        change(&document)
        try document.update(db)
    }
}
