import CoreGraphics
import CoreText
import Foundation
import GlossCore
import GlossIngest
import ImageIO
import PDFKit
import Synchronization
import Testing
import UniformTypeIdentifiers

struct TextExtractorTests {
    private let extractor = TextExtractor()

    @Test func readsEmbeddedPDFText() async throws {
        let url = try Fixture.pdf(pages: [
            .text("Coupling measures how modules depend on each other."),
            .text("Cohesion measures how focused a module is."),
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .pdf)

        #expect(pages.map(\.number) == [1, 2])
        #expect(pages.allSatisfy { !$0.isOCR })
        #expect(pages[0].text.contains("Coupling measures"))
        #expect(pages[1].text.contains("Cohesion measures"))
    }

    @Test func removesSpacesInsideKernedWords() async throws {
        let url = try Fixture.pdf(pages: [.kerned("T able of contents for week five")])
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(PDFDocument(url: url)?.page(at: 0)?.string?.contains("T able") == true)

        let pages = try await extractor.extractPages(from: url, kind: .pdf)

        #expect(pages[0].text.contains("Table of contents for week five"))
    }

    @Test(arguments: [0, 90, 180, 270])
    func recognizesScannedPages(rotation: Int) async throws {
        let url = try Fixture.pdf(pages: [.scan("Public key encryption")], rotation: rotation)
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .pdf)

        #expect(pages.count == 1)
        #expect(pages[0].isOCR)
        #expect(pages[0].text.contains("Public key encryption"))
    }

    @Test func blankPagesKeepTheirPlace() async throws {
        let url = try Fixture.pdf(pages: [
            .text("The first page has plenty of text."),
            .text(""),
            .text("The third page has plenty of text."),
        ])
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .pdf)

        #expect(pages.map(\.number) == [1, 2, 3])
        #expect(pages[1].text.isEmpty)
        #expect(pages[2].text.contains("third page"))
    }

    @Test func recognizesSidewaysPhotos() async throws {
        let url = try Fixture.sidewaysPhoto(of: "Signature schemes")
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .image)

        #expect(pages.count == 1)
        #expect(pages[0].isOCR)
        #expect(pages[0].text.contains("Signature schemes"))
    }

    @Test func splitsMarkdownAtHeadings() async throws {
        let url = try Fixture.file("""
            Intro
            # Week 1
            Notes
            ```
            # not a heading
            ```
            ## Reading
            #hashtag
            """)
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .markdown)

        #expect(pages.map(\.text) == [
            "Intro",
            "# Week 1\nNotes\n```\n# not a heading\n```",
            "## Reading\n#hashtag",
        ])
        #expect(pages.map(\.number) == [1, 2, 3])
    }

    @Test func readsTextThatIsNotUTF8() async throws {
        let url = try Fixture.file("Théorème de Poincaré, énoncé général", encoding: .isoLatin1)
        defer { try? FileManager.default.removeItem(at: url) }

        let pages = try await extractor.extractPages(from: url, kind: .text)

        #expect(pages.map(\.text) == ["Théorème de Poincaré, énoncé général"])
    }

    @Test func reportsEachPageAsItIsRead() async throws {
        let url = try Fixture.pdf(pages: [
            .text("The first page has plenty of text."),
            .text("The second page has plenty of text."),
        ])
        defer { try? FileManager.default.removeItem(at: url) }
        let updates = Mutex<[[Int]]>([])

        _ = try await extractor.extractPages(from: url, kind: .pdf) { page, total in
            updates.withLock { $0.append([page.number, total]) }
        }

        #expect(updates.withLock { $0 } == [[1, 2], [2, 2]])
    }

    @Test func reusesFinishedPages() async throws {
        let url = try Fixture.pdf(pages: [
            .text("The first page has plenty of text."),
            .text("The second page has plenty of text."),
        ])
        defer { try? FileManager.default.removeItem(at: url) }
        let finished = ExtractedPage(number: 1, text: "Read earlier", isOCR: true)
        let readPages = Mutex<[Int]>([])

        let pages = try await extractor.extractPages(from: url, kind: .pdf, finishedPages: [finished]) { page, _ in
            readPages.withLock { $0.append(page.number) }
        }

        #expect(pages.first == finished)
        #expect(pages.count == 2)
        #expect(readPages.withLock { $0 } == [2])
    }

    @Test(arguments: [Document.Kind.pdf, .image])
    func rejectsFilesItCannotRead(kind: Document.Kind) async throws {
        let url = try Fixture.file("not really a \(kind.rawValue)")
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: ExtractionError.unreadable) {
            try await extractor.extractPages(from: url, kind: kind)
        }
    }

    @Test func rejectsPasswordProtectedPDFs() async throws {
        let url = try Fixture.pdf(pages: [.text("Secret")], password: "letmein")
        defer { try? FileManager.default.removeItem(at: url) }

        await #expect(throws: ExtractionError.passwordProtected) {
            try await extractor.extractPages(from: url, kind: .pdf)
        }
    }
}

