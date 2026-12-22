/// What retrieval returned for one question.
struct QuestionOutcome: Codable, Hashable {
    let id: String
    let question: String
    let answerable: Bool
    let expected: [EvalQuestion.Source]
    /// Best first, one entry per chunk, so a page can appear more than once.
    let retrieved: [EvalQuestion.Source]
    let bestSimilarity: Float?
    let keywordMatchCount: Int
    let isRelevant: Bool
    let milliseconds: Double

    /// Position of the first expected page in `retrieved`, counting from 1.
    var firstExpectedRank: Int? {
        retrieved.firstIndex(where: expected.contains).map { $0 + 1 }
    }

    /// Whether the relevance gate would let this question through at `threshold`.
    func passesGate(at threshold: Float, countingKeywords: Bool) -> Bool {
        (bestSimilarity.map { $0 >= threshold } ?? false) || (countingKeywords && keywordMatchCount > 0)
    }
}

struct RetrievalMetrics: Codable, Hashable {
    let answerableCount: Int
    let unanswerableCount: Int
    /// Share of answerable questions with an expected page in the top k.
    let recallAtK: Double
    /// Mean of 1 / rank of the first expected page, over answerable questions.
    /// Counts 0 when no expected page was retrieved.
    let meanReciprocalRank: Double
    /// Unanswerable questions the gate refused, plus answerable ones it let
    /// through, out of all questions.
    let notFoundAccuracy: Double
    let unanswerableWithKeywordMatch: Int
    let latencyP50: Double
    let latencyP95: Double

    init(outcomes: [QuestionOutcome], topK: Int) {
        let answerable = outcomes.filter(\.answerable)
        let unanswerable = outcomes.filter { !$0.answerable }
        answerableCount = answerable.count
        unanswerableCount = unanswerable.count

        let ranks = answerable.map(\.firstExpectedRank)
        recallAtK = Self.share(ranks.filter { ($0 ?? .max) <= topK }.count, of: answerable.count)
        meanReciprocalRank = answerable.isEmpty
            ? 0
            : ranks.reduce(0) { $0 + ($1.map { 1 / Double($0) } ?? 0) } / Double(answerable.count)

        let correct = answerable.filter(\.isRelevant).count + unanswerable.filter { !$0.isRelevant }.count
        notFoundAccuracy = Self.share(correct, of: outcomes.count)
        unanswerableWithKeywordMatch = unanswerable.filter { $0.keywordMatchCount > 0 }.count

        let latencies = outcomes.map(\.milliseconds).sorted()
        latencyP50 = Self.percentile(0.5, of: latencies)
        latencyP95 = Self.percentile(0.95, of: latencies)
    }

    private static func share(_ count: Int, of total: Int) -> Double {
        total == 0 ? 0 : Double(count) / Double(total)
    }

    /// Nearest-rank percentile of sorted values.
    static func percentile(_ fraction: Double, of sorted: [Double]) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let rank = Int((fraction * Double(sorted.count)).rounded(.up))
        return sorted[min(max(rank, 1), sorted.count) - 1]
    }
}

/// How well the relevance gate separates answerable from unanswerable
/// questions at one similarity threshold.
struct ThresholdResult: Codable, Hashable {
    let threshold: Float
    let notFoundAccuracy: Double
    let answerablePassed: Int
    let unanswerableRefused: Int

    /// Thresholds from 0.70 to 0.95 in steps of 0.01.
    static func sweep(_ outcomes: [QuestionOutcome], countingKeywords: Bool) -> [ThresholdResult] {
        (70...95).map { hundredths in
            let threshold = Float(hundredths) / 100
            let passed = outcomes.filter(\.answerable).filter {
                $0.passesGate(at: threshold, countingKeywords: countingKeywords)
            }.count
            let refused = outcomes.filter { !$0.answerable }.filter {
                !$0.passesGate(at: threshold, countingKeywords: countingKeywords)
            }.count
            return ThresholdResult(
                threshold: threshold,
                notFoundAccuracy: outcomes.isEmpty ? 0 : Double(passed + refused) / Double(outcomes.count),
                answerablePassed: passed,
                unanswerableRefused: refused
            )
        }
    }

    /// The most accurate result. Ties go to the lowest threshold.
    static func best(of results: [ThresholdResult]) -> ThresholdResult? {
        results.max { lhs, rhs in
            lhs.notFoundAccuracy != rhs.notFoundAccuracy
                ? lhs.notFoundAccuracy < rhs.notFoundAccuracy
                : lhs.threshold > rhs.threshold
        }
    }
}
