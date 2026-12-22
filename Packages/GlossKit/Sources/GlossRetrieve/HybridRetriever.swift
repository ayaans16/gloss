import Foundation
import GlossCore
import GlossIndex

public protocol Retriever: Sendable {
    func retrieve(_ question: String, in scope: SearchScope) async throws -> RetrievalResult
}

/// Finds the passages that best match a question, combining vector search with
/// BM25 keyword search.
public struct HybridRetriever: Retriever {
    public struct Configuration: Hashable, Sendable {
        public enum Method: String, CaseIterable, Hashable, Sendable {
            /// Keyword matches in order, then vector matches to fill what's left.
            case keywordFirst = "keyword-first"
            /// Both lists merged with reciprocal rank fusion.
            case hybrid
            case vector
            case keyword
        }

        /// On the M4 eval, any weight given to vector ranks pushed better keyword
        /// matches out of the top five.
        public var method = Method.keywordFirst
        /// Passages kept after fusion.
        public var topK = 5
        /// Results taken from each of vector and keyword search before fusion.
        public var candidateCount = 20
        /// The k in 1 / (k + rank).
        public var fusionConstant = 60
        /// How much a keyword rank counts in fusion. A vector rank counts as 1.
        public var keywordWeight = 1.0
        /// A question with no keyword match counts as found only if some
        /// passage is at least this similar. On the M2 baseline nearly every
        /// question had a keyword match, so this rarely decides anything.
        public var similarityThreshold: Float = 0.8

        public init() {}
    }

    public var configuration: Configuration

    private let store: GlossStore
    private let vectors: VectorCache
    private let embedder: any Embedder

    public init(
        store: GlossStore,
        vectors: VectorCache,
        embedder: any Embedder,
        configuration: Configuration = Configuration()
    ) {
        self.store = store
        self.vectors = vectors
        self.embedder = embedder
        self.configuration = configuration
    }

    public func retrieve(_ question: String, in scope: SearchScope) async throws -> RetrievalResult {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return .empty }

        let method = configuration.method
        let vectorMatches = method == .keyword ? nil : try await vectorSearch(question, in: scope)
        let keywordMatches = method == .vector ? [] : try await store.keywordMatches(
            for: KeywordQuery.keywords(in: question),
            in: scope,
            limit: configuration.candidateCount
        )

        let vectorIDs = vectorMatches?.map(\.chunkID) ?? []
        let ranked = method == .keywordFirst
            ? RankFusion.concatenate([keywordMatches, vectorIDs])
            : RankFusion.fuse(
                [(vectorIDs, 1), (keywordMatches, configuration.keywordWeight)],
                k: configuration.fusionConstant
            )
        let fused = ranked.prefix(configuration.topK)
        let passages = try await store.passages(for: fused.map(\.chunkID))

        let scores = Dictionary(uniqueKeysWithValues: fused.map { ($0.chunkID, $0.score) })
        let similarities = Dictionary(uniqueKeysWithValues: (vectorMatches ?? []).map { ($0.chunkID, $0.similarity) })
        let vectorRanks = Dictionary(uniqueKeysWithValues: vectorIDs.enumerated().map { ($1, $0 + 1) })
        let keywordRanks = Dictionary(uniqueKeysWithValues: keywordMatches.enumerated().map { ($1, $0 + 1) })

        let bestSimilarity = vectorMatches?.first?.similarity
        let isSimilarEnough = bestSimilarity.map { $0 >= configuration.similarityThreshold } ?? false
        return RetrievalResult(
            passages: passages.map { passage in
                RetrievedPassage(
                    passage: passage,
                    score: scores[passage.id] ?? 0,
                    similarity: similarities[passage.id],
                    vectorRank: vectorRanks[passage.id],
                    keywordRank: keywordRanks[passage.id]
                )
            },
            isRelevant: isSimilarEnough || !keywordMatches.isEmpty,
            bestSimilarity: bestSimilarity,
            keywordMatchCount: keywordMatches.count,
            usedVectorSearch: vectorMatches != nil
        )
    }

    /// Nil if the question can't be embedded right now.
    private func vectorSearch(_ question: String, in scope: SearchScope) async throws -> [VectorCache.Match]? {
        let embedding: Embedding
        do {
            embedding = try await embedder.embed(question)
        } catch is EmbedderError {
            return nil
        }
        return try await vectors.nearest(to: embedding, in: scope, limit: configuration.candidateCount)
    }
}
