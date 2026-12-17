import GlossCore
import GlossEmbed
import Testing

@Test(arguments: ["", " \n\t "])
func blankTextIsRejected(text: String) async {
    await #expect(throws: EmbedderError.emptyText) {
        try await NLContextualEmbedder().embed(text)
    }
}

@Test func modelsAreTheSameForEveryEmbedder() {
    let models = NLContextualEmbedder().models

    #expect(!models.isEmpty)
    #expect(NLContextualEmbedder().models == models)
}
