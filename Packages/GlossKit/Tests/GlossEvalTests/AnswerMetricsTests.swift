import Testing

@testable import gloss_eval

@Suite struct AnswerMetricsTests {
    func record(
        _ verdict: AnswerRecord.Verdict,
        answerable: Bool = true,
        cited: [Int] = [],
        valid: Int? = nil,
        milliseconds: Double = 1000
    ) -> AnswerRecord {
        AnswerRecord(
            id: "q",
            follows: nil,
            searchedQuestion: "?",
            answerable: answerable,
            expected: answerable ? [.init(file: "A.pdf", page: 1)] : [],
            verdict: verdict,
            answer: "",
            cited: cited.map { .init(file: "A.pdf", page: $0) },
            validCitationCount: valid ?? cited.count,
            error: nil,
            milliseconds: milliseconds
        )
    }

    @Test func scoresCitationsAndRefusals() {
        let metrics = AnswerMetrics([
            record(.answered, cited: [2, 1]),
            record(.answered, cited: [3], valid: 0),
            record(.unsupported),
            record(.notFound),
            record(.failed),
            record(.notFound, answerable: false),
            record(.answered, answerable: false, cited: [1]),
            record(.failed, answerable: false),
        ])

        #expect(metrics.citationCount == 4)
        #expect(metrics.citationValidity == 0.75)
        // One of the three answers to answerable questions cites page 1.
        #expect(abs(metrics.citationCorrectness - 1.0 / 3) < 1e-12)
        // Three answered and one refused, out of eight.
        #expect(metrics.notFoundAccuracy == 0.5)
        #expect(abs(metrics.refusalRate - 1.0 / 3) < 1e-12)
        #expect(metrics.wronglyRefused == 1)
        #expect(metrics.wronglyAnswered == 1)
        #expect(metrics.unsupportedCount == 1)
        #expect(metrics.failedCount == 2)
    }

    @Test func correctMeansCitingAnExpectedPageOrRefusing() {
        #expect(record(.answered, cited: [2, 1]).isCorrect)
        #expect(!record(.answered, cited: [2]).isCorrect)
        #expect(!record(.notFound).isCorrect)
        #expect(record(.notFound, answerable: false).isCorrect)
        #expect(!record(.failed, answerable: false).isCorrect)
    }

    @Test func noCitationsCountAsValid() {
        #expect(AnswerMetrics([]).citationValidity == 1)
        #expect(AnswerMetrics([]).citationCorrectness == 0)
    }
}
