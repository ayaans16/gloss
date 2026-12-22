import GlossIngest
import PDFKit
import SwiftUI

struct PDFReader: View {
    let url: URL
    let pageNumber: Int
    let passage: String

    @State private var loaded: Loaded?
    @State private var failed = false

    struct Loaded {
        let document: PDFDocument
        let page: PDFPage
        let highlight: PDFSelection?
    }

    var body: some View {
        Group {
            if let loaded {
                PDFKitView(loaded: loaded)
                    .ignoresSafeArea(edges: .bottom)
                    .safeAreaInset(edge: .bottom) {
                        if loaded.highlight == nil {
                            PassageCard(title: "Couldn’t highlight the passage on this page", text: passage)
                        }
                    }
            } else if failed {
                ContentUnavailableView(
                    "Can’t Open This PDF",
                    systemImage: "doc.questionmark",
                    description: Text("The file may have been moved or damaged.")
                )
            } else {
                ProgressView()
            }
        }
        .task(id: url) { load() }
    }

    private func load() {
        guard let document = PDFDocument(url: url),
              let page = document.page(at: max(0, min(pageNumber - 1, document.pageCount - 1)))
        else {
            failed = true
            return
        }
        let highlight = page.selection(matching: passage)
        highlight?.color = .systemYellow.withAlphaComponent(0.45)
        loaded = Loaded(document: document, page: page, highlight: highlight)
    }
}

private struct PDFKitView: UIViewRepresentable {
    let loaded: PDFReader.Loaded

    func makeUIView(context: Context) -> PassagePDFView {
        let view = PassagePDFView()
        view.autoScales = true
        view.displayMode = .singlePageContinuous
        view.displayDirection = .vertical
        view.document = loaded.document
        if let highlight = loaded.highlight {
            view.highlightedSelections = [highlight]
        }
        view.show(loaded.page, from: loaded.highlight)
        return view
    }

    func updateUIView(_ view: PassagePDFView, context: Context) {}
}

/// A PDFView that opens at a passage once it knows its own size. Jumping any
/// earlier lands somewhere else, because the scale changes on the first layout.
final class PassagePDFView: PDFView {
    /// In PDF points, so a line or two of context shows above the passage.
    private static let marginAbovePassage: CGFloat = 36

    private var pending: (page: PDFPage, highlight: PDFSelection?)?

    func show(_ page: PDFPage, from highlight: PDFSelection?) {
        pending = (page, highlight)
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard let pending, bounds.width > 0 else { return }
        self.pending = nil

        guard let highlight = pending.highlight else {
            go(to: pending.page)
            return
        }
        // Page space grows upward, so the passage's top edge is its maxY.
        let top = highlight.bounds(for: pending.page).maxY + Self.marginAbovePassage
        let pageTop = pending.page.bounds(for: displayBox).maxY
        go(to: PDFDestination(page: pending.page, at: CGPoint(x: 0, y: min(top, pageTop))))
    }
}
