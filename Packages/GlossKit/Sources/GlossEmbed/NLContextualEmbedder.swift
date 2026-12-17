import GlossCore
import NaturalLanguage

public actor NLContextualEmbedder: Embedder {
    /// One language for each model Apple ships. Each model also covers the
    /// other languages that share its script.
    private static let representativeLanguages: [NLLanguage] = [
        .english, .russian, .japanese, .arabic, .hindi, .thai,
    ]

    public nonisolated let models: Set<EmbeddingModel>

    private let embeddings: [NLLanguage: NLContextualEmbedding]
    private var loadedModels: Set<String> = []

    public init() {
        var embeddings: [NLLanguage: NLContextualEmbedding] = [:]
        for representative in Self.representativeLanguages {
            guard let embedding = NLContextualEmbedding(language: representative) else { continue }
            for language in embedding.languages {
                embeddings[language] = embedding
            }
        }
        self.embeddings = embeddings
        models = Set(embeddings.values.map(\.model))
    }

    /// Text past the model's maximum sequence length is ignored.
    public func embed(_ text: String) async throws -> Embedding {
        guard !text.allSatisfy(\.isWhitespace) else { throw EmbedderError.emptyText }

        let language = NLLanguageRecognizer.dominantLanguage(for: text)
        guard let embedding = embedding(for: language) else { throw EmbedderError.modelUnavailable }
        try await load(embedding)

        let result = try embedding.embeddingResult(for: text, language: nil)
        var pool = VectorPool(dimension: embedding.dimension)
        result.enumerateTokenVectors(in: text.startIndex..<text.endIndex) { vector, _ in
            pool.add(vector)
            return true
        }
        guard let vector = pool.normalizedMean else { throw EmbedderError.emptyText }
        return Embedding(model: embedding.model, vector: vector)
    }

    /// Falls back to the Latin-script model, which is better than leaving the
    /// text without a vector.
    private func embedding(for language: NLLanguage?) -> NLContextualEmbedding? {
        language.flatMap { embeddings[$0] } ?? embeddings[.english]
    }

    private func load(_ embedding: NLContextualEmbedding) async throws {
        guard !loadedModels.contains(embedding.modelIdentifier) else { return }

        if !embedding.hasAvailableAssets {
            let result = try? await embedding.requestAssets()
            try Task.checkCancellation()
            guard result == .available else { throw EmbedderError.modelUnavailable }
        }
        do {
            try embedding.load()
        } catch {
            throw EmbedderError.modelUnavailable
        }
        loadedModels.insert(embedding.modelIdentifier)
    }
}

private extension NLContextualEmbedding {
    var model: EmbeddingModel {
        EmbeddingModel(id: modelIdentifier, revision: revision)
    }
}
