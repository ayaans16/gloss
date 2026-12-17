/// An answer as the model returned it, before its citations are validated.
public struct GlossAnswer: Hashable, Codable, Sendable {
    public var answer: String
    /// Labels of the supporting sources, such as "S1".
    public var citations: [String]
    /// True if the sources don't contain the answer.
    public var notFound: Bool

    public init(answer: String, citations: [String], notFound: Bool) {
        self.answer = answer
        self.citations = citations
        self.notFound = notFound
    }
}
