import CoreGraphics
import CoreText
import Foundation
import GlossCore
import GlossIngest
import Testing

@testable import GlossIndex

struct DocumentIndexerTests {
    private let temporary: TemporaryStore
    private var store: GlossStore { temporary.store }

    init() throws {
        temporary = try TemporaryStore()
    }

    /// Imports a Markdown file with one section, and so one chunk, per text.
    private func importSections(_ texts: [String], named name: String = "notes.md") async throws -> Document {
        let contents = texts.map { "# \($0)" }.joined(separator: "\n")
        return try await importFile(at: temporary.sourceFile(named: name, contents: contents))
    }

    private func importFile(at url: URL) async throws -> Document {
        switch try await store.importFile(at: url) {
        case .added(let document), .duplicate(let document): document
        }
    }

    private func sections(_ count: Int) -> [String] {
        (1...count).map { "Section \($0)" }
    }

    @Test func indexesAnImportedDocument() async throws {
        let document = try await importSections(["Coupling", "Cohesion"])
        let indexer = DocumentIndexer(store: store, embedder: FakeEmbedder())

        await indexer.indexPendingDocuments()

        let indexed = try #require(try await store.document(document.id))
        #expect(indexed.status == .ready)
        #expect(indexed.pageCount == 2)
        #expect(indexed.indexedAt != nil)
        #expect(try await store.chunks(of: document.id).map(\.text) == ["# Coupling", "# Cohesion"])
        #expect(try await store.chunksNeedingEmbedding(with: [FakeEmbedder.model]).isEmpty)
    }

    @Test func continuesEmbeddingFromTheLastSavedBatch() async throws {
        let document = try await importSections(sections(40))
        let interrupted = FakeEmbedder { callCount in
            if callCount == 20 { throw CancellationError() }
        }
        await DocumentIndexer(store: store, embedder: interrupted).indexPendingDocuments()
        #expect(try await store.document(document.id)?.status == .embedding)
        #expect(try await temporary.rowCounts()["embedding"] == 16)

        let resumed = FakeEmbedder()
        let reopened = try GlossStore(directory: temporary.directory.appending(path: "store"))
        await DocumentIndexer(store: reopened, embedder: resumed).indexPendingDocuments()

        #expect(resumed.embeddedTexts.count == 24)
        #expect(try await store.document(document.id)?.status == .ready)
        #expect(try await temporary.rowCounts()["embedding"] == 40)
    }

    @Test func continuesReadingFromTheLastSavedPage() async throws {
        let url = temporary.directory.appending(path: "source/slides.pdf")
        try writePDF(pages: ["The first page has plenty of text.", "The second page has plenty of text."], to: url)
        let document = try await importFile(at: url)
        try await store.setStatus(.extracting, for: document.id)
        try await store.saveExtractedPage(
            Page(id: PageID(), documentID: document.id, number: 1, text: "Read before the app quit.", isOCR: true)
        )

        await DocumentIndexer(store: store, embedder: FakeEmbedder()).indexPendingDocuments()

        let pages = try await store.pages(of: document.id)
        #expect(pages.map(\.number) == [1, 2])
        #expect(pages.first?.text == "Read before the app quit.")
        #expect(pages.last?.text.contains("second page") == true)
        #expect(try await store.document(document.id)?.status == .ready)
    }

    @Test func requeuedDocumentIsReadFromScratch() async throws {
        let document = try await importSections(["Coupling"])
        let indexer = DocumentIndexer(store: store, embedder: FakeEmbedder())
        await indexer.indexPendingDocuments()

        try await store.requeueDocument(document.id)

        #expect(try await temporary.rowCounts() == ["document": 1, "page": 0, "chunk": 0, "embedding": 0])
        await indexer.indexPendingDocuments()
        #expect(try await store.document(document.id)?.status == .ready)
        #expect(try await temporary.rowCounts() == ["document": 1, "page": 1, "chunk": 1, "embedding": 1])
    }

