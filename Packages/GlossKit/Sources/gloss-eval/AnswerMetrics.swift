/// What the answer engine did with one question.
struct AnswerRecord: Codable, Hashable {
    enum Verdict: String, Codable {
        case answered
        case unsupported
        case notFound
        case failed
    }

    let id: String
    let follows: String?
    /// The question as rewritten, for a follow-up.
    let searchedQuestion: String
    let answerable: Bool
    let expected: [EvalQuestion.Source]
    let verdict: Verdict
    let answer: String
    let cited: [EvalQuestion.Source]
    /// Citations that point to a chunk retrieval returned for this question.
    let validCitationCount: Int
    let error: String?
    let milliseconds: Double

    var wasAnswered: Bool { verdict == .answered || verdict == .unsupported }
    var citesExpectedPage: Bool { cited.contains(where: expected.contains) }

    /// An answer citing an expected page, or a refusal of a question the
    /// corpus doesn't cover.
    var isCorrect: Bool { answerable ? citesExpectedPage : verdict == .notFound }
}

struct AnswerMetrics: Codable, Hashable {
    let count: Int
    let citationCount: Int
    /// Share of shown citations that point to a retrieved chunk. 1 if none
    /// were shown.
    let citationValidity: Double
    /// Share of answers to answerable questions that cite an expected page.
    let citationCorrectness: Double
    /// Unanswerable questions refused, plus answerable ones answered, out of
    /// all questions.
    let notFoundAccuracy: Double
    /// Share of unanswerable questions refused. Not-found accuracy hides this:
    /// with one unanswerable question in five, never refusing scores 0.8.
    let refusalRate: Double
    let wronglyRefused: Int
    let wronglyAnswered: Int
    let unsupportedCount: Int
    let failedCount: Int
    let latencyP50: Double
    let latencyP95: Double

    init(_ outcomes: [AnswerRecord]) {
        count = outcomes.count
        citationCount = outcomes.reduce(0) { $0 + $1.cited.count }
        let valid = outcomes.reduce(0) { $0 + $1.validCitationCount }
        citationValidity = citationCount == 0 ? 1 : Double(valid) / Double(citationCount)

        let answers = outcomes.filter { $0.answerable && $0.wasAnswered }
        citationCorrectness = RetrievalMetrics.share(answers.filter(\.citesExpectedPage).count, of: answers.count)

        wronglyRefused = outcomes.filter { $0.answerable && $0.verdict == .notFound }.count
        wronglyAnswered = outcomes.filter { !$0.answerable && $0.wasAnswered }.count
        let refused = outcomes.filter { !$0.answerable && $0.verdict == .notFound }.count
        notFoundAccuracy = RetrievalMetrics.share(answers.count + refused, of: outcomes.count)

        refusalRate = RetrievalMetrics.share(refused, of: outcomes.filter { !$0.answerable }.count)

        unsupportedCount = outcomes.filter { $0.verdict == .unsupported }.count
        failedCount = outcomes.filter { $0.verdict == .failed }.count
        let latencies = outcomes.map(\.milliseconds).sorted()
        latencyP50 = RetrievalMetrics.percentile(0.5, of: latencies)
        latencyP95 = RetrievalMetrics.percentile(0.95, of: latencies)
    }
}
