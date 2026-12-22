import Foundation
import GlossEmbed
import GlossIndex
import GlossRetrieve

@MainActor
struct AppDependencies {
    let library: LibraryModel
    let ask: AskModel

    init() throws {
        let store = try GlossStore(directory: .applicationSupportDirectory)
        let embedder = NLContextualEmbedder()
        let indexer = DocumentIndexer(store: store, embedder: embedder)
        let retriever = HybridRetriever(store: store, vectors: VectorCache(store: store), embedder: embedder)
        library = LibraryModel(store: store, indexer: indexer)
        ask = AskModel(retriever: retriever, store: store)
    }
}
