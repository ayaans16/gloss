import Foundation
import GlossAnswer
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
        let engine = AnswerEngine(retriever: retriever, generator: FoundationModelGenerator())
        ask = AskModel(engine: engine, retriever: retriever, store: store)
    }
}
