import Foundation
import GlossEmbed
import GlossIndex

@MainActor
struct AppDependencies {
    let library: LibraryModel

    init() throws {
        let store = try GlossStore(directory: .applicationSupportDirectory)
        let indexer = DocumentIndexer(store: store, embedder: NLContextualEmbedder())
        library = LibraryModel(store: store, indexer: indexer)
    }
}
