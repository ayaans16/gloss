import GlossIndex
import SwiftUI

struct DebugView: View {
    let library: LibraryModel

    @Environment(\.dismiss) private var dismiss
    @State private var stats: GlossStore.Stats?

    var body: some View {
        NavigationStack {
            Form {
                Section("Index") {
                    LabeledContent("Documents", value: text(stats?.documentCount))
                    LabeledContent("Pages", value: text(stats?.pageCount))
                    LabeledContent("Chunks", value: text(stats?.chunkCount))
                    LabeledContent(
                        "Database size",
                        value: stats?.databaseSize.formatted(.byteCount(style: .file)) ?? "–"
                    )
                }
            }
            .navigationTitle("Debug")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task {
            // Keeps the numbers current while documents are being indexed.
            while !Task.isCancelled {
                stats = try? await library.stats()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func text(_ count: Int?) -> String {
        count?.formatted() ?? "–"
    }
}
