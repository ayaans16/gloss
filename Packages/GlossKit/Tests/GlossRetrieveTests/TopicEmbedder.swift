import GlossCore

/// Embeds text as how often it mentions each topic word, so similarity follows
/// the topics two texts share.
struct TopicEmbedder: Embedder {
    static let model = EmbeddingModel(id: "topics", revision: 1)
    static let topics = ["coupling", "cohesion", "sort", "deadline", "ethanol"]

    var isAvailable = true

    var models: Set<EmbeddingModel> { [Self.model] }

    func embed(_ text: String) async throws -> Embedding {
        guard isAvailable else { throw EmbedderError.modelUnavailable }
        let text = text.lowercased()
        let counts = Self.topics.map { Float(text.components(separatedBy: $0).count - 1) }
        // Keeps text with no topic words from being a zero vector.
        return Embedding(model: Self.model, vector: counts + [0.1])
    }
}
