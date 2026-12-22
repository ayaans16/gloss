import Foundation
import GlossCore
import GlossIndex
import GlossIngest

/// Imports a folder of documents into a store and indexes them.
enum Corpus {
    struct Summary: Codable, Hashable {
        let documents: Int
        let pages: Int
        let chunks: Int
        let indexingSeconds: Double

        var pagesPerMinute: Double {
            indexingSeconds > 0 ? Double(pages) / indexingSeconds * 60 : 0
        }
    }

    enum CorpusError: Error, CustomStringConvertible {
        case empty(URL)
        case notIndexed([String])

        var description: String {
            switch self {
            case .empty(let url):
                "No documents were found in \(url.path(percentEncoded: false))."
            case .notIndexed(let problems):
                "Some documents weren't indexed:\n" + problems.map { "  \($0)" }.joined(separator: "\n")
            }
        }
    }

    /// Each folder directly inside `root` becomes a collection named after it.
    /// Files directly inside `root` belong to no collection.
    static func index(
        _ root: URL,
        into store: GlossStore,
        embedder: any Embedder,
        chunker: Chunker
    ) async throws -> (summary: Summary, collections: [String: CollectionID]) {
        var collections: [String: CollectionID] = [:]
        for entry in try contents(of: root) {
            if try entry.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true {
                let collection = try await store.addCollection(named: entry.lastPathComponent)
                collections[collection.name] = collection.id
                for file in try contents(of: entry) {
                    try await importIfSupported(file, into: collection.id, store: store)
                }
            } else {
                try await importIfSupported(entry, into: nil, store: store)
            }
        }

        let documents = try await store.documents()
        guard !documents.isEmpty else { throw CorpusError.empty(root) }

        let start = ContinuousClock.now
        await DocumentIndexer(store: store, embedder: embedder, chunker: chunker).indexPendingDocuments()
        let elapsed = ContinuousClock.now - start

        let indexed = try await store.documents()
        let problems = indexed
            .filter { $0.status != .ready }
            .map { "\($0.fileName): \($0.errorMessage ?? $0.status.rawValue)" }
        guard problems.isEmpty else { throw CorpusError.notIndexed(problems) }

        let stats = try await store.stats()
        let summary = Summary(
            documents: stats.documentCount,
            pages: stats.pageCount,
            chunks: stats.chunkCount,
            indexingSeconds: Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) / 1e18
        )
        return (summary, collections)
    }

    private static func contents(of directory: URL) throws -> [URL] {
        try FileManager.default
            .contentsOfDirectory(at: directory, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    private static func importIfSupported(_ file: URL, into collectionID: CollectionID?, store: GlossStore) async throws {
        // A README describes the corpus rather than being part of it.
        guard file.deletingPathExtension().lastPathComponent.lowercased() != "readme",
              Document.Kind(fileExtension: file.pathExtension) != nil
        else { return }
        _ = try await store.importFile(at: file, into: collectionID)
    }
}
