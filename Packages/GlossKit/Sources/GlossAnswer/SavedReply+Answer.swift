import GlossCore

extension SavedReply {
    public init(
        outcome: Outcome,
        searchedQuestion: String?,
        answer: CitedAnswer?,
        passages: [Passage],
        usedVectorSearch: Bool
    ) {
        let text = answer?.segments.map { segment in
            switch segment {
            case .text(let text): text
            case .citation(let number): "[\(Self.label(number))]"
            }
        }
        self.init(
            outcome: outcome,
            searchedQuestion: searchedQuestion,
            text: text?.joined() ?? "",
            sources: answer?.sources.map(\.id) ?? [],
            passages: passages.map(\.id),
            usedVectorSearch: usedVectorSearch
        )
    }

    /// The passages this reply points to, each once.
    public var chunkIDs: Set<ChunkID> { Set(sources).union(passages) }

    /// The answer, without the citations of any source that's missing from
    /// `passages`.
    public func answer(from passages: [ChunkID: Passage]) -> CitedAnswer {
        let found = sources.enumerated().compactMap { index, id in
            passages[id].map { PromptSource(label: Self.label(index + 1), passage: $0) }
        }
        return CitationValidator().validate(
            GlossAnswer(answer: text, citations: found.map(\.label), notFound: false),
            sources: found
        )
    }

    private static func label(_ number: Int) -> String { "S\(number)" }
}
