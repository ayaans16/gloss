import PDFKit

/// Finds where a cleaned passage sits in the text it was cleaned from.
///
/// Cleanup collapses whitespace, rejoins hyphenated words and removes kerning
/// spaces, so the passage rarely appears verbatim. Comparing only letters and
/// digits makes those differences disappear.
public enum PassageLocator {
    /// Characters compared at each end when the whole passage doesn't match.
    static let anchorLength = 40

    /// The range of `text` holding `passage`, or nil if it can't be found.
    public static func range(of passage: String, in text: String) -> Range<String.Index>? {
        let (needle, _) = fold(passage)
        let (haystack, indices) = fold(text)
        guard !needle.isEmpty else { return nil }

        if let match = haystack.firstRange(of: needle) {
            return span(match.lowerBound, match.upperBound - 1, indices, in: text)
        }

        // Extraction differences in the middle of the passage, such as a line
        // read out of order, still leave its first and last words in place.
        guard needle.count > anchorLength * 2,
              let start = haystack.firstRange(of: needle.prefix(anchorLength)),
              let end = haystack[start.upperBound...].firstRange(of: needle.suffix(anchorLength)),
              end.upperBound - start.lowerBound <= needle.count * 3 / 2
        else { return nil }
        return span(start.lowerBound, end.upperBound - 1, indices, in: text)
    }

    /// Lowercased letters and digits, each with the index of the character it
    /// came from.
    private static func fold(_ text: String) -> ([Character], [String.Index]) {
        var characters: [Character] = []
        var indices: [String.Index] = []
        for index in text.indices where text[index].isLetter || text[index].isNumber {
            for character in text[index].lowercased() {
                characters.append(character)
                indices.append(index)
            }
        }
        return (characters, indices)
    }

    private static func span(
        _ first: Int,
        _ last: Int,
        _ indices: [String.Index],
        in text: String
    ) -> Range<String.Index> {
        indices[first]..<text.index(after: indices[last])
    }
}

extension PDFPage {
    /// The part of the page that holds `passage`, for highlighting. Nil when
    /// the page has no text layer, as with scans, or the passage isn't found.
    public func selection(matching passage: String) -> PDFSelection? {
        guard let string, let range = PassageLocator.range(of: passage, in: string) else { return nil }
        return selection(for: NSRange(range, in: string))
    }
}
