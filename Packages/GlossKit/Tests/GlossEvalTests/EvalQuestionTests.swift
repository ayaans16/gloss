import Foundation
import Testing

@testable import gloss_eval

@Test func questionSetDecodes() throws {
    let repoRoot = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "../../../..")
    let data = try Data(contentsOf: repoRoot.appending(path: "Evals/questions.json"))

    let questions = try JSONDecoder().decode([EvalQuestion].self, from: data)

    #expect(!questions.isEmpty)
    #expect(Set(questions.map(\.id)).count == questions.count)
    for question in questions {
        #expect(question.answerable != question.expected.isEmpty, "\(question.id)")
    }
}