    @Test func oneBadFileDoesNotStopTheOthers() async throws {
        let bad = try await importFile(at: temporary.sourceFile(named: "bad.pdf", contents: "not a PDF"))
        let blank = try await importFile(at: temporary.sourceFile(named: "blank.txt", contents: " \n "))
        let good = try await importSections(["Coupling"])

        await DocumentIndexer(store: store, embedder: FakeEmbedder()).indexPendingDocuments()

        #expect(try await store.document(bad.id)?.status == .failed)
        #expect(try await store.document(bad.id)?.errorMessage == "This file couldn’t be read.")
        #expect(try await store.document(blank.id)?.errorMessage == "No text was found in this file.")
        #expect(try await store.document(good.id)?.status == .ready)
    }

    @Test func waitsForAModelThatIsNotAvailableYet() async throws {
        let document = try await importSections(["Coupling"])
        let offline = FakeEmbedder { _ in throw EmbedderError.modelUnavailable }
        await DocumentIndexer(store: store, embedder: offline).indexPendingDocuments()
        let waiting = try #require(try await store.document(document.id))
        #expect(waiting.status == .embedding)
        #expect(waiting.errorMessage != nil)

        await DocumentIndexer(store: store, embedder: FakeEmbedder()).indexPendingDocuments()

        let indexed = try #require(try await store.document(document.id))
        #expect(indexed.status == .ready)
        #expect(indexed.errorMessage == nil)
    }

    @Test func redoesVectorsWhenTheModelChanges() async throws {
        let document = try await importSections(["Coupling", "Cohesion"])
        await DocumentIndexer(store: store, embedder: FakeEmbedder()).indexPendingDocuments()
        let pages = try await store.pages(of: document.id)
        let newModel = EmbeddingModel(id: "fake", revision: 2)

        await DocumentIndexer(store: store, embedder: FakeEmbedder(model: newModel)).indexPendingDocuments()

        #expect(try await store.chunksNeedingEmbedding(with: [newModel]).isEmpty)
        #expect(try await store.pages(of: document.id) == pages)
    }

    @Test func documentDeletedWhileIndexingStaysDeleted() async throws {
        let deleted = try await importSections(sections(40), named: "a.md")
        let other = try await importSections(["Coupling"], named: "b.md")
        let embedder = FakeEmbedder { [store] callCount in
            if callCount == 20 { try await store.deleteDocument(deleted.id) }
        }

        await DocumentIndexer(store: store, embedder: embedder).indexPendingDocuments()

        #expect(try await store.documents().map(\.id) == [other.id])
        #expect(try await store.document(other.id)?.status == .ready)
        #expect(try await temporary.rowCounts() == ["document": 1, "page": 1, "chunk": 1, "embedding": 1])
    }

    @Test func documentsAddedDuringARunAreIndexedOnce() async throws {
        _ = try await importSections(["First"], named: "a.md")
        let second = try temporary.sourceFile(named: "b.md", contents: "# Second")
        let embedder = FakeEmbedder { [store] callCount in
            if callCount == 1 { _ = try await store.importFile(at: second) }
        }
        let indexer = DocumentIndexer(store: store, embedder: embedder)

        await withTaskGroup { group in
            for _ in 0..<5 {
                group.addTask { await indexer.indexPendingDocuments() }
            }
        }

        #expect(try await store.documents().map(\.status) == [.ready, .ready])
        #expect(embedder.embeddedTexts == ["# First", "# Second"])
    }

    @Test func reportsProgress() async throws {
        let document = try await importSections(sections(20))
        let indexer = DocumentIndexer(store: store, embedder: FakeEmbedder())

        await indexer.indexPendingDocuments()

        var updates = indexer.progress.makeAsyncIterator()
        #expect(await updates.next() == IndexingProgress(
            documentID: document.id,
            stage: .embedding,
            completed: 20,
            total: 20
        ))
    }

    private func writePDF(pages: [String], to url: URL) throws {
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, nil))
        let font = CTFontCreateWithName("Helvetica" as CFString, 14, nil)
        for text in pages {
            context.beginPDFPage(nil)
            let string = NSAttributedString(
                string: text,
                attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
            )
            context.textPosition = CGPoint(x: 72, y: 700)
            CTLineDraw(CTLineCreateWithAttributedString(string), context)
            context.endPDFPage()
        }
        context.closePDF()
    }
}
