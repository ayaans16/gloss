import GlossAnswer
import GlossCore
import GlossRetrieve
import SwiftUI

struct TurnView: View {
    let turn: Turn
    let open: (Passage) -> Void

    /// When there's no answer, only the closest few passages are shown.
    private static let closestCount = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(turn.question)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.tint.opacity(0.15), in: .rect(cornerRadius: 20))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.leading, 48)
                .accessibilityAddTraits(.isHeader)
            reply
        }
    }

    @ViewBuilder private var reply: some View {
        switch turn.state {
        case .searching:
            ProgressView()
        case .writing(let answer):
            if answer.plainText.isEmpty {
                ProgressView()
            } else {
                AnswerText(answer: answer, open: open)
            }
        case .answered(let answer):
            AnswerText(answer: answer, open: open)
            SourceList(sources: answer.sources, open: open)
        case .unsupported(let answer):
            Label("No supporting source", systemImage: "exclamationmark.triangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)
            AnswerText(answer: answer, open: open)
            passages("Passages it was given", turn.result.passages[...])
        case .notFound:
            Text("Couldn’t find this in your notes.")
            passages("Closest passages", turn.result.passages.prefix(Self.closestCount))
        case .passages:
            passages(nil, turn.result.passages[...])
        case .stopped(let answer):
            if let answer, !answer.plainText.isEmpty {
                AnswerText(answer: answer, open: open)
            }
            Text("Stopped")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(message)
            passages("Matching passages", turn.result.passages[...])
        }
    }

    @ViewBuilder private func passages(_ title: LocalizedStringKey?, _ passages: ArraySlice<RetrievedPassage>) -> some View {
        if !passages.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let title {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(passages) { retrieved in
                    Button { open(retrieved.passage) } label: { PassageCell(passage: retrieved.passage) }
                        .buttonStyle(.plain)
                }
                if !turn.result.usedVectorSearch {
                    Text("Matched by keyword only. Searching by meaning isn’t ready yet.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

/// The answer, with each citation as a link that opens its passage.
private struct AnswerText: View {
    let answer: CitedAnswer
    let open: (Passage) -> Void

    private static let scheme = "gloss-citation"

    var body: some View {
        Text(text)
            .textSelection(.enabled)
            .environment(\.openURL, OpenURLAction { url in
                // The text can contain links of its own. Only citations open.
                guard url.scheme == Self.scheme,
                      let number = Int(url.host() ?? ""),
                      answer.sources.indices.contains(number - 1)
                else { return .discarded }
                open(answer.sources[number - 1])
                return .handled
            })
    }

    private var text: AttributedString {
        answer.segments.reduce(into: AttributedString()) { result, segment in
            switch segment {
            case .text(let text):
                result += AttributedString(text)
            case .citation(let number):
                var link = AttributedString("[\(number)]")
                link.link = URL(string: "\(Self.scheme)://\(number)")
                link.font = .callout.weight(.semibold)
                result += link
            }
        }
    }
}

private struct SourceList: View {
    let sources: [Passage]
    let open: (Passage) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(sources.enumerated()), id: \.element.id) { index, passage in
                Button { open(passage) } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("[\(index + 1)]")
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                        Text(passage.document.fileName)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text(passage.location)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    .font(.footnote)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

private struct PassageCell: View {
    let passage: Passage

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(passage.document.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                Text(passage.location)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize()
            }
            Text(passage.chunk.text.split(whereSeparator: \.isNewline).joined(separator: " "))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(4)
                .multilineTextAlignment(.leading)
        }
        .padding()
        .background(.fill.tertiary, in: .rect(cornerRadius: 16))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension Passage {
    /// "Page 4" for PDFs and images, "Section 2" for text files.
    var location: String {
        switch document.kind {
        case .pdf, .image: "Page \(chunk.pageNumber)"
        case .text, .markdown: "Section \(chunk.pageNumber)"
        }
    }
}
