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

    let id: QuestionID
    let question: String
    let askedAt: Date
    /// What was searched for. Differs from `question` for a follow-up.
    var searchedQuestion: String?
    /// What the search returned, best match first.
    var passages: [Passage] = []
    var usedVectorSearch = true
    var state = State.searching
    /// True for a reply from the history that has lost some of its passages.
    var isMissingPassages = false

    init(question: String) {
        id = QuestionID()
        self.question = question
        askedAt = .now
    }

    init(_ logged: LoggedQuestion, passages available: [ChunkID: Passage]) {
        let reply = logged.reply
        id = logged.id
        question = logged.question
        askedAt = logged.createdAt
        searchedQuestion = reply.searchedQuestion
        passages = reply.passages.compactMap { available[$0] }
        usedVectorSearch = reply.usedVectorSearch
        state = switch reply.outcome {
        case .answered: .answered(reply.answer(from: available))
        case .unsupported: .unsupported(reply.answer(from: available))
        case .notFound: .notFound
        case .passages: .passages
        }
        isMissingPassages = !reply.chunkIDs.isSubset(of: available.keys)
    }

    /// Nil unless the reply is finished. One that was stopped or failed isn't
    /// worth keeping.
    var savedReply: SavedReply? {
        let (outcome, answer): (SavedReply.Outcome, CitedAnswer?)
        switch state {
        case .answered(let cited): (outcome, answer) = (.answered, cited)
        case .unsupported(let cited): (outcome, answer) = (.unsupported, cited)
        case .notFound: (outcome, answer) = (.notFound, nil)
        case .passages: (outcome, answer) = (.passages, nil)
        case .searching, .writing, .stopped, .failed: return nil
        }
        return SavedReply(
            outcome: outcome,
            searchedQuestion: searchedQuestion,
            answer: answer,
            passages: passages,
            usedVectorSearch: usedVectorSearch
        )
    }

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

private extension Turn {
    mutating func show(_ result: RetrievalResult) {
        passages = result.passages.map(\.passage)
        usedVectorSearch = result.usedVectorSearch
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
    private(set) var history: [ChatSummary] = []
    /// Shown in an alert, then cleared.
    var message: String?
    private(set) var availability: GeneratorAvailability

    private let engine: AnswerEngine
    private let retriever: any Retriever
    private let store: GlossStore
    private var chatID = ChatID()
    private var work: Task<Void, Never>?

    init(engine: AnswerEngine, retriever: any Retriever, store: GlossStore) {
        self.engine = engine
        self.retriever = retriever
        self.store = store
        availability = engine.availability
        Task { await followHistory() }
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
                        $0.show(result)
                        $0.state = result.isRelevant ? .passages : .notFound
                    }
                }
                save(turn.id, in: scope)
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
        chatID = ChatID()
    }

    // MARK: - History

    func open(_ chat: ChatSummary) async {
        guard chat.id != chatID else { return }
        await perform { store in
            let questions = try await store.questions(in: chat.id)
            let ids = questions.reduce(into: Set<ChunkID>()) { $0.formUnion($1.reply.chunkIDs) }
            let passages = try await store.passages(for: Array(ids))
            let passagesByID = Dictionary(uniqueKeysWithValues: passages.map { ($0.id, $0) })

            work?.cancel()
            chatID = chat.id
            turns = questions.map { Turn($0, passages: passagesByID) }
            scope = questions.last?.collectionID.map(SearchScope.collection) ?? .allDocuments
        }
    }

    func delete(_ chat: ChatSummary) async {
        if chat.id == chatID { startNewChat() }
        await perform { try await $0.deleteChat(chat.id) }
    }

    func deleteHistory() async {
        startNewChat()
        await perform { try await $0.deleteAllChats() }
    }

    private func followHistory() async {
        do {
            for try await chats in store.chatUpdates() {
                history = chats
            }
        } catch {
            message = error.localizedDescription
        }
    }

    private func save(_ id: Turn.ID, in scope: SearchScope) {
        guard let turn = turns.first(where: { $0.id == id }), let reply = turn.savedReply else { return }
        let collectionID: CollectionID? = if case .collection(let id) = scope { id } else { nil }
        let logged = LoggedQuestion(
            id: turn.id,
            chatID: chatID,
            collectionID: collectionID,
            question: turn.question,
            reply: reply,
            createdAt: turn.askedAt
        )
        // On its own, so starting a new chat right away can't cancel it.
        Task { await perform { try await $0.log(logged) } }
    }

    private func perform(_ change: (GlossStore) async throws -> Void) async {
        do {
            try await change(store)
        } catch {
            message = error.localizedDescription
        }
    }

    // MARK: - Reader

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
                    turn.show(result)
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
