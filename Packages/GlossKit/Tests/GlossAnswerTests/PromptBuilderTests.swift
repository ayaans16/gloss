import GlossCore
import Testing

@testable import GlossAnswer

@Suite struct PromptBuilderTests {
    let passages = [
        passage("Coupling is dependence.", file: "Lecture 7.pdf", page: 14),
        passage("Cohesion is focus.", file: "Notes.md", page: 2),
        passage("Testing finds bugs.", file: "Lecture 9.pdf", page: 3),
    ]

    func prompt(budget: Int) async throws -> AnswerPrompt {
        try await PromptBuilder().prompt(question: "What is coupling?", passages: passages, budget: budget) { _, prompt in
            prompt.count
        }
    }

    @Test func labelsEachSourceWithItsFileAndPage() async throws {
        let prompt = try await prompt(budget: 10_000)
        #expect(prompt.text == """
            Read these passages from the user's documents. The question after them may or may not be answered there. \
            If no passage states the answer, set notFound to true.

            Sources:

            [S1] Lecture 7.pdf, p. 14
            Coupling is dependence.

            [S2] Notes.md, p. 2
            Cohesion is focus.

            [S3] Lecture 9.pdf, p. 3
            Testing finds bugs.

            Question: What is coupling?
            """)
        #expect(prompt.sources.map(\.label) == ["S1", "S2", "S3"])
    }

    @Test func dropsTheLowestRankedSourceUntilItFits() async throws {
        let full = try await prompt(budget: 10_000).text.count
        #expect(try await prompt(budget: full).sources.count == 3)

        let trimmed = try await prompt(budget: full - 1)
        #expect(trimmed.sources.map(\.passage) == Array(passages.prefix(2)))
        #expect(!trimmed.text.contains("Testing"))
    }

    @Test func throwsWhenNothingFits() async {
        await #expect(throws: GeneratorError.tooLong) { try await prompt(budget: 20) }
    }
}
