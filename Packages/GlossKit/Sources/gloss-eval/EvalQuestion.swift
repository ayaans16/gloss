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
    /// ID of the question this one follows up on. It has to come earlier in the
    /// file. Follow-ups only make sense with `--answers`.
    let follows: String?

    init(
        id: String,
        collection: String?,
        question: String,
        answerable: Bool,
        expected: [Source],
        notes: String?,
        follows: String? = nil
    ) {
        self.id = id
        self.collection = collection
        self.question = question
        self.answerable = answerable
        self.expected = expected
        self.notes = notes
        self.follows = follows
    }
}
