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

    private static let maxExpandedHeight: CGFloat = 320

    @State private var isExpanded = false

    var body: some View {
        Button { withAnimation { isExpanded.toggle() } } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                if isExpanded {
                    // Scrolls only when the passage is too tall.
                    ViewThatFits(in: .vertical) {
                        passage
                        ScrollView { passage }
                    }
                    .frame(maxHeight: Self.maxExpandedHeight)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    passage.lineLimit(3)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(.regularMaterial, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        // Text inside a scroll view would be left out of the button's label.
        .accessibilityLabel(Text("\(Text(title)). \(flattened)"))
        .accessibilityHint(isExpanded ? "Shows less of the passage" : "Shows the whole passage")
    }

    private var passage: some View {
        Text(flattened)
            .font(.callout)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var flattened: String {
        text.split(whereSeparator: \.isNewline).joined(separator: " ")
    }
}
