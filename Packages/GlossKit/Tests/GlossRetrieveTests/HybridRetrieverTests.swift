import GlossCore
import GlossIndex
import GlossRetrieve
import Testing

@Suite struct HybridRetrieverTests {
    let fixture: RetrievalFixture

    init() async throws {
        fixture = try RetrievalFixture()
        try await fixture.addDocument(named: "Design.txt", pages: [
            "Coupling measures how much one module depends on another.",
            "Cohesion measures how closely the parts of one module belong together.",
            "The CIS3760 term project deadline is in week 12.",
        ])
        try await fixture.addDocument(named: "Algorithms.txt", pages: [
            "Merge sort splits the list in half, sorts each half and merges them.",
        ])
    }

    @Test func keywordMatchesComeBeforeVectorMatches() async throws {
        // By meaning, this is closest to the page on sorting.
        let result = try await fixture.retriever().retrieve("sorting CIS3760", in: .allDocuments)

        #expect(result.sources.prefix(2) == ["Design.txt p3", "Algorithms.txt p1"])
        #expect(result.passages.first?.vectorRank != 1)
    }

    @Test func defaultsFollowThePipelineDesign() {
        let configuration = HybridRetriever.Configuration()
        #expect(configuration.method == .keywordFirst)
        #expect(configuration.topK == 5)
        #expect(configuration.candidateCount == 20)
        #expect(configuration.fusionConstant == 60)
    }

    @Test func passageFoundByMeaningAndKeywordComesFirst() async throws {
        let result = try await fixture.retriever().retrieve("What does coupling measure?", in: .allDocuments)

        #expect(result.isRelevant)
        #expect(result.usedVectorSearch)
        let first = try #require(result.passages.first)
        #expect(result.sources.first == "Design.txt p1")
        #expect(first.vectorRank == 1)
        #expect(first.keywordRank == 1)
        #expect(try #require(first.similarity) > 0.99)
        #expect(result.bestSimilarity == first.similarity)
    }

    @Test func keywordMatchCountsAsFoundEvenWithLowSimilarity() async throws {
        let result = try await fixture.retriever().retrieve("Which course is CIS3760?", in: .allDocuments)

        #expect(result.isRelevant)
        #expect(result.keywordMatchCount == 1)
        #expect(try #require(result.bestSimilarity) < 0.8)
        #expect(result.sources.first == "Design.txt p3")
        #expect(result.passages.first?.keywordRank == 1)
    }

    @Test func questionWithNoMatchIsNotFoundButStillGetsTheClosestPassages() async throws {
        let result = try await fixture.retriever().retrieve("What is the boiling point of water?", in: .allDocuments)

        #expect(!result.isRelevant)
        #expect(result.keywordMatchCount == 0)
        #expect(result.passages.count == 4)
        #expect(result.passages.allSatisfy { $0.keywordRank == nil })
    }

    @Test func similarityAboveTheThresholdCountsAsFoundWithoutKeywords() async throws {
        // The page says "sort" and "sorts", never "sorting", so only the
        // vector side can find it.
        let result = try await fixture.retriever().retrieve("Explain sorting.", in: .allDocuments)
        #expect(result.isRelevant)
        #expect(result.sources.first == "Algorithms.txt p1")
    }

    @Test func keepsTopK() async throws {
        let retriever = fixture.retriever { $0.topK = 2 }
        let result = try await retriever.retrieve("module", in: .allDocuments)
        #expect(result.passages.count == 2)
    }

    @Test func searchesOnlyTheCollectionInScope() async throws {
        let course = try await fixture.store.addCollection(named: "CIS2750")
        try await fixture.addDocument(named: "Notes.txt", pages: ["Bubble sorting compares neighbours."], in: course.id)

        let result = try await fixture.retriever().retrieve("sorting", in: .collection(course.id))

        #expect(result.sources == ["Notes.txt p1"])
    }

    @Test func fallsBackToKeywordsWhenTheModelIsUnavailable() async throws {
        let retriever = fixture.retriever(embedder: TopicEmbedder(isAvailable: false))

        let found = try await retriever.retrieve("What does coupling measure?", in: .allDocuments)
        #expect(!found.usedVectorSearch)
        #expect(found.bestSimilarity == nil)
        #expect(found.isRelevant)
        #expect(found.sources.first == "Design.txt p1")

        let missing = try await retriever.retrieve("Explain sorting.", in: .allDocuments)
        #expect(!missing.isRelevant)
        #expect(missing.passages.isEmpty)
    }

    @Test func vectorMethodIgnoresKeywords() async throws {
        let retriever = fixture.retriever { $0.method = .vector }
        let result = try await retriever.retrieve("Which course is CIS3760?", in: .allDocuments)

        #expect(!result.isRelevant)
        #expect(result.passages.allSatisfy { $0.keywordRank == nil })
    }

    @Test func keywordMethodIgnoresVectors() async throws {
        let retriever = fixture.retriever { $0.method = .keyword }
        let result = try await retriever.retrieve("Explain sorting.", in: .allDocuments)

        #expect(!result.usedVectorSearch)
        #expect(!result.isRelevant)
        #expect(result.passages.isEmpty)
    }

    @Test func blankQuestionFindsNothing() async throws {
        #expect(try await fixture.retriever().retrieve("  \n", in: .allDocuments) == .empty)
    }

    @Test func seesDocumentsAddedAndDeletedAfterTheFirstSearch() async throws {
        let retriever = fixture.retriever()
        #expect(try await retriever.retrieve("ethanol", in: .allDocuments).isRelevant == false)

        let chemistry = try await fixture.addDocument(named: "Chemistry.txt", pages: ["Ethanol boils at 78 degrees."])
        #expect(try await retriever.retrieve("ethanol", in: .allDocuments).sources.first == "Chemistry.txt p1")

        try await fixture.store.deleteDocument(chemistry.id)
        let result = try await retriever.retrieve("ethanol", in: .allDocuments)
        #expect(!result.sources.contains("Chemistry.txt p1"))
    }
}
