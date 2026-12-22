import Foundation
import GlossRetrieve

struct EvalReport: Codable {
    struct Settings: Codable, Hashable {
        let method: String
        let topK: Int
        let candidateCount: Int
        let fusionConstant: Int
        let similarityThreshold: Float
        /// Nil in reports from before these could be changed.
        let keywordWeight: Double?
        let chunkTokens: Int?

        init(_ configuration: HybridRetriever.Configuration, chunkTokens: Int) {
            method = configuration.method.rawValue
            topK = configuration.topK
            candidateCount = configuration.candidateCount
            fusionConstant = configuration.fusionConstant
            similarityThreshold = configuration.similarityThreshold
            keywordWeight = configuration.keywordWeight
            self.chunkTokens = chunkTokens
        }
    }

    struct Answers: Codable {
        /// The model ships with the system, so results only compare within one
        /// version.
        let system: String
        let metrics: AnswerMetrics
        /// The same metrics on follow-up questions alone.
        let followUpMetrics: AnswerMetrics
        let outcomes: [AnswerRecord]

        init(system: String, outcomes: [AnswerRecord]) {
            self.system = system
            self.outcomes = outcomes
            metrics = AnswerMetrics(outcomes)
            followUpMetrics = AnswerMetrics(outcomes.filter { $0.follows != nil })
        }
    }

    let date: Date
    let commit: String
    let hasUncommittedChanges: Bool
    let settings: Settings
    let corpus: Corpus.Summary
    let metrics: RetrievalMetrics
    /// The gate as the app runs it: similar enough, or any keyword match.
    let thresholds: [ThresholdResult]
    /// The gate on similarity alone.
    let similarityOnlyThresholds: [ThresholdResult]
    let questions: [QuestionOutcome]
    /// Nil if the run only measured retrieval.
    var answers: Answers?

    /// Date and commit, such as "2026-12-17-5d2aa61".
    var name: String {
        let day = date.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        return "\(day)-\(commit)\(hasUncommittedChanges ? "-dirty" : "")"
    }

    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    /// The newest report in `directory` other than one named `name`.
    static func latest(in directory: URL, excluding name: String) -> EvalReport? {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files
            .filter { $0.pathExtension == "json" && $0.deletingPathExtension().lastPathComponent != name }
            .compactMap { try? decoder.decode(EvalReport.self, from: Data(contentsOf: $0)) }
            .max { $0.date < $1.date }
    }

