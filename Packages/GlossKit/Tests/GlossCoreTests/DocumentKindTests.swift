import GlossCore
import Testing

@Test(arguments: [
    ("pdf", Document.Kind.pdf),
    ("PDF", .pdf),
    ("png", .image),
    ("jpeg", .image),
    ("HEIC", .image),
    ("txt", .text),
    ("md", .markdown),
])
func kindFromFileExtension(fileExtension: String, expected: Document.Kind) {
    #expect(Document.Kind(fileExtension: fileExtension) == expected)
}

@Test(arguments: ["", "pptx", "docx", "key"])
func unsupportedFileExtensions(fileExtension: String) {
    #expect(Document.Kind(fileExtension: fileExtension) == nil)
}
