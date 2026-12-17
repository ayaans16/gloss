import Foundation
import GlossCore
import GRDB
import Testing

@testable import GlossIndex

struct ContentTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func savedContentReadsBackUnchanged() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["Old"])
        let (pages, chunks) = TemporaryStore.content(["Coupling 👩🏽‍🔬", "Cohesion"], for: document.id)

        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)

        #expect(try await store.pages(of: document.id) == pages)
        #expect(try await store.chunks(of: document.id) == chunks)
        let saved = try #require(try await store.document(document.id))
        #expect(saved.pageCount == 2)
        #expect(saved.status == .embedding)
    }

    @Test func savingAgainReplacesTheSearchIndexToo() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["Coupling"])
        let (pages, chunks) = TemporaryStore.content(["Cohesion"], for: document.id)

        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)

        #expect(try await temporary.search("coupling").isEmpty)
        #expect(try await temporary.search("cohesion") == ["Cohesion"])
        try await temporary.checkSearchIndex()
    }

    @Test func failedSaveKeepsTheOldContent() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["Coupling"])
        let (pages, chunks) = TemporaryStore.content(["Cohesion"], for: document.id)

        await #expect(throws: DatabaseError.self) {
            try await store.saveContent(pages: pages, chunks: chunks + chunks, for: document.id)
        }

        #expect(try await store.pages(of: document.id).map(\.text) == ["Coupling"])
        #expect(try await temporary.search("coupling") == ["Coupling"])
        try await temporary.checkSearchIndex()
    }

    @Test func searchIgnoresCaseAndDiacritics() async throws {
        _ = try await temporary.addDocument(named: "a.txt", pages: ["The Poincaré conjecture", "Other"])

        #expect(try await temporary.search("POINCARE") == ["The Poincaré conjecture"])
    }

    @Test func searchStaysLinkedAfterVacuum() async throws {
        let first = try await temporary.addDocument(named: "a.txt", pages: ["alpha", "beta"])
        _ = try await temporary.addDocument(named: "b.txt", pages: ["gamma", "delta"])
        try await store.deleteDocument(first.id)

        try await store.database.vacuum()

        #expect(try await temporary.search("gamma") == ["gamma"])
        #expect(try await temporary.search("delta") == ["delta"])
        try await temporary.checkSearchIndex()
    }

    @Test func statusChangesAreSaved() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])

        try await store.setStatus(.failed, for: document.id, errorMessage: "Unreadable")
        var saved = try #require(try await store.document(document.id))
        #expect(saved.status == .failed)
        #expect(saved.errorMessage == "Unreadable")
        #expect(saved.indexedAt == nil)

        try await store.setStatus(.ready, for: document.id)
        saved = try #require(try await store.document(document.id))
        #expect(saved.errorMessage == nil)
        #expect(saved.indexedAt != nil)
    }

    @Test func deletedDocumentCannotBeUpdated() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["A"])
        try await store.deleteDocument(document.id)
        let (pages, chunks) = TemporaryStore.content(["A"], for: document.id)

        await #expect(throws: GlossStore.StoreError.documentNotFound) {
            try await store.setStatus(.ready, for: document.id)
        }
        await #expect(throws: GlossStore.StoreError.documentNotFound) {
            try await store.saveContent(pages: pages, chunks: chunks, for: document.id)
        }
    }
}
