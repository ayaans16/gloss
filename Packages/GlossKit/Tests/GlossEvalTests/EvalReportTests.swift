import Foundation
import GlossRetrieve
import Testing

@testable import gloss_eval

@Suite struct EvalReportTests {
    func report(commit: String = "abc1234", dirty: Bool = false, date: Date = .now, recall: Bool = true) -> EvalReport {
        let outcomes = [
            outcome("hit", retrieved: recall ? [1] : [2]),
            outcome("none", answerable: false, isRelevant: false),
        ]
        return EvalReport(
            date: date,
            commit: commit,
            hasUncommittedChanges: dirty,
            settings: .init(HybridRetriever.Configuration(), chunkTokens: 250),
            corpus: Corpus.Summary(documents: 1, pages: 10, chunks: 20, indexingSeconds: 2),
            metrics: RetrievalMetrics(outcomes: outcomes, topK: 5),
            thresholds: ThresholdResult.sweep(outcomes, countingKeywords: true),
            similarityOnlyThresholds: ThresholdResult.sweep(outcomes, countingKeywords: false),
            questions: outcomes
        )
    }

    @Test func nameHasTheDateAndCommit() {
        let date = Date.now
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        #expect(report(date: date).name == "\(day)-abc1234")
        #expect(report(dirty: true, date: date).name == "\(day)-abc1234-dirty")
    }

    @Test func markdownComparesWithThePreviousRun() {
        let previous = report(commit: "old0000", recall: false)
        let markdown = report().markdown(comparedWith: previous)
        #expect(markdown.contains("| Recall@5 | 1.000 | 0.000 | +1.000 |"))
        #expect(markdown.contains("Previous ("))
        #expect(markdown.contains("## Answerable questions missed in the top 5\n\nNone."))
    }

    @Test func markdownListsMissedQuestions() {
        let markdown = report(recall: false).markdown(comparedWith: nil)
        #expect(markdown.contains("| hit | hit | A.pdf p1 | not found | A.pdf p2 |"))
    }

    @Test func markdownScoresAnswersAndListsWrongOnes() {
        var report = report()
        #expect(!report.markdown(comparedWith: nil).contains("## Answers"))

        let source = EvalQuestion.Source(file: "A.pdf", page: 1)
        let right = AnswerRecord(
            id: "right", follows: nil, searchedQuestion: "?", answerable: true, expected: [source],
            verdict: .answered, answer: "Yes.", cited: [source], validCitationCount: 1, error: nil, milliseconds: 2000
        )
        let wrong = AnswerRecord(
            id: "wrong", follows: "right", searchedQuestion: "Why yes?", answerable: false, expected: [],
            verdict: .answered, answer: "Because | so.", cited: [source], validCitationCount: 1, error: nil,
            milliseconds: 2000
        )
        report.answers = .init(system: "Version 27", outcomes: [right, wrong])

        let markdown = report.markdown(comparedWith: nil)
        #expect(markdown.contains("| Metric | All 2 | 1 follow-ups | Target |"))
        #expect(markdown.contains("| Citation validity | 1.000 | 1.000 | 1.000 |"))
        #expect(markdown.contains("| Not-found accuracy | 0.500 | 0.000 | 0.800 |"))
        #expect(markdown.contains("| wrong | Why yes? | answered |  | A.pdf p1 | Because \\| so. |"))
        #expect(!markdown.contains("| right |"))
    }

    @Test func writesJSONAndMarkdownAndFindsTheLatestOtherReport() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "gloss-eval-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let older = report(commit: "old0000", date: .now.addingTimeInterval(-86_400 * 2))
        let newer = report(commit: "new0000", date: .now.addingTimeInterval(-86_400))
        try older.write(to: directory, comparedWith: nil)
        try newer.write(to: directory, comparedWith: older)
        let current = report()

        #expect(FileManager.default.fileExists(atPath: directory.appending(path: "\(newer.name).md").path(percentEncoded: false)))
        #expect(EvalReport.latest(in: directory, excluding: current.name)?.commit == "new0000")
        #expect(EvalReport.latest(in: directory, excluding: newer.name)?.commit == "old0000")
    }
}
