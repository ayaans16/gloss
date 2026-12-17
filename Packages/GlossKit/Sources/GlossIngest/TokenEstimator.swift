/// Rough token counts for sizing chunks. The exact tokenizer belongs to the
/// language model, which isn't available on every device that can index.
enum TokenEstimator {
    static let charactersPerToken = 4

    static func tokens(forCharacterCount count: Int) -> Int {
        (count + charactersPerToken - 1) / charactersPerToken
    }
}
