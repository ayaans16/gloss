import Testing

@testable import GlossRetrieve

@Suite struct KeywordQueryTests {
    @Test(arguments: [
        ("What are the three types of coupling covered in week 5?", "three types coupling covered week 5"),
        ("What is the boiling point of ethanol?", "boiling point ethanol"),
        ("Why should modules have low coupling?", "modules low coupling"),
        ("Can I import HEIC photos?", "import HEIC photos"),
    ])
    func keepsWordsThatCarryTheTopic(question: String, keywords: String) {
        #expect(KeywordQuery.keywords(in: question) == keywords)
    }

    @Test func keepsCourseCodes() {
        #expect(KeywordQuery.keywords(in: "When is the CIS3700 project due?") == "CIS3700 project due")
    }

    @Test func cutsContractions() {
        #expect(KeywordQuery.keywords(in: "Why doesn't the module's test pass?") == "module test pass")
    }

    @Test(arguments: ["What's it about?", "Who is it?", "", "?!"])
    func questionsOfOnlyCommonWordsHaveNoKeywords(question: String) {
        #expect(KeywordQuery.keywords(in: question).isEmpty)
    }

    @Test func listsEachWordOnce() {
        #expect(KeywordQuery.keywords(in: "Coupling, coupling and cohesion") == "Coupling cohesion")
    }
}
