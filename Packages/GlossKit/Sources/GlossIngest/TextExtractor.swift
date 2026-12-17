import Foundation
import GlossCore
import PDFKit

public struct TextExtractor: Sendable {
    /// Called after each page is read, before moving on to the next.
    public typealias PageHandler = @Sendable (_ page: ExtractedPage, _ totalPages: Int) async throws -> Void

    /// Pages with less embedded text than this are treated as scans.
    private static let minimumEmbeddedCharacters = 20

    private let ocr: OCRService

    public init(ocr: OCRService = OCRService()) {
        self.ocr = ocr
    }

    /// Returns every page of the file. PDF pages that are already in
    /// `finishedPages` are reused instead of being read again.
    public func extractPages(
        from url: URL,
        kind: Document.Kind,
        finishedPages: [ExtractedPage] = [],
        onPage: PageHandler? = nil
    ) async throws -> [ExtractedPage] {
        if kind == .pdf {
            return try await extractPDF(at: url, finishedPages: finishedPages, onPage: onPage)
        }

        let pages = kind == .image ? [try await extractImage(at: url)] : try extractText(at: url)
        for page in pages {
            try await onPage?(page, pages.count)
        }
        return pages
    }

    private func extractPDF(
        at url: URL,
        finishedPages: [ExtractedPage],
        onPage: PageHandler?
    ) async throws -> [ExtractedPage] {
        guard let document = PDFDocument(url: url) else { throw ExtractionError.unreadable }
        guard !document.isLocked else { throw ExtractionError.passwordProtected }

        let finished = Dictionary(finishedPages.map { ($0.number, $0) }) { first, _ in first }
        var pages: [ExtractedPage] = []
        pages.reserveCapacity(document.pageCount)
        for index in 0..<document.pageCount {
            if let page = finished[index + 1] {
                pages.append(page)
                continue
            }
            try Task.checkCancellation()
            let page = try await extractPage(at: index, of: document)
            pages.append(page)
            try await onPage?(page, document.pageCount)
        }
        return pages
    }

    private func extractPage(at index: Int, of document: PDFDocument) async throws -> ExtractedPage {
        let (embeddedText, image) = autoreleasepool { () -> (String, CGImage?) in
            guard let page = document.page(at: index) else { return ("", nil) }
            let text = page.textWithoutKerningSpaces
            return hasEnoughText(text) ? (text, nil) : (text, PageRenderer.image(of: page))
        }

        if let image {
            let recognizedText = try await ocr.recognizeText(in: image)
            if !recognizedText.isEmpty {
                return ExtractedPage(number: index + 1, text: recognizedText, isOCR: true)
            }
        }
        return ExtractedPage(number: index + 1, text: embeddedText, isOCR: false)
    }

    private func extractImage(at url: URL) async throws -> ExtractedPage {
        guard let image = PageRenderer.image(at: url) else { throw ExtractionError.unreadable }
        return ExtractedPage(number: 1, text: try await ocr.recognizeText(in: image), isOCR: true)
    }

    private func extractText(at url: URL) throws -> [ExtractedPage] {
        HeadingSplitter.sections(of: try readText(at: url)).enumerated().map { index, section in
            ExtractedPage(number: index + 1, text: section, isOCR: false)
        }
    }

    private func readText(at url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if let text = String(data: data, encoding: .utf8) {
            return text
        }

        var converted: NSString?
        let encoding = NSString.stringEncoding(
            for: data,
            encodingOptions: nil,
            convertedString: &converted,
            usedLossyConversion: nil
        )
        guard encoding != 0, let converted else { throw ExtractionError.unreadable }
        return converted as String
    }

    private func hasEnoughText(_ text: String) -> Bool {
        text.lazy.filter { !$0.isWhitespace }.prefix(Self.minimumEmbeddedCharacters).count
            == Self.minimumEmbeddedCharacters
    }
}
