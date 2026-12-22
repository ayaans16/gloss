/// One entry in `Evals/questions.json`.
struct EvalQuestion: Codable, Identifiable, Hashable, Sendable {
    struct Source: Codable, Hashable, Sendable, CustomStringConvertible {
        let file: String
        let page: Int

        var description: String { "\(file) p\(page)" }
    }

    let id: String
    /// The collection the question is asked about. Nil asks about every document.
    let collection: String?
    let question: String
    let answerable: Bool
    /// Pages that answer the question. Any one of them counts.
    let expected: [Source]
    let notes: String?
}
