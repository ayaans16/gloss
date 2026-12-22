import Foundation
import GlossCore

/// An answer whose citations all point to passages that were in the prompt.
public struct CitedAnswer: Hashable, Sendable {
    public enum Segment: Hashable, Sendable {
        case text(String)
        /// A citation of `sources[number - 1]`.
        case citation(number: Int)
    }

    public let segments: [Segment]
    /// The cited passages, numbered from 1 in the order the answer cites them.
    public let sources: [Passage]

    public var citations: [Citation] {
        sources.map { Citation(chunk: $0.chunk) }
    }

    /// The answer without its citations.
    public var plainText: String {
        segments.map { segment in
            switch segment {
            case .text(let text): text
            case .citation: ""
            }
        }
        .joined()
        .replacing(/\s+(?=[.,;:!?])/, with: "")
        .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
