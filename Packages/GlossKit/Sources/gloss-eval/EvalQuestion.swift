/// One entry in `Evals/questions.json`.
struct EvalQuestion: Codable, Identifiable, Sendable {
    struct Source: Codable, Hashable, Sendable {
        let file: String
        let page: Int
    }

    let id: String
    let collection: String
    let question: String
    let answerable: Bool
    let expected: [Source]
    let notes: String
}
