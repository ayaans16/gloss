import GlossAnswer
import Testing

@Test func promptBuilderCanBeSharedAcrossTasks() async {
    let builder = PromptBuilder()

    await Task.detached { _ = builder }.value
}
