import Foundation
import GlossAnswer
import GlossCore

/// Asks every question through the same engine as the app.
struct AnswerRun {
    let engine: AnswerEngine

    func run(_ questions: [EvalQuestion], scope: (EvalQuestion) -> SearchScope) async -> [AnswerRecord] {
        var exchanges: [String: Exchange] = [:]
        var records: [AnswerRecord] = []
        for question in questions {
            let previous = question.follows.flatMap { exchanges[$0] }
            let (record, outcome) = await ask(question, in: scope(question), after: previous)
            exchanges[question.id] = outcome.map { Exchange(question: record.searchedQuestion, outcome: $0) }
            records.append(record)
            if records.count.isMultiple(of: 10) { print("Answered \(records.count) of \(questions.count).") }
        }
        return records
    }

    private func ask(
        _ question: EvalQuestion,
        in scope: SearchScope,
        after previous: Exchange?
    ) async -> (AnswerRecord, AnswerOutcome?) {
        var searched = question.question
        var retrieved: Set<ChunkID> = []
        var outcome: AnswerOutcome?
        var failure: String?

        let start = ContinuousClock.now
        do {
            for try await event in engine.answer(question.question, in: scope, after: previous) {
                switch event {
                case .retrieved(let text, let result):
                    searched = text
                    retrieved = Set(result.passages.map(\.id))
                case .partial: break
                case .finished(let finished): outcome = finished
                }
            }
        } catch {
            failure = "\(error)"
        }
        let elapsed = ContinuousClock.now - start

        let (verdict, answer): (AnswerRecord.Verdict, CitedAnswer?) = switch outcome {
        case .answered(let answer): (.answered, answer)
        case .unsupported(let answer): (.unsupported, answer)
        case .notFound: (.notFound, nil)
        case nil: (.failed, nil)
        }
        let sources = answer?.sources ?? []
        let record = AnswerRecord(
            id: question.id,
            follows: question.follows,
            searchedQuestion: searched,
            answerable: question.answerable,
            expected: question.expected,
            verdict: verdict,
            answer: answer?.plainText ?? "",
            cited: sources.map { EvalQuestion.Source(file: $0.document.fileName, page: $0.chunk.pageNumber) },
            validCitationCount: sources.filter { retrieved.contains($0.id) }.count,
            error: failure,
            milliseconds: elapsed.milliseconds
        )
        return (record, outcome)
    }
}
