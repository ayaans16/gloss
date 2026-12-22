import Foundation
import GlossCore
import GlossIndex
import GlossRetrieve

/// A store in its own directory, deleted along with this object. Every page is
/// one chunk, embedded with a `TopicEmbedder`.
final class RetrievalFixture {
    let directory: URL
    let store: GlossStore
    let vectors: VectorCache

    init() throws {
        directory = FileManager.default.temporaryDirectory.appending(path: "gloss-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        store = try GlossStore(directory: directory.appending(path: "store"))
        vectors = VectorCache(store: store)
    }

    deinit {
        try? FileManager.default.removeItem(at: directory)
    }

    func retriever(
        embedder: TopicEmbedder = TopicEmbedder(),
        _ configure: (inout HybridRetriever.Configuration) -> Void = { _ in }
    ) -> HybridRetriever {
        var configuration = HybridRetriever.Configuration()
        configure(&configuration)
        return HybridRetriever(store: store, vectors: vectors, embedder: embedder, configuration: configuration)
    }

    @discardableResult
    func addDocument(
        named name: String,
        pages texts: [String],
        in collectionID: CollectionID? = nil
    ) async throws -> Document {
        let source = directory.appending(path: name)
        try texts.joined(separator: "\n").write(to: source, atomically: true, encoding: .utf8)
        let document = switch try await store.importFile(at: source, into: collectionID) {
        case .added(let document), .duplicate(let document): document
        }

        let pages = texts.enumerated().map { index, text in
            Page(id: PageID(), documentID: document.id, number: index + 1, text: text, isOCR: false)
        }
        let chunks = pages.enumerated().map { index, page in
            Chunk(
                id: ChunkID(),
                documentID: document.id,
                pageID: page.id,
                pageNumber: page.number,
                ordinal: index,
                text: page.text,
                characterRange: 0..<page.text.count,
                tokenEstimate: page.text.count / 4
            )
        }
        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)

        var embeddings: [ChunkID: Embedding] = [:]
        for chunk in chunks {
            embeddings[chunk.id] = try await TopicEmbedder().embed(chunk.text)
        }
        try await store.saveEmbeddings(embeddings)
        return document
    }
}

extension RetrievalResult {
    /// "file name, page number" for each passage, best first.
    var sources: [String] {
        passages.map { "\($0.passage.document.fileName) p\($0.passage.chunk.pageNumber)" }
    }
}
