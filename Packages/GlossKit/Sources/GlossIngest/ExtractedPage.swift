public struct ExtractedPage: Hashable, Sendable {
    /// 1-based. For text and Markdown files this counts sections.
    public let number: Int
    public var text: String
    public let isOCR: Bool

    public init(number: Int, text: String, isOCR: Bool) {
        self.number = number
        self.text = text
        self.isOCR = isOCR
    }
}
