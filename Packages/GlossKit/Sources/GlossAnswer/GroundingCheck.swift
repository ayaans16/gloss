import NaturalLanguage

/// Looks for the names and numbers of a question or an answer in the sources.
///
/// The model sometimes answers from memory and cites whatever it was given.
/// Its wording always differs from the sources, but names and numbers don't
/// get paraphrased, so one that no source contains gives it away.
struct GroundingCheck {
    private let sourceWords: Set<String>

    init(sources: [PromptSource]) {
        sourceWords = sources.reduce(into: []) { words, source in
            words.formUnion(Self.words(in: source.passage.document.fileName).map(\.folded))
            words.formUnion(Self.words(in: source.passage.chunk.text).map(\.folded))
        }
    }

    /// True if the question names something that no source mentions. Numbers
    /// count only as part of a name, as in "ISO 27001": "the 3 types" may be the
    /// user's own count.
    func isAboutSomethingElse(_ question: String) -> Bool {
        let words = Self.words(in: question)
        let names = Self.names(in: words, of: question)
        return words.indices.contains { index in
            let isPartOfName = names.contains(index)
                || (words[index].isNumber && index > 0 && names.contains(index - 1))
            return isPartOfName && !isInSources(words[index])
        }
    }

    /// True if the sources contain every name and number in the answer.
    func supports(_ answer: String) -> Bool {
        let words = Self.words(in: answer)
        let names = Self.names(in: words, of: answer)
        return words.indices.allSatisfy { index in
            !(names.contains(index) || words[index].isNumber) || isInSources(words[index])
        }
    }

    private func isInSources(_ word: Word) -> Bool {
        let folded = word.folded
        if sourceWords.contains(folded) { return true }
        if word.isNumber {
            return Int(folded).flatMap(Self.spelledOut).map(sourceWords.contains) ?? false
        }
        // "Function" and "Functions" are the same name.
        return sourceWords.contains(folded + "s") || (folded.hasSuffix("s") && sourceWords.contains(String(folded.dropLast())))
    }

    // MARK: - Words

    private struct Word {
        let text: Substring
        let startsSentence: Bool

        var folded: String { text.lowercased() }
        var isNumber: Bool { text.allSatisfy(\.isNumber) }
        var isCapitalized: Bool { text.first?.isUppercase ?? false }
        /// "SSH", "AAL3" or "IaaS".
        var isCode: Bool {
            let capitals = text.count(where: \.isUppercase)
            return capitals > 1 || (capitals > 0 && text.contains(where: \.isNumber))
        }
    }

    private static func words(in text: String) -> [Word] {
        // "10,000" and "10000" are the same number.
        let text = text.replacing(/(\d),(?=\d{3})/) { $0.output.1 }
        var words: [Word] = []
        var end = text.startIndex
        for match in text.matches(of: /[\p{L}\p{N}]+/) {
            let gap = text[end..<match.range.lowerBound]
            words.append(Word(
                text: match.output,
                startsSentence: words.isEmpty || gap.contains { ".?!:;•\"“\n".contains($0) }
            ))
            end = match.range.upperBound
        }
        return words
    }

    /// Indices of the words that look like names: codes, and capitalized words
    /// inside a sentence. Single letters are too common to tell.
    private static func names(in words: [Word], of text: String) -> Set<Int> {
        let capitalized = words.count(where: \.isCapitalized)
        // In a title or all capitals, and in German, capitals mean little.
        let capitalsMeanNames = capitalized * 2 <= words.count
            && NLLanguageRecognizer.dominantLanguage(for: text) != .german
        let isAllCapitals = !text.contains(where: \.isLowercase)
        return Set(words.indices.filter { index in
            let word = words[index]
            guard word.text.count > 1, !word.isNumber else { return false }
            if word.isCode { return !isAllCapitals || word.text.contains(where: \.isNumber) }
            return capitalsMeanNames && word.isCapitalized && !word.startsSentence
        })
    }

    private static func spelledOut(_ number: Int) -> String? {
        let names = [
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
            "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty",
        ]
        return names.indices.contains(number) ? names[number] : nil
    }
}
