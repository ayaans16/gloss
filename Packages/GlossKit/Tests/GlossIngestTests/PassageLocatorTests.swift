import Testing

@testable import GlossIngest

@Suite struct PassageLocatorTests {
    func located(_ passage: String, in text: String) -> String? {
        PassageLocator.range(of: passage, in: text).map { String(text[$0]) }
    }

    @Test func findsAnExactPassage() {
        #expect(located("loose coupling", in: "Aim for loose coupling between modules.") == "loose coupling")
    }

    @Test func ignoresWhitespaceAndLineBreaks() {
        let text = "Coupling measures how much\none module   depends on another."
        #expect(located("how much one module depends", in: text) == "how much\none module   depends")
    }

    @Test func ignoresHyphensRejoinedDuringCleanup() {
        let text = "Cohesion is a mea-\nsure of how related things are."
        #expect(located("a measure of how", in: text) == "a mea-\nsure of how")
    }

    @Test func ignoresKerningSpacesAndCase() {
        #expect(located("Table 3", in: "See T able 3 below.") == "T able 3")
        #expect(located("CHAPTER ONE", in: "chapter one") == "chapter one")
    }

    @Test func coversAPassageWhoseMiddleWasReadDifferently() {
        let start = "Verifiers SHALL store passwords in a form that is resistant to offline attacks."
        let end = "Both the salt value and the resulting hash SHALL be stored for each password."
        let passage = start + " The salt SHALL be at least 32 bits in length. " + end
        let text = "Intro. " + start + " Verifiers MAY allow for mistyping. The salt SHALL be at least 32 bits. " + end + " Outro."

        // Matches end at the last letter or digit, so the full stop is left out.
        let expected = start + " Verifiers MAY allow for mistyping. The salt SHALL be at least 32 bits. " + end.dropLast()
        #expect(located(passage, in: text) == expected)
    }

    @Test func returnsNilWhenThePassageIsntThere() {
        #expect(located("ethanol", in: "Coupling and cohesion.") == nil)
        #expect(located("", in: "Coupling.") == nil)
        #expect(located("...", in: "Coupling.") == nil)
        #expect(located("Coupling", in: "") == nil)
    }

    @Test func doesNotStretchAcrossFarApartAnchors() {
        let head = String(repeating: "alpha ", count: 10)
        let tail = String(repeating: "omega ", count: 10)
        let passage = head + "middle " + tail
        let text = head + String(repeating: "filler text ", count: 200) + tail
        #expect(located(passage, in: text) == nil)
    }
}
