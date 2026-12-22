import Foundation
import GlossCore
import GRDB

@testable import GlossIndex

/// A store in its own directory, deleted along with this object.
final class TemporaryStore {
    let directory: URL
    let store: GlossStore

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "gloss-\(UUID().uuidString)")
        store = try GlossStore(directory: directory.appending(path: "store"))
        try FileManager.default.createDirectory(
            at: directory.appending(path: "source"),
            withIntermediateDirectories: true
        )
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    var storedFiles: [String] {
        get throws {
            try FileManager.default.contentsOfDirectory(
                atPath: directory.appending(path: "store/Files").path(percentEncoded: false)
            )
        }
    }

    func sourceFile(named name: String, contents: String) throws -> URL {
        let url = directory.appending(path: "source/\(name)")
        try contents.write(to: url, atomically: true, encoding: .utf8)
        return url
    }

    /// Imports a text file holding the pages, and saves one chunk per page.
    @discardableResult
    func addDocument(
        named name: String,
        pages texts: [String],
        in collectionID: CollectionID? = nil
    ) async throws -> Document {
        let source = try sourceFile(named: name, contents: texts.joined(separator: "\n"))
        let document = switch try await store.importFile(at: source, into: collectionID) {
        case .added(let document), .duplicate(let document): document
        }
        let (pages, chunks) = Self.content(texts, for: document.id)
        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)
        return document
    }

    static func content(_ texts: [String], for id: DocumentID) -> (pages: [Page], chunks: [Chunk]) {
        let pages = texts.enumerated().map { index, text in
            Page(id: PageID(), documentID: id, number: index + 1, text: text, isOCR: false)
        }
        let chunks = pages.enumerated().map { index, page in
            Chunk(
                id: ChunkID(),
                documentID: id,
                pageID: page.id,
                pageNumber: page.number,
                ordinal: index,
                text: page.text,
                characterRange: 0..<page.text.count,
                tokenEstimate: page.text.count / 4
            )
        }
        return (pages, chunks)
    }

    func search(_ query: String) async throws -> [String] {
        try await store.database.read { db in
            try String.fetchAll(db, sql: """
                SELECT chunk.text
                FROM chunk_fts JOIN chunk ON chunk.rowid = chunk_fts.rowid
                WHERE chunk_fts MATCH ?
                ORDER BY rank
                """, arguments: [query])
        }
    }

    /// Throws if the search index has drifted from the chunk table.
    func checkSearchIndex() async throws {
        try await store.database.write { db in
            try db.execute(sql: "INSERT INTO chunk_fts(chunk_fts, rank) VALUES ('integrity-check', 1)")
        }
    }

    func rowCounts() async throws -> [String: Int] {
        try await store.database.read { db in
            try ["document", "page", "chunk", "embedding"].reduce(into: [:]) { counts, table in
                counts[table] = try Int.fetchOne(db, sql: "SELECT count(*) FROM \(table)")
            }
        }
    }
}
