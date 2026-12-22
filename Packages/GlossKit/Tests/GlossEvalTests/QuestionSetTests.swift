import Foundation
import Testing

@testable import gloss_eval

@Suite struct QuestionSetTests {
    static let repoRoot = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../../..")
        .standardized

    let questions: [EvalQuestion]

    init() throws {
        let data = try Data(contentsOf: Self.repoRoot.appending(path: "Evals/questions.json"))
        questions = try JSONDecoder().decode([EvalQuestion].self, from: data)
    }

    @Test func passesItsOwnChecks() throws {
        try GlossEval.check(questions, corpus: nil)
    }

    @Test func pointsOnlyAtTheOpenCorpus() throws {
        let corpus = Self.repoRoot.appending(path: "Evals/open-corpus")
        let collections = try FileManager.default.contentsOfDirectory(atPath: corpus.path(percentEncoded: false))
            .filter { !$0.contains(".") }
        let fileNames = try collections.flatMap {
            try FileManager.default.contentsOfDirectory(atPath: corpus.appending(path: $0).path(percentEncoded: false))
        }
        try GlossEval.check(questions, corpus: (Set(fileNames), Set(collections)))
    }

    @Test func aboutAFifthAreUnanswerable() {
        let share = Double(questions.filter { !$0.answerable }.count) / Double(questions.count)
        #expect(questions.count >= 100)
        #expect((0.15...0.25).contains(share))
    }

    @Test func followUpsCoverAnswerableAndUnanswerableQuestions() {
        let followUps = questions.filter { $0.follows != nil }
        #expect(followUps.contains { $0.answerable })
        #expect(followUps.contains { !$0.answerable })
    }

    @Test func followUpsHaveToComeAfterTheirQuestion() throws {
        let first = EvalQuestion(id: "a", collection: nil, question: "?", answerable: false, expected: [], notes: nil)
        let second = EvalQuestion(
            id: "b", collection: nil, question: "Why?", answerable: false, expected: [], notes: nil, follows: "a"
        )
        try GlossEval.check([first, second], corpus: nil)
        #expect(throws: GlossEval.EvalError.self) { try GlossEval.check([second, first], corpus: nil) }
    }

    @Test func checkFindsProblems() {
        let source = EvalQuestion.Source(file: "Missing.pdf", page: 0)
        let questions = [
            EvalQuestion(id: "a", collection: "Nowhere", question: "?", answerable: true, expected: [source], notes: nil),
            EvalQuestion(id: "a", collection: nil, question: "?", answerable: true, expected: [], notes: nil),
        ]
        #expect(throws: GlossEval.EvalError.self) {
            try GlossEval.check(questions, corpus: nil)
        }
        do {
            try GlossEval.check(questions, corpus: ([], []))
        } catch let GlossEval.EvalError.invalidQuestions(problems) {
            #expect(problems.count == 5)
        } catch {
            Issue.record(error)
        }
    }
}
