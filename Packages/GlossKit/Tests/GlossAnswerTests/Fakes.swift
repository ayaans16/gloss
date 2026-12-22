import Foundation
import GlossCore
import Synchronization

@testable import GlossRetrieve

func passage(_ text: String, file: String = "Design.pdf", page: Int = 1) -> Passage {
    let documentID = DocumentID()
    let chunk = Chunk(
        id: ChunkID(),
        documentID: documentID,
        pageID: PageID(),
        pageNumber: page,
        ordinal: 0,
        text: text,
        characterRange: 0..<text.count,
        tokenEstimate: text.count / 4
    )
    let document = Document(
        id: documentID,
        title: file,
        fileName: file,
        kind: .pdf,
        sha256: "",
        pageCount: page,
        status: .ready,
        importedAt: .now
    )
    return Passage(chunk: chunk, document: document)
}

/// Returns the same passages for every question and records what was asked.
final class FakeRetriever: Retriever {
    let result: RetrievalResult
    private let log = Mutex<[String]>([])

    var questions: [String] { log.withLock { $0 } }

    init(_ passages: [Passage], isRelevant: Bool = true) {
        result = RetrievalResult(
            passages: passages.map {
                RetrievedPassage(passage: $0, score: 1, similarity: 0.9, vectorRank: 1, keywordRank: 1)
            },
            isRelevant: isRelevant,
            bestSimilarity: 0.9,
            keywordMatchCount: 1,
            usedVectorSearch: true
        )
    }

    func retrieve(_ question: String, in scope: SearchScope) async throws -> RetrievalResult {
        log.withLock { $0.append(question) }
        return result
    }
}

/// Streams scripted answers. A token is one character, to keep budgets easy to
/// work out.
final class FakeGenerator: Generator {
    let availability = GeneratorAvailability.available
    let contextSize: Int
    let responseTokenLimit = 0
    private let answers: [GlossAnswer]
    private let error: GeneratorError?
    private let rewrite: Result<String, GeneratorError>
    private let log = Mutex<[String]>([])

    var prompts: [String] { log.withLock { $0 } }

    init(
        _ answers: [GlossAnswer] = [],
        error: GeneratorError? = nil,
        rewrite: Result<String, GeneratorError> = .failure(.failed),
        contextSize: Int = 100_000
    ) {
        self.answers = answers
        self.error = error
        self.rewrite = rewrite
        self.contextSize = contextSize
    }

    func tokenCount(instructions: String, prompt: String) async -> Int {
        instructions.count + prompt.count
    }

    func prewarm(instructions: String) {}

    func answer(instructions: String, prompt: String) -> AsyncThrowingStream<GlossAnswer, any Error> {
        log.withLock { $0.append(prompt) }
        return AsyncThrowingStream { continuation in
            for answer in answers { continuation.yield(answer) }
            continuation.finish(throwing: error)
        }
    }

    func text(instructions: String, prompt: String) async throws -> String {
        log.withLock { $0.append(prompt) }
        return try rewrite.get()
    }
}
