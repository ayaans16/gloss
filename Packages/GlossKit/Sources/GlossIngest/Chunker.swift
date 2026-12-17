import GlossCore
import NaturalLanguage

public struct Chunker: Sendable {
    /// A chunk stops growing once it reaches this size.
    public let targetTokens: Int
    public let maxTokens: Int

    public init(targetTokens: Int = 250, maxTokens: Int = 350) {
        precondition(targetTokens > 0 && maxTokens >= targetTokens)
        self.targetTokens = targetTokens
        self.maxTokens = maxTokens
    }

    /// Splits the pages of one document into chunks, numbered in reading order.
    public func chunks(for pages: [Page]) -> [Chunk] {
        var chunks: [Chunk] = []
        for page in pages {
            let characters = Array(page.text)
            for range in chunkRanges(in: page.text, characters: characters) {
                chunks.append(Chunk(
                    id: ChunkID(),
                    documentID: page.documentID,
                    pageID: page.id,
                    pageNumber: page.number,
                    ordinal: chunks.count,
                    text: String(characters[range]),
                    characterRange: range,
                    tokenEstimate: TokenEstimator.tokens(forCharacterCount: range.count)
                ))
            }
        }
        return chunks
    }

    private func chunkRanges(in text: String, characters: [Character]) -> [Range<Int>] {
        let sentences = sentenceRanges(in: text, characters: characters)
        var ranges: [Range<Int>] = []
        var start = 0

        while start < sentences.count {
            var end = start + 1
            while end < sentences.count,
                  tokens(in: sentences[start..<end]) < targetTokens,
                  tokens(in: sentences[start...end]) <= maxTokens {
                end += 1
            }
            ranges.append(sentences[start].lowerBound..<sentences[end - 1].upperBound)

            guard end < sentences.count else { break }
            start = canOverlap(sentences, at: end - 1) ? end - 1 : end
        }
        return ranges
    }

    /// A sentence is repeated in the next chunk only if it leaves room there
    /// for at least one new sentence.
    private func canOverlap(_ sentences: [Range<Int>], at index: Int) -> Bool {
        tokens(in: sentences[index...index]) < targetTokens
            && tokens(in: sentences[index...(index + 1)]) <= maxTokens
    }

    private func tokens(in sentences: ArraySlice<Range<Int>>) -> Int {
        guard let first = sentences.first, let last = sentences.last else { return 0 }
        return TokenEstimator.tokens(forCharacterCount: last.upperBound - first.lowerBound)
    }

    // MARK: - Sentences

    /// Character ranges of the sentences, without surrounding whitespace. Any
    /// sentence over the limit is broken up.
    private func sentenceRanges(in text: String, characters: [Character]) -> [Range<Int>] {
        let tokenizer = NLTokenizer(unit: .sentence)
        tokenizer.string = text

        var ranges: [Range<Int>] = []
        var index = text.startIndex
        var offset = 0
        for token in tokenizer.tokens(for: text.startIndex..<text.endIndex) {
            let lower = offset + text.distance(from: index, to: token.lowerBound)
            let upper = lower + text.distance(from: token.lowerBound, to: token.upperBound)
            (index, offset) = (token.upperBound, upper)
            ranges += split(lower..<upper, in: characters)
        }
        return ranges
    }

    private func split(_ range: Range<Int>, in characters: [Character]) -> [Range<Int>] {
        let limit = maxTokens * TokenEstimator.charactersPerToken
        var pieces: [Range<Int>] = []
        var rest = trim(range, in: characters)

        while rest.count > limit {
            let hardEnd = rest.lowerBound + limit
            let lastSpace = characters[rest.lowerBound...hardEnd].lastIndex(where: \.isWhitespace)
            let end = lastSpace ?? hardEnd
            pieces.append(trim(rest.lowerBound..<end, in: characters))
            rest = trim(end..<rest.upperBound, in: characters)
        }
        if !rest.isEmpty {
            pieces.append(rest)
        }
        return pieces
    }

    private func trim(_ range: Range<Int>, in characters: [Character]) -> Range<Int> {
        guard let first = characters[range].firstIndex(where: { !$0.isWhitespace }),
              let last = characters[range].lastIndex(where: { !$0.isWhitespace })
        else { return range.lowerBound..<range.lowerBound }
        return first..<(last + 1)
    }
}
