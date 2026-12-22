import Testing

@testable import gloss_eval

func outcome(
    _ id: String,
    answerable: Bool = true,
    expected: [Int] = [1],
    retrieved: [Int] = [],
    similarity: Float? = 0.9,
    keywordMatches: Int = 0,
    isRelevant: Bool = true,
    milliseconds: Double = 10
) -> QuestionOutcome {
    QuestionOutcome(
        id: id,
        question: id,
        answerable: answerable,
        expected: answerable ? expected.map { .init(file: "A.pdf", page: $0) } : [],
        retrieved: retrieved.map { .init(file: "A.pdf", page: $0) },
        bestSimilarity: similarity,
        keywordMatchCount: keywordMatches,
        isRelevant: isRelevant,
        milliseconds: milliseconds
    )
}

@Suite struct MetricsTests {
    @Test func firstExpectedRankCountsFromOne() {
        #expect(outcome("a", expected: [3, 4], retrieved: [1, 4, 3]).firstExpectedRank == 2)
        #expect(outcome("b", expected: [9], retrieved: [1, 2]).firstExpectedRank == nil)
    }

    @Test func recallAndMRRUseOnlyAnswerableQuestions() {
        let metrics = RetrievalMetrics(outcomes: [
            outcome("first", retrieved: [1, 2]),
            outcome("third", retrieved: [5, 6, 1]),
            outcome("sixth", retrieved: [2, 3, 4, 5, 6, 1]),
            outcome("missing", retrieved: [2]),
            outcome("unanswerable", answerable: false, retrieved: [1], isRelevant: false),
        ], topK: 5)

        #expect(metrics.answerableCount == 4)
        #expect(metrics.unanswerableCount == 1)
        #expect(metrics.recallAtK == 0.5)
        #expect(abs(metrics.meanReciprocalRank - (1 + 1.0 / 3 + 1.0 / 6) / 4) < 1e-12)
    }

    @Test func notFoundAccuracyRewardsBothKindsOfCorrectDecision() {
        let metrics = RetrievalMetrics(outcomes: [
            outcome("passed", isRelevant: true),
            outcome("wronglyRefused", isRelevant: false),
            outcome("refused", answerable: false, isRelevant: false),
            outcome("wronglyPassed", answerable: false, keywordMatches: 2, isRelevant: true),
        ], topK: 5)

        #expect(metrics.notFoundAccuracy == 0.5)
        #expect(metrics.unanswerableWithKeywordMatch == 1)
    }

    @Test func percentileUsesNearestRank() {
        let values = (1...20).map(Double.init)
        #expect(RetrievalMetrics.percentile(0.5, of: values) == 10)
        #expect(RetrievalMetrics.percentile(0.95, of: values) == 19)
        #expect(RetrievalMetrics.percentile(1, of: values) == 20)
        #expect(RetrievalMetrics.percentile(0.5, of: []) == 0)
    }

    @Test func emptyOutcomesGiveZeroes() {
        let metrics = RetrievalMetrics(outcomes: [], topK: 5)
        #expect(metrics.recallAtK == 0)
        #expect(metrics.meanReciprocalRank == 0)
        #expect(metrics.notFoundAccuracy == 0)
    }

    @Test func sweepAppliesTheGateAtEachThreshold() throws {
        let outcomes = [
            outcome("strong", similarity: 0.92),
            outcome("weak", similarity: 0.81),
            outcome("offTopicKeyword", answerable: false, similarity: 0.85, keywordMatches: 1),
            outcome("offTopic", answerable: false, similarity: 0.75),
        ]

        let withKeywords = ThresholdResult.sweep(outcomes, countingKeywords: true)
        let similarityOnly = ThresholdResult.sweep(outcomes, countingKeywords: false)

        #expect(withKeywords.count == 26)
        let at086 = try #require(similarityOnly.first { abs($0.threshold - 0.86) < 1e-6 })
        #expect(at086.answerablePassed == 1)
        #expect(at086.unanswerableRefused == 2)
        #expect(at086.notFoundAccuracy == 0.75)

        let best = try #require(ThresholdResult.best(of: similarityOnly))
        #expect(abs(best.threshold - 0.76) < 1e-6)
        #expect(best.notFoundAccuracy == 0.75)
        #expect(try #require(ThresholdResult.best(of: withKeywords)).notFoundAccuracy == 0.75)
    }

    @Test func gateWithoutSimilarityReliesOnKeywords() {
        let keywordOnly = outcome("a", similarity: nil, keywordMatches: 1)
        #expect(keywordOnly.passesGate(at: 0.9, countingKeywords: true))
        #expect(!keywordOnly.passesGate(at: 0.9, countingKeywords: false))
    }
}
