import Foundation
import GlossCore
import GlossIngest

public struct IndexingProgress: Hashable, Sendable {
    public enum Stage: Sendable {
        case reading
        case embedding
    }

    public let documentID: DocumentID
    public let stage: Stage
    /// Pages while reading, chunks while embedding.
    public let completed: Int
    public let total: Int
}

/// Takes imported documents through reading, chunking and embedding, one at a
/// time. Everything is saved along the way, so after an interruption the next
/// run carries on from the last saved page or chunk.
public actor DocumentIndexer {
    private static let embeddingBatchSize = 16

    /// Meant for a single consumer. Older values are dropped if it falls behind.
    public nonisolated let progress: AsyncStream<IndexingProgress>

    private let progressContinuation: AsyncStream<IndexingProgress>.Continuation
    private let store: GlossStore
    private let embedder: any Embedder
    private let extractor: TextExtractor
    private let cleaner = PageCleaner()
    private let chunker: Chunker

    private var isRunning = false
    private var needsAnotherPass = false

    public init(
        store: GlossStore,
        embedder: any Embedder,
        extractor: TextExtractor = TextExtractor(),
        chunker: Chunker = Chunker()
    ) {
        self.store = store
        self.embedder = embedder
        self.extractor = extractor
        self.chunker = chunker
        (progress, progressContinuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
    }

    /// Indexes every unfinished document, including ones left over from an
    /// earlier launch. If a run is already going, it picks up the new documents
    /// and this returns right away.
    public func indexPendingDocuments() async {
        needsAnotherPass = true
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }

        while needsAnotherPass, !Task.isCancelled {
            needsAnotherPass = false
            var attempted: Set<DocumentID> = []
            while !Task.isCancelled,
                  let document = try? await store.nextDocumentToIndex(
                      with: embedder.models,
                      excluding: attempted
                  ) {
                attempted.insert(document.id)
                await index(document)
            }
        }
    }

    private func index(_ document: Document) async {
        do {
            if document.status == .queued || document.status == .extracting {
                try await read(document)
            }
            try await embedChunks(of: document.id)
            try await store.setStatus(.ready, for: document.id)
        } catch is CancellationError {
            // Stays unfinished, so the next run continues it.
        } catch EmbedderError.modelUnavailable {
            // Also stays unfinished. A document that was searchable before
            // keeps its old vectors until the new model arrives.
            guard document.status != .ready else { return }
            try? await store.setStatus(
                .embedding,
                for: document.id,
                errorMessage: "Waiting for the language model."
            )
        } catch {
            // This does nothing if the document was deleted in the meantime.
            let message = (error as? LocalizedError)?.errorDescription
            try? await store.setStatus(
                .failed,
                for: document.id,
                errorMessage: message ?? "Something went wrong while indexing this file."
            )
        }
    }

    private func read(_ document: Document) async throws {
        try await store.setStatus(.extracting, for: document.id)
        let finishedPages = try await store.pages(of: document.id).map {
            ExtractedPage(number: $0.number, text: $0.text, isOCR: $0.isOCR)
        }

        let extractedPages = try await extractor.extractPages(
            from: store.fileURL(for: document),
            kind: document.kind,
            finishedPages: finishedPages
        ) { [store, progressContinuation] page, total in
            try await store.saveExtractedPage(Page(page, documentID: document.id))
            progressContinuation.yield(IndexingProgress(
                documentID: document.id,
                stage: .reading,
                completed: page.number,
                total: total
            ))
        }

        let pages = cleaner
            .clean(extractedPages, removingHeadersAndFooters: document.kind == .pdf)
            .map { Page($0, documentID: document.id) }
        let chunks = chunker.chunks(for: pages)
        guard !chunks.isEmpty else { throw ExtractionError.noText }
        try await store.saveContent(pages: pages, chunks: chunks, for: document.id)
    }

    private func embedChunks(of id: DocumentID) async throws {
        let total = try await store.chunks(of: id).count
        let remaining = try await store.chunksNeedingEmbedding(with: embedder.models, in: id)
        var completed = total - remaining.count

        for start in stride(from: 0, to: remaining.count, by: Self.embeddingBatchSize) {
            let batch = remaining[start..<min(start + Self.embeddingBatchSize, remaining.count)]
            var embeddings: [ChunkID: Embedding] = [:]
            for chunk in batch {
                try Task.checkCancellation()
                do {
                    embeddings[chunk.id] = try await embedder.embed(chunk.text)
                } catch EmbedderError.emptyText {
                    // Keyword search can still find it.
                }
            }
            try await store.saveEmbeddings(embeddings)
            completed += batch.count
            progressContinuation.yield(IndexingProgress(
                documentID: id,
                stage: .embedding,
                completed: completed,
                total: total
            ))
        }
    }
}

private extension Page {
    init(_ page: ExtractedPage, documentID: DocumentID) {
        self.init(
            id: PageID(),
            documentID: documentID,
            number: page.number,
            text: page.text,
            isOCR: page.isOCR
        )
    }
}
