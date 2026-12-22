import Foundation
import GlossAnswer
import GlossCore
import Testing

@testable import GlossRetrieve
@testable import gloss_eval

@Suite struct AnswerRunTests {
    let first = EvalQuestion(
        id: "a", collection: nil, question: "What is coupling?", answerable: true,
        expected: [.init(file: "Design.pdf", page: 4)], notes: nil
    )
    let followUp = EvalQuestion(
        id: "b", collection: nil, question: "Why?", answerable: false, expected: [], notes: nil, follows: "a"
    )

    @Test func recordsWhatWasSearchedForAndCited() async {
        let engine = AnswerEngine(
            retriever: OnePageRetriever(),
            generator: ScriptedGenerator(answer: GlossAnswer(answer: "Dependence [S1][S7].", citations: [], notFound: false))
        )
        let records = await AnswerRun(engine: engine).run([first, followUp]) { _ in .allDocuments }

        #expect(records.map(\.searchedQuestion) == ["What is coupling?", "Rewritten: What is coupling?"])
        #expect(records.map(\.verdict) == [.answered, .answered])
        #expect(records[0].cited == [.init(file: "Design.pdf", page: 4)])
        #expect(records[0].validCitationCount == 1)
        #expect(records.map(\.isCorrect) == [true, false])
    }

    @Test func aFailureIsRecordedAndNotFollowedUpOn() async {
        let engine = AnswerEngine(retriever: OnePageRetriever(), generator: ScriptedGenerator(answer: nil))
        let records = await AnswerRun(engine: engine).run([first, followUp]) { _ in .allDocuments }

        #expect(records.map(\.verdict) == [.failed, .failed])
        #expect(records[0].error == "refused")
        #expect(records[1].searchedQuestion == "Why?")
    }
}

private struct OnePageRetriever: Retriever {
    func retrieve(_ question: String, in scope: SearchScope) async throws -> RetrievalResult {
        let text = "Coupling is how much modules depend on each other."
        let document = Document(
            id: DocumentID(), title: "Design", fileName: "Design.pdf", kind: .pdf, sha256: "", pageCount: 9,
            status: .ready, importedAt: .now
        )
        let chunk = Chunk(
            id: ChunkID(), documentID: document.id, pageID: PageID(), pageNumber: 4, ordinal: 0, text: text,
            characterRange: 0..<text.count, tokenEstimate: 12
        )
        let passage = Passage(chunk: chunk, document: document)
        return RetrievalResult(
            passages: [RetrievedPassage(passage: passage, score: 1, similarity: 0.9, vectorRank: 1, keywordRank: 1)],
            isRelevant: true,
            bestSimilarity: 0.9,
            keywordMatchCount: 1,
            usedVectorSearch: true
        )
    }
}

/// Refuses if it has no answer. Rewrites a follow-up as the question before it.
private struct ScriptedGenerator: Generator {
    let answer: GlossAnswer?
    let availability = GeneratorAvailability.available
    let contextSize = 4096
    let responseTokenLimit = 600

    func tokenCount(instructions: String, prompt: String) async -> Int { 0 }
    func prewarm(instructions: String) {}

    func answer(instructions: String, prompt: String) -> AsyncThrowingStream<GlossAnswer, any Error> {
        AsyncThrowingStream { continuation in
            if let answer { continuation.yield(answer) }
            continuation.finish(throwing: answer == nil ? GeneratorError.refused : nil)
        }
    }

    func text(instructions: String, prompt: String) async throws -> String {
        let previous = String(prompt.split(whereSeparator: \.isNewline).first ?? "")
        return previous.replacing("Previous question:", with: "Rewritten:")
    }
}
