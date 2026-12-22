public struct PageCleaner: Sendable {
    /// How many lines at the top and bottom of a page can be a header or footer.
    private static let edgeLineCount = 2

    /// With fewer pages than this, repetition says little about whether a line
    /// is a header.
    private static let minimumPagesForRepetition = 3

    public init() {}

    /// Only remove headers and footers from files with real pages. In notes split
    /// by section, "Week 1", "Week 2" are headings, not page numbers.
    public func clean(_ pages: [ExtractedPage], removingHeadersAndFooters: Bool) -> [ExtractedPage] {
        var pageLines = pages.map { lines(of: $0.text) }
        if removingHeadersAndFooters {
            removeHeadersAndFooters(from: &pageLines, numbers: pages.map(\.number))
        }
        return zip(pages, pageLines).map { page, lines in
            var page = page
            page.text = joinLines(lines)
            return page
        }
    }

    // MARK: - Whitespace and line breaks

    private func lines(of text: String) -> [String] {
        text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { rawLine in
            let words = rawLine
                .filter { $0.isWhitespace || !$0.isControl }
                .split(whereSeparator: \.isWhitespace)
            let line = words.joined(separator: " ")
            let visible = line.filter { $0 != Self.softHyphen }
            return line.last == Self.softHyphen ? visible + "-" : visible
        }
    }

    /// Joins wrapped lines back into sentences. The sentence tokenizer treats
    /// every newline as a break, so only real ones should be left.
    private func joinLines(_ lines: [String]) -> String {
        // A line much shorter than the rest ended on purpose, like a heading
        // or a table row.
        let shortestWrappedLine = (lines.map(\.count).max() ?? 0) * 2 / 5
        var result = ""
        var previousLineLength = 0
        var newlines = 0

        for line in lines {
            newlines += 1
            guard let first = line.first else { continue }

            if result.isEmpty {
                result = line
            } else if newlines == 1, endsWithHyphenatedWord(result), first.isLetter {
                if first.isLowercase, !endsWithCompound(result) {
                    result.removeLast()
                }
                result += line
            } else if newlines == 1, first.isLowercase, previousLineLength >= shortestWrappedLine {
                result += " " + line
            } else {
                result += (newlines == 1 ? "\n" : "\n\n") + line
            }
            previousLineLength = line.count
            newlines = 0
        }
        return result
    }

    private func endsWithHyphenatedWord(_ text: String) -> Bool {
        guard let last = text.last, Self.hyphens.contains(last) else { return false }
        return text.dropLast().last?.isLetter ?? false
    }

    /// True for "man-in-". The word already has a hyphen, so the one at the end
    /// is probably part of it rather than a line-break hyphen.
    private func endsWithCompound(_ text: String) -> Bool {
        text.dropLast()
            .reversed()
            .prefix { !$0.isWhitespace }
            .contains(where: Self.hyphens.contains)
    }

    private static let hyphens: Set<Character> = ["-", "\u{2010}"]
    private static let softHyphen: Character = "\u{AD}"

    // MARK: - Headers and footers

    /// Taking lines off the edge brings the next ones to it, so this repeats
    /// until it has worked through headers of any height.
    private func removeHeadersAndFooters(from pageLines: inout [[String]], numbers: [Int]) {
        while true {
            let repeated = repeatedEdgeKeys(in: pageLines, numbers: numbers)
            guard !repeated.isEmpty else { return }
            for (page, number) in numbers.enumerated() {
                let lines = pageLines[page]
                let edges = edgeIndices(of: lines)
                pageLines[page] = lines.indices
                    .filter { !edges.contains($0) || repeated.isDisjoint(with: keys(for: lines[$0], pageNumber: number)) }
                    .map { lines[$0] }
            }
        }
    }

    private func edgeIndices(of lines: [String]) -> Set<Int> {
        let nonEmpty = lines.indices.filter { !lines[$0].isEmpty }
        return Set(nonEmpty.prefix(Self.edgeLineCount) + nonEmpty.suffix(Self.edgeLineCount))
    }

    private func repeatedEdgeKeys(in pageLines: [[String]], numbers: [Int]) -> Set<String> {
        guard pageLines.count >= Self.minimumPagesForRepetition else { return [] }

        var pageCounts: [String: Int] = [:]
        for (lines, number) in zip(pageLines, numbers) {
            let pageKeys = edgeIndices(of: lines).reduce(into: Set<String>()) { result, index in
                result.formUnion(keys(for: lines[index], pageNumber: number))
            }
            for key in pageKeys {
                pageCounts[key, default: 0] += 1
            }
        }
        return Set(pageCounts.filter { $0.value * 2 > pageLines.count }.keys)
    }

    /// The line itself, plus one variant per number with that number written
    /// relative to the page. "CIS3760 p. 14" and "CIS3760 p. 15" share a variant
    /// when they're on consecutive pages, while unrelated numbers never match.
    private func keys(for line: String, pageNumber: Int) -> Set<String> {
        var keys: Set<String> = [line]
        for match in line.matches(of: /[0-9]+/) {
            guard let number = Int(match.output) else { continue }
            let offset = number - pageNumber
            keys.insert(line.replacingCharacters(in: match.range, with: "\u{0}\(offset)"))
        }
        return keys
    }
}

private extension Character {
    var isControl: Bool {
        unicodeScalars.allSatisfy { $0.properties.generalCategory == .control }
    }
}
