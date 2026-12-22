import Foundation
import GlossAnswer
import GlossCore
import GlossIndex
import GlossRetrieve
import Observation

/// A question in the thread, and everything found or written for it.
struct Turn: Identifiable {
    enum State {
        case searching
        case writing(CitedAnswer)
        case answered(CitedAnswer)
        case unsupported(CitedAnswer)
        case notFound
        /// Search-only: the passages are the result.
        case passages
        case stopped(CitedAnswer?)
        case failed(String)
    }

    let id = UUID()
    let question: String
    /// What was searched for. Differs from `question` for a follow-up.
    var searchedQuestion: String?
    var result = RetrievalResult.empty
    var state = State.searching

    /// What a follow-up can build on, if the model got as far as a verdict.
    var exchange: Exchange? {
        let question = searchedQuestion ?? question
        return switch state {
        case .answered(let answer): Exchange(question: question, outcome: .answered(answer))
        case .unsupported(let answer): Exchange(question: question, outcome: .unsupported(answer))
        case .notFound: Exchange(question: question, outcome: .notFound)
        default: nil
        }
    }
}

@MainActor
@Observable
final class AskModel {
    var draft = ""
    var scope = SearchScope.allDocuments
    /// Set by the user. Without the answer model, search is all there is.
    var prefersPassagesOnly = false
    private(set) var turns: [Turn] = []
    private(set) var availability: GeneratorAvailability

    private let engine: AnswerEngine
    private let retriever: any Retriever
    private let store: GlossStore
    private var work: Task<Void, Never>?

    init(engine: AnswerEngine, retriever: any Retriever, store: GlossStore) {
        self.engine = engine
        self.retriever = retriever
        self.store = store
        availability = engine.availability
    }

    var writesAnswers: Bool { availability == .available && !prefersPassagesOnly }

    var isWorking: Bool {
        switch turns.last?.state {
        case .searching, .writing: true
        default: false
        }
    }

    var canSubmit: Bool {
        !isWorking && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Apple Intelligence can be turned on, or finish downloading, while the
    /// app is in the background.
    func refreshAvailability() {
        availability = engine.availability
    }

    func prewarm() {
        if writesAnswers { engine.prewarm() }
    }

    func submit() {
        guard canSubmit else { return }
        let question = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        draft = ""
        refreshAvailability()

        let previous = turns.last?.exchange
        let turn = Turn(question: question)
        turns.append(turn)
        let scope = scope
        work = Task {
            do {
                if writesAnswers {
                    try await answer(question, in: scope, after: previous, for: turn.id)
                } else {
                    let result = try await retriever.retrieve(question, in: scope)
                    try Task.checkCancellation()
                    update(turn.id) {
                        $0.result = result
                        $0.state = result.isRelevant ? .passages : .notFound
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                update(turn.id) { $0.state = .failed(Self.message(for: error)) }
            }
        }
    }

    func stop() {
        work?.cancel()
        guard let turn = turns.last, isWorking else { return }
        update(turn.id) {
            if case .writing(let answer) = $0.state { $0.state = .stopped(answer) } else { $0.state = .stopped(nil) }
        }
    }

    func startNewChat() {
        work?.cancel()
        turns = []
    }

    func fileURL(for document: Document) -> URL {
        store.fileURL(for: document)
    }

    func page(of passage: Passage) async throws -> Page? {
        try await store.page(passage.chunk.pageID)
    }

    private func answer(
        _ question: String,
        in scope: SearchScope,
        after previous: Exchange?,
        for id: Turn.ID
    ) async throws {
        for try await event in engine.answer(question, in: scope, after: previous) {
            try Task.checkCancellation()
            update(id) { turn in
                switch event {
                case .retrieved(let searched, let result):
                    turn.searchedQuestion = searched
                    turn.result = result
                case .partial(let answer): turn.state = .writing(answer)
                case .finished(.answered(let answer)): turn.state = .answered(answer)
                case .finished(.unsupported(let answer)): turn.state = .unsupported(answer)
                case .finished(.notFound): turn.state = .notFound
                }
            }
        }
    }

    private func update(_ id: Turn.ID, _ change: (inout Turn) -> Void) {
        guard let index = turns.firstIndex(where: { $0.id == id }) else { return }
        change(&turns[index])
    }

    private static func message(for error: any Error) -> String {
        switch error as? GeneratorError {
        case .tooLong: "That question is too long for the on-device model. Try a shorter one."
        case .refused: "The model declined to answer this."
        case .unsupportedLanguage: "The model can’t write answers in this language yet."
        case .busy: "The model is busy. Try again in a moment."
        case .failed: "The model couldn’t write an answer."
        case nil: error.localizedDescription
        }
    }
}
