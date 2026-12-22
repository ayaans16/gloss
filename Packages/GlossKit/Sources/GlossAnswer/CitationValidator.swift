import Foundation
import GlossCore

/// Turns the labels a model wrote into links to the passages they stand for.
/// Labels that weren't in the prompt are removed, so a made-up citation never
/// reaches the screen.
public struct CitationValidator: Sendable {
    public init() {}

    /// Pass `isPartial` while the answer is still streaming, to hold back a
    /// label that has only half arrived.
    public func validate(_ answer: GlossAnswer, sources: [PromptSource], isPartial: Bool = false) -> CitedAnswer {
        let passages = Dictionary(uniqueKeysWithValues: sources.map { ($0.label, $0.passage) })
        var cited: [Passage] = []
        func number(for label: String) -> Int? {
            guard let passage = passages[Self.normalized(label)] else { return nil }
            if let index = cited.firstIndex(where: { $0.id == passage.id }) { return index + 1 }
            cited.append(passage)
            return cited.count
        }

        var text = answer.answer
        if isPartial {
            text = text.replacing(/\s*[\[(]\s*(?:[Ss\d][\dSs,;\s]*)?$/, with: "")
        }

        // "[S1], [S2]" reads as one group, and leaves no commas behind.
        text = text.replacing(/([\])])\s*[,;]\s*(?=[\[(]\s*[Ss]\d)/) { $0.output.1 }

        var segments: [CitedAnswer.Segment] = []
        var pending = ""
        var rest = text[...]
        // One or more labels in brackets, as in [S1], (S2) or [S1, S3]. Plain
        // numbers such as [12] are references copied out of a source. They'd
        // look like citations, so they go too.
        let pattern = /[\[(]\s*([Ss]\d+(?:\s*(?:,|;|&|and)\s*[Ss]\d+)*)\s*[\])]|\[\s*\d+(?:\s*[,;–-]\s*\d+)*\s*\]/
        while let match = rest.firstMatch(of: pattern) {
            pending += rest[..<match.range.lowerBound]
            rest = rest[match.range.upperBound...]

            var numbers: [Int] = []
            for label in (match.output.1 ?? "").matches(of: /[Ss]\d+/) {
                if let number = number(for: String(label.output)), !numbers.contains(number) {
                    numbers.append(number)
                }
            }
            if numbers.isEmpty {
                pending = String(pending.trimmingSuffix(while: \.isWhitespace))
                continue
            }
            if !pending.isEmpty {
                segments.append(.text(pending))
                pending = ""
            }
            for number in numbers where segments.last != .citation(number: number) {
                segments.append(.citation(number: number))
            }
        }
        pending += rest
        if !pending.isEmpty { segments.append(.text(pending)) }

        for label in answer.citations {
            _ = number(for: label)
        }
        return CitedAnswer(segments: segments, sources: cited)
    }

    /// "[s1]" and " S1 " both mean S1.
    private static func normalized(_ label: String) -> String {
        label.filter { $0.isLetter || $0.isNumber }.uppercased()
    }
}

private extension StringProtocol {
    func trimmingSuffix(while predicate: (Character) -> Bool) -> SubSequence {
        var end = endIndex
        while end > startIndex, predicate(self[index(before: end)]) { formIndex(before: &end) }
        return self[..<end]
    }
}
