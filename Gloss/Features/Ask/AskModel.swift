import Foundation
import GlossCore
import GlossIndex
import GlossRetrieve
import Observation

@MainActor
@Observable
final class AskModel {
    enum Phase {
        case idle
        case searching
        case finished(question: String, RetrievalResult)
    }

    var question = ""
    var scope = SearchScope.allDocuments
    private(set) var phase = Phase.idle
    /// Shown in an alert, then cleared.
    var message: String?

    private let retriever: HybridRetriever
    private let store: GlossStore
    private var search: Task<Void, Never>?

    init(retriever: HybridRetriever, store: GlossStore) {
        self.retriever = retriever
        self.store = store
    }

    func submit() {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }

        search?.cancel()
        phase = .searching
        let scope = scope
        search = Task { [retriever] in
            do {
                let result = try await retriever.retrieve(question, in: scope)
                guard !Task.isCancelled else { return }
                phase = .finished(question: question, result)
            } catch {
                guard !Task.isCancelled else { return }
                phase = .idle
                message = error.localizedDescription
            }
        }
    }

    func clear() {
        search?.cancel()
        phase = .idle
    }

    func fileURL(for document: Document) -> URL {
        store.fileURL(for: document)
    }

    func page(of passage: Passage) async throws -> Page? {
        try await store.page(passage.chunk.pageID)
    }
}
