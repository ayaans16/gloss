import GlossCore
import Testing

@testable import GlossAnswer

@Suite struct CitationValidatorTests {
    let sources = (1...3).map { PromptSource(label: "S\($0)", passage: passage("Passage \($0)", page: $0)) }

    func validate(_ text: String, _ citations: [String] = [], isPartial: Bool = false) -> CitedAnswer {
        CitationValidator().validate(
            GlossAnswer(answer: text, citations: citations, notFound: false),
            sources: sources,
            isPartial: isPartial
        )
    }

    /// The answer as the screen shows it.
    func shown(_ answer: CitedAnswer) -> String {
        answer.segments.map { segment in
            switch segment {
            case .text(let text): text
            case .citation(let number): "[\(number)]"
            }
        }
        .joined()
    }

    @Test func numbersCitationsInTheOrderTheyAppear() {
        let answer = validate("Coupling is bad [S3]. Cohesion is good [S1], as is testing [S3].")
        #expect(shown(answer) == "Coupling is bad [1]. Cohesion is good [2], as is testing [1].")
        #expect(answer.sources.map(\.chunk.pageNumber) == [3, 1])
    }

    @Test func citationsPointToTheSourcesPageAndOffsets() throws {
        let citation = try #require(validate("Yes [S2].").citations.first)
        let chunk = sources[1].passage.chunk
        #expect(citation == Citation(chunk: chunk))
        #expect(citation.pageNumber == 2)
    }

    @Test(arguments: ["Yes [S9].", "Yes [S9, S0].", "Yes (S12).", "Yes [12].", "Yes [3, 4]."])
    func removesLabelsThatWereNeverSent(text: String) {
        let answer = validate(text, ["S9", "nonsense", ""])
        #expect(shown(answer) == "Yes.")
        #expect(answer.sources.isEmpty)
    }

    @Test(arguments: ["Yes [S1, S2].", "Yes [S1][S2].", "Yes [S1], [S2].", "Yes [S1], [S9]; [S2].", "Yes (s1; S2).", "Yes [S1 and S2].", "Yes [S1, S9, S2]."])
    func readsSeveralLabelsTogether(text: String) {
        #expect(shown(validate(text)) == "Yes [1][2].")
    }

    @Test func dropsRepeatsSideBySide() {
        #expect(shown(validate("Yes [S1][S1].")) == "Yes [1].")
    }

    @Test func addsSourcesThatAreOnlyInTheList() {
        let answer = validate("Yes [S2].", ["S2", "[s3]", "S7"])
        #expect(answer.sources.map(\.chunk.pageNumber) == [2, 3])
    }

    @Test func leavesOrdinaryBracketsAlone() {
        #expect(shown(validate("Use ASCII [RFC20] (see Section 3).")) == "Use ASCII [RFC20] (see Section 3).")
    }

    @Test(arguments: ["Yes [", "Yes [S", "Yes [S1", "Yes [S1, ", "Yes [1"])
    func holdsBackAHalfWrittenLabel(text: String) {
        #expect(shown(validate(text, isPartial: true)) == "Yes")
    }

    @Test func plainTextHasNoCitations() {
        #expect(validate("Coupling is bad [S3]. Cohesion is good [S1].").plainText == "Coupling is bad. Cohesion is good.")
        #expect(validate("").plainText.isEmpty)
    }
}