private enum Fixture {
    enum PageContent {
        case text(String)
        /// Draws the first space in the text with no visible width.
        case kerned(String)
        case scan(String)
    }

    static func pdf(
        pages: [PageContent],
        rotation: Int = 0,
        password: String? = nil
    ) throws -> URL {
        let url = temporaryURL()
        var box = CGRect(x: 0, y: 0, width: 612, height: 792)
        let options = password.map {
            [kCGPDFContextUserPassword: $0, kCGPDFContextOwnerPassword: $0] as CFDictionary
        }
        let context = try #require(CGContext(url as CFURL, mediaBox: &box, options))
        for page in pages {
            context.beginPDFPage(nil)
            switch page {
            case .text(let text):
                draw(text, in: context, at: CGPoint(x: 72, y: 700), size: 14)
            case .kerned(let text):
                draw(text, in: context, at: CGPoint(x: 72, y: 700), size: 14, hidesFirstSpace: true)
            case .scan(let text):
                // Turned against the page rotation, so it reads upright once
                // the rotation is applied.
                let image = try #require(bitmap(of: text, width: 1000, height: 1000))
                context.translateBy(x: 306, y: 396)
                context.rotate(by: CGFloat(rotation) * .pi / 180)
                context.draw(image, in: CGRect(x: -250, y: -250, width: 500, height: 500))
            }
            context.endPDFPage()
        }
        context.closePDF()

        if rotation != 0 {
            let document = try #require(PDFDocument(url: url))
            document.page(at: 0)?.rotation = rotation
            #expect(document.write(to: url))
        }
        return url
    }

    /// A photo stored on its side with an EXIF orientation that rights it.
    static func sidewaysPhoto(of text: String) throws -> URL {
        let upright = try #require(bitmap(of: text, width: 1200, height: 600))
        let context = try #require(bitmapContext(width: 600, height: 1200))
        context.translateBy(x: 600, y: 0)
        context.rotate(by: .pi / 2)
        context.draw(upright, in: CGRect(x: 0, y: 0, width: 1200, height: 600))
        let sideways = try #require(context.makeImage())

        let url = temporaryURL()
        let destination = try #require(
            CGImageDestinationCreateWithURL(url as CFURL, UTType.jpeg.identifier as CFString, 1, nil)
        )
        let orientation = CGImagePropertyOrientation.right.rawValue
        CGImageDestinationAddImage(
            destination,
            sideways,
            [kCGImagePropertyOrientation: orientation] as CFDictionary
        )
        #expect(CGImageDestinationFinalize(destination))
        return url
    }

    static func file(_ contents: String, encoding: String.Encoding = .utf8) throws -> URL {
        let url = temporaryURL()
        try contents.write(to: url, atomically: true, encoding: encoding)
        return url
    }

    private static func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory.appending(path: "gloss-\(UUID().uuidString)")
    }

    private static func bitmapContext(width: Int, height: Int) -> CGContext? {
        let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        )
        context?.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context?.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return context
    }

    private static func bitmap(of text: String, width: Int, height: Int) -> CGImage? {
        guard let context = bitmapContext(width: width, height: height) else { return nil }
        draw(text, in: context, at: CGPoint(x: 60, y: height / 2), size: 72)
        return context.makeImage()
    }

    private static func draw(
        _ text: String,
        in context: CGContext,
        at point: CGPoint,
        size: CGFloat,
        hidesFirstSpace: Bool = false
    ) {
        let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
        let string = NSMutableAttributedString(
            string: text,
            attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
        )
        if hidesFirstSpace {
            let spaceWidth = CTLineGetTypographicBounds(
                CTLineCreateWithAttributedString(
                    NSAttributedString(
                        string: " ",
                        attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font]
                    )
                ), nil, nil, nil
            )
            string.addAttribute(
                NSAttributedString.Key(kCTKernAttributeName as String),
                value: -spaceWidth,
                range: (text as NSString).range(of: " ")
            )
        }
        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.textPosition = point
        CTLineDraw(CTLineCreateWithAttributedString(string), context)
    }
}
