import Testing

@testable import GlossAnswer

@Suite struct FoundationModelGeneratorTests {
    @Test func cutsOffWhatFollowsAStrayBrace() {
        #expect(FoundationModelGenerator.answerBeforeStrayBrace("Two methods. [S2], [S4]} ``` ```py ") == "Two methods. [S2], [S4]")
        #expect(FoundationModelGenerator.answerBeforeStrayBrace("It does.\"}") == "It does.")
    }

    @Test(arguments: ["", "Two methods [S1].", "Use {name} here.", "A set {1, 2}."])
    func leavesOrdinaryAnswersAlone(answer: String) {
        #expect(FoundationModelGenerator.answerBeforeStrayBrace(answer) == nil)
    }
}
