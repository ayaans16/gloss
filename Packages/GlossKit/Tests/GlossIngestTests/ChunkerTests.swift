import GlossCore
import GlossIngest
import Testing

struct ChunkerTests {
    private func page(_ text: String, number: Int = 1, documentID: DocumentID = DocumentID()) -> Page {
        Page(id: PageID(), documentID: documentID, number: number, text: text, isOCR: false)
    }

    private func sentences(_ count: Int) -> String {
        (1...count)
            .map { "Sentence number \($0) explains one more small part of the lecture." }
            .joined(separator: " ")
    }

    @Test func shortPageBecomesOneChunk() {
        let page = page("Coupling measures how much modules depend on each other.", number: 12)

        let chunks = Chunker().chunks(for: [page])

        #expect(chunks.count == 1)
        #expect(chunks.first?.text == page.text)
        #expect(chunks.first?.pageNumber == 12)
        #expect(chunks.first?.pageID == page.id)
    }

    @Test(arguments: ["", " \n\n "])
    func blankPageHasNoChunks(text: String) {
        #expect(Chunker().chunks(for: [page(text)]).isEmpty)
    }

    @Test func chunksStayNearTargetAndUnderMax() {
        let chunks = Chunker().chunks(for: [page(sentences(100))])

        #expect(chunks.count > 3)
        #expect(chunks.allSatisfy { $0.tokenEstimate <= 350 })
        #expect(chunks.dropLast().allSatisfy { $0.tokenEstimate >= 250 })
    }

    @Test func offsetsPointAtTheChunkText() {
        let page = page("Poincaré 👩🏽‍🔬 wrote this.\n\n" + sentences(60))
        let characters = Array(page.text)

        let chunks = Chunker().chunks(for: [page])

        #expect(chunks.count > 1)
        for chunk in chunks {
            #expect(String(characters[chunk.characterRange]) == chunk.text)
        }
    }

    @Test func neighboursShareOneSentence() throws {
        let chunks = Chunker().chunks(for: [page(sentences(60))])

        for (previous, next) in zip(chunks, chunks.dropFirst()) {
            let overlap = next.characterRange.lowerBound..<previous.characterRange.upperBound
            let shared = previous.text.suffix(overlap.count)
            #expect(shared.hasPrefix("Sentence number"))
            #expect(shared.filter { $0 == "." }.count == 1)
        }
    }

    @Test func chunksNeverCrossPages() {
        let documentID = DocumentID()
        let pages = [
            page("First page.", number: 1, documentID: documentID),
            page("Second page.", number: 2, documentID: documentID),
        ]

        let chunks = Chunker().chunks(for: pages)

        #expect(chunks.map(\.text) == ["First page.", "Second page."])
        #expect(chunks.map(\.pageNumber) == [1, 2])
        #expect(chunks.map(\.ordinal) == [0, 1])
    }

    @Test(arguments: ["word ", "x"])
    func oversizedSentenceIsSplitWithoutLosingText(unit: String) {
        let page = page(String(repeating: unit, count: 4000))

        let chunks = Chunker().chunks(for: [page])

        #expect(chunks.allSatisfy { $0.tokenEstimate <= 350 })
        let covered = chunks.reduce(into: Set<Int>()) { $0.formUnion($1.characterRange) }
        let uncovered = page.text.enumerated().filter { !covered.contains($0.offset) }
        #expect(uncovered.allSatisfy { $0.element.isWhitespace })
    }

    @Test(arguments: [(1, 1), (5, 8), (20, 20), (150, 350)])
    func everySentenceIsCoveredAtAnySize(target: Int, max: Int) {
        let page = page(sentences(30))

        let chunks = Chunker(targetTokens: target, maxTokens: max).chunks(for: [page])

        let covered = chunks.reduce(into: Set<Int>()) { $0.formUnion($1.characterRange) }
        let uncovered = page.text.enumerated().filter { !covered.contains($0.offset) }
        #expect(uncovered.allSatisfy { $0.element.isWhitespace })
        #expect(chunks.allSatisfy { $0.tokenEstimate <= max })
    }
}
