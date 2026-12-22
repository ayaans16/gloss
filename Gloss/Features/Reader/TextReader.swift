import GlossCore
import SwiftUI

struct TextReader: View {
    let passage: Passage
    let model: AskModel

    @State private var parts: Parts?
    @State private var failed = false

    /// The page split around the passage, so the passage can be scrolled to.
    struct Parts {
        let before: String
        let passage: String
        let after: String

        init(page: String, characterRange: Range<Int>) {
            let lower = page.index(page.startIndex, offsetBy: characterRange.lowerBound, limitedBy: page.endIndex) ?? page.endIndex
            let upper = page.index(lower, offsetBy: characterRange.count, limitedBy: page.endIndex) ?? page.endIndex
            before = String(page[..<lower])
            passage = String(page[lower..<upper])
            after = String(page[upper...])
        }
    }

    var body: some View {
        Group {
            if let parts {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            if !parts.before.isEmpty { Text(parts.before) }
                            Text(parts.passage)
                                .background(.yellow.opacity(0.35), in: .rect(cornerRadius: 4))
                                .id(passage.id)
                                .accessibilityLabel("Highlighted passage: \(parts.passage)")
                            if !parts.after.isEmpty { Text(parts.after) }
                        }
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding()
                    }
                    .onAppear { proxy.scrollTo(passage.id, anchor: .center) }
                }
            } else if failed {
                ContentUnavailableView(
                    "Can’t Show This Section",
                    systemImage: "doc.text.magnifyingglass",
                    description: Text("It may have been removed from your library.")
                )
            } else {
                ProgressView()
            }
        }
        .task(id: passage.id) {
            do {
                guard let page = try await model.page(of: passage) else {
                    failed = true
                    return
                }
                parts = Parts(page: page.text, characterRange: passage.chunk.characterRange)
            } catch {
                failed = true
            }
        }
    }
}
