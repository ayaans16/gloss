import GlossCore
import SwiftUI

/// Opens a passage where it came from, with the passage highlighted.
struct ReaderView: View {
    let passage: Passage
    let model: AskModel

    var body: some View {
        content
            .navigationTitle(passage.document.title)
            .navigationSubtitle(passage.location)
            .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        let url = model.fileURL(for: passage.document)
        switch passage.document.kind {
        case .pdf:
            PDFReader(url: url, pageNumber: passage.chunk.pageNumber, passage: passage.chunk.text)
        case .image:
            ImageReader(url: url, passage: passage.chunk.text)
        case .text, .markdown:
            TextReader(passage: passage, model: model)
        }
    }
}

/// The passage's own text, for pages where it can't be highlighted in place.
struct PassageCard: View {
    let title: LocalizedStringKey
    let text: String

    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(text.split(whereSeparator: \.isNewline).joined(separator: " "))
                .font(.callout)
                .lineLimit(isExpanded ? nil : 3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.regularMaterial, in: .rect(cornerRadius: 16))
        .padding(.horizontal)
        .contentShape(.rect)
        .onTapGesture { withAnimation { isExpanded.toggle() } }
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(isExpanded ? "Shows less of the passage" : "Shows the whole passage")
    }
}
