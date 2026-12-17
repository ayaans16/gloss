import GlossRetrieve
import Testing

@Test func retrieverKeepsFivePassagesByDefault() {
    #expect(HybridRetriever().topK == 5)
}
