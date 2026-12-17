import GlossCore
import GlossIndex
import SwiftUI

struct DocumentRow: View {
    let document: Document
    private let progress: IndexingProgress?

    /// Ignores progress that's about another document or an earlier stage.
    init(document: Document, progress: IndexingProgress?) {
        self.document = document
        let stage: IndexingProgress.Stage? = switch document.status {
        case .extracting: .reading
        case .embedding where document.errorMessage == nil: .embedding
        default: nil
        }
        let isCurrent = progress?.documentID == document.id && progress?.stage == stage
        self.progress = isCurrent ? progress : nil
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(document.title)
                    .lineLimit(2)
                status
                    .font(.subheadline)
                    .foregroundStyle(document.status == .failed ? AnyShapeStyle(.red) : AnyShapeStyle(.secondary))
                if let progress {
                    ProgressView(value: Double(progress.completed), total: Double(max(progress.total, 1)))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var status: Text {
        switch document.status {
        case .queued:
            Text("Waiting")
        case .extracting:
            if let progress {
                Text("Reading page \(progress.completed) of \(progress.total)")
            } else {
                Text("Reading")
            }
        case .embedding:
            if let errorMessage = document.errorMessage {
                Text(errorMessage)
            } else if let progress, progress.total > 0 {
                Text("Indexing, \(progress.completed * 100 / progress.total)%")
            } else {
                Text("Indexing")
            }
        case .ready:
            switch document.kind {
            case .pdf: Text("^[\(document.pageCount) page](inflect: true)")
            case .image: Text("Image")
            case .text, .markdown: Text("^[\(document.pageCount) section](inflect: true)")
            }
        case .failed:
            Text(document.errorMessage ?? "Indexing failed.")
        }
    }

    private var symbol: String {
        switch document.kind {
        case .pdf: "doc.richtext"
        case .image: "photo"
        case .text, .markdown: "doc.plaintext"
        }
    }
}
