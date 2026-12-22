import Foundation
import GlossCore
import GRDB
import Testing

@testable import GlossIndex

struct HistoryTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @discardableResult
    private func ask(
        _ question: String,
        in chatID: ChatID,
        at seconds: TimeInterval,
        collection: CollectionID? = nil,
        sources: [ChunkID] = []
    ) async throws -> LoggedQuestion {
        let logged = LoggedQuestion(
            id: QuestionID(),
            chatID: chatID,
            collectionID: collection,
            question: question,
            reply: SavedReply(
                outcome: .answered,
                searchedQuestion: nil,
                text: "Yes [S1].",
                sources: sources,
                passages: sources,
                usedVectorSearch: true
            ),
            createdAt: Date(timeIntervalSince1970: seconds)
        )
        try await store.log(logged)
        return logged
    }

    private func chats() async throws -> [ChatSummary] {
        for try await chats in store.chatUpdates() { return chats }
        return []
    }

    @Test func questionsComeBackInOrder() async throws {
        let chat = ChatID()
        let second = try await ask("And why?", in: chat, at: 20, sources: [ChunkID()])
        let first = try await ask("What is cohesion?", in: chat, at: 10)
        try await ask("Something else", in: ChatID(), at: 15)

        #expect(try await store.questions(in: chat) == [first, second])
    }

    @Test func chatsAreNamedByTheirFirstQuestionLatestFirst() async throws {
        let (old, new) = (ChatID(), ChatID())
        try await ask("New chat", in: new, at: 15)
        try await ask("Old chat", in: old, at: 10)
        #expect(try await chats().map(\.title) == ["New chat", "Old chat"])

        try await ask("Follow-up", in: old, at: 20)
        #expect(try await chats() == [
            ChatSummary(id: old, title: "Old chat", questionCount: 2, lastAskedAt: Date(timeIntervalSince1970: 20)),
            ChatSummary(id: new, title: "New chat", questionCount: 1, lastAskedAt: Date(timeIntervalSince1970: 15)),
        ])
    }

    @Test func deletingAChatKeepsTheOthers() async throws {
        let (deleted, kept) = (ChatID(), ChatID())
        try await ask("A", in: deleted, at: 1)
        try await ask("B", in: deleted, at: 2)
        try await ask("C", in: kept, at: 3)

        try await store.deleteChat(deleted)
        #expect(try await chats().map(\.id) == [kept])

        try await store.deleteAllChats()
        #expect(try await chats().isEmpty)
    }

    @Test func chatsOutliveTheirCollection() async throws {
        let collection = try await store.addCollection(named: "CIS3760")
        let chat = ChatID()
        try await ask("Before", in: chat, at: 1, collection: collection.id)
        #expect(try await store.questions(in: chat).map(\.collectionID) == [collection.id])

        try await store.deleteCollection(collection.id)
        try await ask("After", in: chat, at: 2, collection: collection.id)

        #expect(try await store.questions(in: chat).map(\.collectionID) == [nil, nil])
    }

    @Test func libraryFromTheFirstVersionStillOpens() async throws {
        let directory = temporary.directory.appending(path: "old")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let path = directory.appending(path: "gloss.sqlite").path(percentEncoded: false)
        do {
            let old = try DatabaseQueue(path: path)
            try Schema.migrator.migrate(old, upTo: "v1")
            try await old.write { db in
                try DocumentCollection(id: CollectionID(), name: "Kept", createdAt: .now).insert(db)
            }
            try old.close()
        }

        let store = try GlossStore(directory: directory)

        #expect(try await store.collections().map(\.name) == ["Kept"])
        for try await chats in store.chatUpdates() {
            #expect(chats.isEmpty)
            break
        }
    }
}
