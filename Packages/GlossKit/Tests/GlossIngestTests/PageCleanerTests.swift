import GlossIngest
import Testing

struct PageCleanerTests {
    private func clean(_ texts: String...) -> [String] {
        let pages = texts.enumerated().map { index, text in
            ExtractedPage(number: index + 1, text: text, isOCR: false)
        }
        return PageCleaner().clean(pages, removingHeadersAndFooters: true).map(\.text)
    }

    @Test func keepsNumberedHeadingsInNotes() {
        let sections = (1...4).map {
            ExtractedPage(number: $0, text: "# Week \($0)\nNotes", isOCR: false)
        }

        #expect(PageCleaner().clean(sections, removingHeadersAndFooters: false) == sections)
    }

    @Test(arguments: [
        ("too   many\t spaces ", "too many spaces"),
        ("one\r\ntwo", "one two"),
        ("First point\nSecond point", "First point\nSecond point"),
        ("First paragraph.\n\n\n\nSecond paragraph.", "First paragraph.\n\nSecond paragraph."),
        ("open to\nattack", "open to attack"),
        ("nul\u{0} byte", "nul byte"),
        ("\n\n", ""),
    ])
    func whitespace(input: String, expected: String) {
        #expect(clean(input) == [expected])
    }

    @Test(arguments: [
        ("public key encryp-\ntion", "public key encryption"),
        ("public key encryp\u{AD}\ntion", "public key encryption"),
        ("en\u{AD}cryption", "encryption"),
        ("a man-in-\nthe-middle attack", "a man-in-the-middle attack"),
        ("plain Diffie-\nHellman", "plain Diffie-Hellman"),
        ("Options:\n- first\n- second", "Options:\n- first\n- second"),
    ])
    func hyphenation(input: String, expected: String) {
        #expect(clean(input) == [expected])
    }

    @Test func shortLinesAreNotJoinedToTheNextOne() {
        let text = """
            Jump to the most relevant passages when you would rather read than get a
            summary.
            v1 requirements
            """

        #expect(clean(text) == ["""
            Jump to the most relevant passages when you would rather read than get a summary.
            v1 requirements
            """])
    }

    @Test func dropsHeadersOfAnyHeight() {
        let bodies = ["Coupling is dependence.", "Cohesion is focus.", "Modules hide decisions.", "Tests find faults."]
        let pages = bodies.enumerated().map { index, body in
            ExtractedPage(
                number: index + 1,
                text: "NIST SP 800-63B-4\nJuly 2025\nDigital Identity Guidelines\nAuthentication\n\n\(body)\n\(index + 1)",
                isOCR: false
            )
        }

        #expect(PageCleaner().clean(pages, removingHeadersAndFooters: true).map(\.text) == bodies)
    }

    @Test func dropsRepeatedHeadersAndPageNumbers() {
        let cleaned = clean(
            "CIS3760 Week 5\nCoupling\nHow modules depend on each other.\nPage 1 of 4",
            "CIS3760 Week 5\nCohesion\nHow focused a module is.\nPage 2 of 4",
            "CIS3760 Week 5\nRefactoring\nChanging structure only.\nPage 3 of 4",
            "Questions?"
        )

        #expect(cleaned == [
            "Coupling\nHow modules depend on each other.",
            "Cohesion\nHow focused a module is.",
            "Refactoring\nChanging structure only.",
            "Questions?",
        ])
    }

    @Test func keepsLinesRepeatedOnHalfThePagesOrFewer() {
        let texts = ["Agenda\nIntro", "Agenda\nDemo", "Results\nTable", "Summary\nEnd"]

        #expect(clean(texts[0], texts[1], texts[2], texts[3]) == texts)
    }

    @Test func keepsRepeatedLinesInTheBody() {
        let texts = ["A", "B", "C"].map { "Title \($0)\nIntro \($0)\nProof.\nNotes \($0)\nEnd \($0)" }

        #expect(clean(texts[0], texts[1], texts[2]) == texts)
    }

    @Test func keepsNumbersThatDoNotFollowThePageNumber() {
        let texts = ["Latency was 180 ms", "Latency was 95 ms", "Latency was 240 ms"]

        #expect(clean(texts[0], texts[1], texts[2]) == texts)
    }

    @Test func keepsMatchingLinesInVeryShortDocuments() {
        #expect(clean("Same", "Same") == ["Same", "Same"])
    }
}
