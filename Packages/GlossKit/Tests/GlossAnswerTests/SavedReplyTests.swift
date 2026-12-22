import Foundation
import GlossCore
import Testing

@testable import GlossAnswer

struct SavedReplyTests {
    private let sources = (1...3).map { passage("Passage \($0)", page: $0) }

    private var answer: CitedAnswer {
        CitedAnswer(
            segments: [
                .text("Coupling is bad "), .citation(number: 1),
                .text(". Cohesion is good "), .citation(number: 2), .citation(number: 3),
                .text("."),
            ],
            sources: sources
        )
    }

    private func saved(_ answer: CitedAnswer?) throws -> SavedReply {
        let reply = SavedReply(
            outcome: .answered,
            searchedQuestion: nil,
            answer: answer,
            passages: sources,
            usedVectorSearch: true
        )
        return try JSONDecoder().decode(SavedReply.self, from: JSONEncoder().encode(reply))
    }

    private func byID(_ passages: [Passage]) -> [ChunkID: Passage] {
        Dictionary(uniqueKeysWithValues: passages.map { ($0.id, $0) })
    }

    @Test func answerComesBackUnchanged() throws {
        #expect(try saved(answer).answer(from: byID(sources)) == answer)
    }

    @Test func keepsNoPassageText() throws {
        let json = String(decoding: try JSONEncoder().encode(saved(answer)), as: UTF8.self)
        #expect(!json.contains("Passage 1"))
    }

    @Test func citationsOfMissingPassagesAreDropped() throws {
        let restored = try saved(answer).answer(from: byID([sources[1]]))

        #expect(restored.segments == [
            .text("Coupling is bad. Cohesion is good "), .citation(number: 1), .text("."),
        ])
        #expect(restored.sources == [sources[1]])
    }

    @Test func replyWithoutAnAnswerIsEmpty() throws {
        let reply = try saved(nil)
        #expect(reply.answer(from: byID(sources)).plainText.isEmpty)
        #expect(reply.passages == sources.map(\.id))
    }
}
