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
            settings: .init(HybridRetriever.Configuration()),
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
