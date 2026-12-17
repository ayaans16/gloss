import GlossCore
import Testing

@Test func citationPointsBackToItsChunk() {
    let chunk = Chunk(
        id: ChunkID(),
        documentID: DocumentID(),
        pageID: PageID(),
        pageNumber: 14,
        ordinal: 3,
        text: "Plain Diffie-Hellman is open to a man-in-the-middle attack.",
        characterRange: 120..<179,
        tokenEstimate: 15
    )

    let citation = Citation(chunk: chunk)

    #expect(citation.chunkID == chunk.id)
    #expect(citation.documentID == chunk.documentID)
    #expect(citation.pageNumber == 14)
    #expect(citation.characterRange == 120..<179)
}
