import Foundation
import GlossCore

/// Rewrites a follow-up such as "why?" as a question that makes sense by
/// itself, because retrieval only sees the question.
struct FollowUpRewriter: Sendable {
    static let instructions = """
        You rewrite the latest question in a conversation as a full question that makes sense without the conversation.
        - Fill in what the latest question leaves out or refers to, using the previous question and answer.
        - Keep names, numbers and technical terms exactly as written.
        - If the latest question already makes sense by itself, or changes the subject, return it unchanged.
        - Never answer the question. Reply with one question and nothing else.

        Previous question: How long can I borrow a book?
        Latest question: What about DVDs?
        Rewritten question: How long can I borrow a DVD?

        Previous question: What is photosynthesis?
        Latest question: Why is it important?
        Rewritten question: Why is photosynthesis important?

        Previous question: How many players are on a volleyball team?
        Latest question: And basketball?
        Rewritten question: How many players are on a basketball team?

        Previous question: When is the essay due?
        Latest question: Who painted the ceiling of the Sistine Chapel?
        Rewritten question: Who painted the ceiling of the Sistine Chapel?
        """

    /// Enough of the previous answer to know what a follow-up refers to.
    static let answerLimit = 800
    static let questionLimit = 400

    let generator: any Generator

    /// Falls back to `question` as asked if the model can't rewrite it.
    func standaloneQuestion(for question: String, after previous: Exchange) async throws -> String {
        let prompt = """
            Previous question: \(previous.question)
            Previous answer: \(previous.answer.prefix(Self.answerLimit))
            Latest question: \(question)
            Rewritten question:
            """
        do {
            let text = try await generator.text(instructions: Self.instructions, prompt: prompt)
            let rewritten = text
                .split(whereSeparator: \.isNewline)
                .first?
                .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: "\"“”"))) ?? ""
            // A statement means the model answered the question instead.
            guard rewritten.hasSuffix("?") || !question.hasSuffix("?") else { return question }
            return rewritten.isEmpty || rewritten.count > Self.questionLimit ? question : rewritten
        } catch is GeneratorError {
            return question
        }
    }
}
