public struct EmbeddingModel: Hashable, Codable, Sendable {
    public let id: String
    public let revision: Int

    public init(id: String, revision: Int) {
        self.id = id
        self.revision = revision
    }
}

/// A vector along with the model that produced it. Vectors from different
/// models aren't comparable.
public struct Embedding: Hashable, Codable, Sendable {
    public let model: EmbeddingModel
    public let vector: [Float]

    public init(model: EmbeddingModel, vector: [Float]) {
        self.model = model
        self.vector = vector
    }
}

public enum EmbedderError: Error, Equatable {
    case emptyText
    /// The system couldn't download or load the model. Worth trying again later.
    case modelUnavailable
}

public protocol Embedder: Sendable {
    /// Every model this embedder can pick from. Stored vectors from any other
    /// model are out of date and need to be redone.
    var models: Set<EmbeddingModel> { get }

    /// Returns an L2-normalized embedding of `text`. The model depends on the
    /// language of the text.
    func embed(_ text: String) async throws -> Embedding
}
