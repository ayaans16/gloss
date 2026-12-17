import PDFKit

extension PDFPage {
    /// The page's embedded text, without the spaces PDFKit adds inside kerned
    /// words, as in "T able" for "Table".
    var textWithoutKerningSpaces: String {
        guard let string else { return "" }

        var result = ""
        result.reserveCapacity(string.count)
        for index in string.indices {
            if string[index] == " ", isKerningSpace(at: index, in: string) { continue }
            result.append(string[index])
        }
        return result
    }

    /// A real space leaves a visible gap between its neighbours. Kerning spaces
    /// have almost none.
    private func isKerningSpace(at index: String.Index, in string: String) -> Bool {
        let next = string.index(after: index)
        guard index > string.startIndex, next < string.endIndex else { return false }
        let previous = string.index(before: index)
        guard !string[previous].isWhitespace, !string[next].isWhitespace,
              let before = bounds(of: previous, in: string),
              let after = bounds(of: next, in: string)
        else { return false }

        let height = max(before.height, after.height)
        let isSameLine = abs(before.midY - after.midY) < min(before.height, after.height) / 2
        return isSameLine && abs(after.minX - before.maxX) < height * 0.1
    }

    private func bounds(of index: String.Index, in string: String) -> CGRect? {
        let range = NSRange(index...index, in: string)
        guard let bounds = selection(for: range)?.bounds(for: self), !bounds.isEmpty else { return nil }
        return bounds
    }
}
