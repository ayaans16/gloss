import GlossCore

public struct RetrievedPassage: Identifiable, Hashable, Sendable {
    public let passage: Passage
    /// Reciprocal rank fusion score. Higher is better.
    public let score: Double
    /// Cosine similarity to the question, if vector search found this passage.
    public let similarity: Float?
    /// Position in the vector results, counting from 1.
    public let vectorRank: Int?
    /// Position in the keyword results, counting from 1.
    public let keywordRank: Int?

    public var id: ChunkID { passage.id }
}

public struct RetrievalResult: Hashable, Sendable {
    /// Best match first.
    public let passages: [RetrievedPassage]
    /// False if nothing cleared the relevance gate. The passages are then only
    /// the closest matches, not an answer.
    public let isRelevant: Bool
    /// The highest cosine similarity of any passage in scope.
    public let bestSimilarity: Float?
    /// Chunks the keyword search matched, up to the candidate count.
    public let keywordMatchCount: Int
    /// False if the question couldn't be embedded, so only keyword search ran.
    public let usedVectorSearch: Bool

    public static let empty = RetrievalResult(
        passages: [],
        isRelevant: false,
        bestSimilarity: nil,
        keywordMatchCount: 0,
        usedVectorSearch: false
    )
}
