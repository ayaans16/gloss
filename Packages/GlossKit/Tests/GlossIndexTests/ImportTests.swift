import Foundation
import GlossCore
import GlossIndex
import Testing

struct ImportTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    @Test func importCopiesTheFileAndQueuesIt() async throws {
        let source = try temporary.sourceFile(named: "Week 5.TXT", contents: "abc")

        guard case .added(let document) = try await store.importFile(at: source) else {
            Issue.record("Expected a new document")
            return
        }

        #expect(document.title == "Week 5")
        #expect(document.fileName == "Week 5.TXT")
        #expect(document.kind == .text)
        #expect(document.status == .queued)
        #expect(document.collectionID == nil)
        #expect(document.sha256 == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(try String(contentsOf: store.fileURL(for: document), encoding: .utf8) == "abc")
        #expect(try await store.documents() == [document])
    }

    @Test func sameContentsUnderAnotherNameIsADuplicate() async throws {
        let first = try temporary.sourceFile(named: "Week5.txt", contents: "same")
        let second = try temporary.sourceFile(named: "Week5 copy.md", contents: "same")

        guard case .added(let original) = try await store.importFile(at: first) else {
            Issue.record("Expected a new document")
            return
        }

        #expect(try await store.importFile(at: second) == .duplicate(original))
        #expect(try await store.documents().count == 1)
        #expect(try temporary.storedFiles.count == 1)
    }

    @Test func simultaneousImportsOfOneFileAddItOnce() async throws {
        let source = try temporary.sourceFile(named: "Week5.txt", contents: "same")
        let store = store

        let added = try await withThrowingTaskGroup(of: Bool.self) { group in
            for _ in 0..<8 {
                group.addTask {
                    if case .added = try await store.importFile(at: source) { true } else { false }
                }
            }
            return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }

        #expect(added == 1)
        #expect(try temporary.storedFiles.count == 1)
    }

    @Test func failedImportLeavesNothingBehind() async throws {
        let slides = try temporary.sourceFile(named: "Week5.pptx", contents: "slides")
        let missing = temporary.directory.appending(path: "missing.pdf")
        let notes = try temporary.sourceFile(named: "notes.txt", contents: "notes")

        await #expect(throws: GlossStore.StoreError.unsupportedFileType) {
            try await store.importFile(at: slides)
        }
        await #expect(throws: CocoaError.self) {
            try await store.importFile(at: missing)
        }
        await #expect(throws: (any Error).self, "The collection doesn't exist") {
            try await store.importFile(at: notes, into: CollectionID())
        }

        #expect(try await store.documents().isEmpty)
        #expect(try temporary.storedFiles.isEmpty)
    }

    @Test func documentsSurviveReopening() async throws {
        let document = try await temporary.addDocument(named: "a.txt", pages: ["One", "Two"])

        let reopened = try GlossStore(directory: temporary.directory.appending(path: "store"))

        #expect(try await reopened.document(document.id)?.status == .embedding)
        #expect(try await reopened.chunks(of: document.id).map(\.text) == ["One", "Two"])
    }
}
