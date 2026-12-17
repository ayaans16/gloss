/// Splits text at Markdown `#` headings, so files without pages can still be
/// cited by section.
enum HeadingSplitter {
    static func sections(of text: String) -> [String] {
        var sections: [[Substring]] = [[]]
        var isInCodeFence = false

        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let trimmed = line.drop(while: \.isWhitespace)
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                isInCodeFence.toggle()
            }
            if !isInCodeFence, isHeading(line) {
                sections.append([])
            }
            sections[sections.count - 1].append(line)
        }

        return sections
            .map { $0.joined(separator: "\n") }
            .filter { !$0.allSatisfy(\.isWhitespace) }
    }

    private static func isHeading(_ line: Substring) -> Bool {
        line.prefixMatch(of: /\ {0,3}#{1,6}(?:\s|$)/) != nil
    }
}
