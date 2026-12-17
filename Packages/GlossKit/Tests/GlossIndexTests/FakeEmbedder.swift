import GlossCore
import Synchronization

/// Derives vectors from the text alone, and records what it was asked to embed.
final class FakeEmbedder: Embedder {
    static let model = EmbeddingModel(id: "fake", revision: 1)

    let models: Set<EmbeddingModel>
    private let texts = Mutex<[String]>([])
    private let beforeEach: @Sendable (_ callCount: Int) async throws -> Void

    init(
        model: EmbeddingModel = FakeEmbedder.model,
        beforeEach: @escaping @Sendable (_ callCount: Int) async throws -> Void = { _ in }
    ) {
        models = [model]
        self.beforeEach = beforeEach
    }

    var embeddedTexts: [String] {
        texts.withLock { $0 }
    }

    func embed(_ text: String) async throws -> Embedding {
        let callCount = texts.withLock {
            $0.append(text)
            return $0.count
        }
        try await beforeEach(callCount)
        let sum = text.unicodeScalars.reduce(0) { ($0 + Int($1.value)) % 360 }
        guard let model = models.first else { throw EmbedderError.modelUnavailable }
        return Embedding(model: model, vector: [Float(sum) / 360, 1])
    }
}