    func write(to directory: URL, comparedWith previous: EvalReport?) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Self.encoder.encode(self).write(to: directory.appending(path: "\(name).json"))
        try markdown(comparedWith: previous).write(
            to: directory.appending(path: "\(name).md"),
            atomically: true,
            encoding: .utf8
        )
    }

    func markdown(comparedWith previous: EvalReport?) -> String {
        var lines: [String] = []
        lines.append("# \(answers == nil ? "Retrieval" : "Retrieval and answer") eval \(name)")
        lines.append("")
        lines.append(
            "\(settings.method), top \(settings.topK), \(settings.candidateCount) candidates per search, "
                + "RRF k = \(settings.fusionConstant), keyword weight \(settings.keywordWeight ?? 1), "
                + "chunks of \(settings.chunkTokens ?? 250) tokens, similarity threshold \(Self.format(settings.similarityThreshold))."
        )
        lines.append(
            "\(corpus.documents) documents, \(corpus.pages) pages and \(corpus.chunks) chunks, indexed in "
                + "\(String(format: "%.1f", corpus.indexingSeconds)) s (\(Int(corpus.pagesPerMinute)) pages a minute). "
                + "\(metrics.answerableCount) answerable and \(metrics.unanswerableCount) unanswerable questions."
        )
        lines.append("")

        let header = previous.map { "Previous (\($0.name))" } ?? "Previous"
        lines.append("| Metric | This run | \(header) | Change |")
        lines.append("| --- | --- | --- | --- |")
        func row(_ label: String, _ value: (EvalReport) -> Double, milliseconds: Bool = false) {
            let current = value(self)
            let format: (Double) -> String = { milliseconds ? String(format: "%.1f ms", $0) : String(format: "%.3f", $0) }
            guard let previous else {
                lines.append("| \(label) | \(format(current)) | | |")
                return
            }
            let before = value(previous)
            let change = current - before
            let sign = change > 0 ? "+" : ""
            let changeText = milliseconds ? String(format: "%@%.1f ms", sign, change) : String(format: "%@%.3f", sign, change)
            lines.append("| \(label) | \(format(current)) | \(format(before)) | \(changeText) |")
        }
        row("Recall@\(settings.topK)", \.metrics.recallAtK)
        row("MRR (top \(questions.map(\.retrieved.count).max() ?? 0))", \.metrics.meanReciprocalRank)
        row("Not-found accuracy", \.metrics.notFoundAccuracy)
        row("Latency p50", \.metrics.latencyP50, milliseconds: true)
        row("Latency p95", \.metrics.latencyP95, milliseconds: true)
        lines.append("")
        lines.append(
            "\(metrics.unanswerableWithKeywordMatch) of \(metrics.unanswerableCount) unanswerable questions "
                + "had at least one keyword match."
        )
        lines.append("")

        if let answers { lines += Self.answerLines(answers) }

        lines.append("## Relevance threshold")
        lines.append("")
        if let best = ThresholdResult.best(of: thresholds), let similarityOnly = ThresholdResult.best(of: similarityOnlyThresholds) {
            lines.append(
                "Best threshold for the gate as the app runs it (similar enough, or any keyword match): "
                    + "\(Self.format(best.threshold)), with not-found accuracy \(String(format: "%.3f", best.notFoundAccuracy))."
            )
            lines.append(
                "Best threshold on similarity alone: \(Self.format(similarityOnly.threshold)), "
                    + "with not-found accuracy \(String(format: "%.3f", similarityOnly.notFoundAccuracy))."
            )
            lines.append("")
        }
        lines.append("| Threshold | Accuracy | Answerable passed | Unanswerable refused | Accuracy, similarity only |")
        lines.append("| --- | --- | --- | --- | --- |")
        for (gate, similarityOnly) in zip(thresholds, similarityOnlyThresholds) where Int((gate.threshold * 100).rounded()) % 5 == 0 {
            lines.append(
                "| \(Self.format(gate.threshold)) | \(String(format: "%.3f", gate.notFoundAccuracy)) | "
                    + "\(gate.answerablePassed) of \(metrics.answerableCount) | "
                    + "\(gate.unanswerableRefused) of \(metrics.unanswerableCount) | "
                    + "\(String(format: "%.3f", similarityOnly.notFoundAccuracy)) |"
            )
        }
        lines.append("")

        let missed = questions.filter { $0.answerable && ($0.firstExpectedRank ?? .max) > settings.topK }
        lines.append("## Answerable questions missed in the top \(settings.topK)")
        lines.append("")
        if missed.isEmpty {
            lines.append("None.")
        } else {
            lines.append("| ID | Question | Expected | Rank | Top 3 |")
            lines.append("| --- | --- | --- | --- | --- |")
            for outcome in missed {
                let expected = outcome.expected.map(\.description).joined(separator: ", ")
                let top = outcome.retrieved.prefix(3).map(\.description).joined(separator: ", ")
                let rank = outcome.firstExpectedRank.map(String.init) ?? "not found"
                lines.append("| \(outcome.id) | \(outcome.question) | \(expected) | \(rank) | \(top) |")
            }
        }
        lines.append("")
        return lines.joined(separator: "\n")
    }

    private static func answerLines(_ answers: Answers) -> [String] {
        let all = answers.metrics
        let followUps = answers.followUpMetrics
        func number(_ value: Double) -> String { String(format: "%.3f", value) }
        func seconds(_ value: Double) -> String { String(format: "%.1f s", value / 1000) }

        var lines = ["## Answers", "", "Generated by the on-device model in \(answers.system).", ""]
        lines.append("| Metric | All \(all.count) | \(followUps.count) follow-ups | Target |")
        lines.append("| --- | --- | --- | --- |")
        lines.append("| Citation validity | \(number(all.citationValidity)) | \(number(followUps.citationValidity)) | 1.000 |")
        lines.append("| Citation correctness | \(number(all.citationCorrectness)) | \(number(followUps.citationCorrectness)) | 0.750 |")
        lines.append("| Not-found accuracy | \(number(all.notFoundAccuracy)) | \(number(followUps.notFoundAccuracy)) | 0.800 |")
        lines.append("| Unanswerable refused | \(number(all.refusalRate)) | \(number(followUps.refusalRate)) | |")
        lines.append("| Latency p50 | \(seconds(all.latencyP50)) | \(seconds(followUps.latencyP50)) | 3.0 s on an iPhone 15 Pro |")
        lines.append("| Latency p95 | \(seconds(all.latencyP95)) | \(seconds(followUps.latencyP95)) | |")
        lines.append("")
        lines.append(
            "\(all.citationCount) citations shown. \(all.wronglyRefused) answerable questions refused, "
                + "\(all.wronglyAnswered) unanswerable ones answered, \(all.unsupportedCount) answers without a source, "
                + "\(all.failedCount) failures."
        )
        lines.append("")

        let wrong = answers.outcomes.filter { !$0.isCorrect }
        lines.append("### Questions answered wrongly")
        lines.append("")
        if wrong.isEmpty {
            lines.append("None.")
        } else {
            lines.append("| ID | Searched for | Verdict | Expected | Cited | Answer |")
            lines.append("| --- | --- | --- | --- | --- | --- |")
            for outcome in wrong {
                let expected = outcome.expected.map(\.description).joined(separator: ", ")
                let cited = outcome.cited.map(\.description).joined(separator: ", ")
                let answer = (outcome.error ?? outcome.answer)
                    .replacing("|", with: "\\|")
                    .split(whereSeparator: \.isNewline)
                    .joined(separator: " ")
                lines.append(
                    "| \(outcome.id) | \(outcome.searchedQuestion) | \(outcome.verdict.rawValue) | "
                        + "\(expected) | \(cited) | \(answer) |"
                )
            }
        }
        lines.append("")
        return lines
    }

    private static func format(_ threshold: Float) -> String {
        String(format: "%.2f", threshold)
    }
}
