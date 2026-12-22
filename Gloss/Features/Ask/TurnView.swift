import GlossAnswer
import GlossCore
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
            if turn.isMissingPassages {
                Text("Some passages this reply came from are no longer in your library.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder private var reply: some View {
        switch turn.state {
        case .searching:
            ProgressView()
                .accessibilityLabel("Searching")
        case .writing(let answer):
            if answer.plainText.isEmpty {
                ProgressView()
                    .accessibilityLabel("Writing")
            } else {
                AnswerText(answer: answer, open: open)
            }
        case .answered(let answer):
            AnswerText(answer: answer, open: open)
            if !answer.sources.isEmpty {
                SourceList(sources: answer.sources, open: open)
            }
        case .unsupported(let answer):
            Label {
                Text("No supporting source")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
            }
            .font(.subheadline.weight(.semibold))
            AnswerText(answer: answer, open: open)
            passages("Passages it was given", turn.passages[...])
        case .notFound:
            Text("Couldn’t find this in your notes.")
            passages("Closest passages", turn.passages.prefix(Self.closestCount))
        case .passages:
            passages(nil, turn.passages[...])
        case .stopped(let answer):
            if let answer, !answer.plainText.isEmpty {
                AnswerText(answer: answer, open: open)
            }
            Text("Stopped")
                .font(.footnote)
                .foregroundStyle(.secondary)
        case .failed(let message):
            Text(message)
            passages("Matching passages", turn.passages[...])
        }
    }

    @ViewBuilder private func passages(_ title: LocalizedStringKey?, _ passages: ArraySlice<Passage>) -> some View {
        if !passages.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if let title {
                    Text(title)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                ForEach(passages) { passage in
                    Button { open(passage) } label: { PassageCell(passage: passage) }
                        .buttonStyle(.plain)
                }
                if !turn.usedVectorSearch {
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
            // VoiceOver would read a citation as "one" in brackets.
            .accessibilityElement(children: .ignore)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityLabel(spokenText)
            .accessibilityActions {
                ForEach(Array(answer.sources.enumerated()), id: \.element.id) { index, passage in
                    Button("Open \(passage.spokenSource(number: index + 1))") { open(passage) }
                }
            }
    }

    private var spokenText: String {
        answer.segments.reduce(into: "") { result, segment in
            switch segment {
            case .text(let text): result += text
            case .citation(let number):
                if result.last?.isWhitespace == false { result += " " }
                result += "(source \(number))"
            }
        }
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

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(sources.enumerated()), id: \.element.id) { index, passage in
                Button { open(passage) } label: {
                    layout {
                        Text("[\(index + 1)]")
                            .fontWeight(.semibold)
                            .foregroundStyle(.tint)
                        Text(passage.document.fileName)
                            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 1)
                            .truncationMode(.middle)
                        Text(passage.location)
                            .foregroundStyle(.secondary)
                            .fixedSize()
                    }
                    .font(.footnote)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(passage.spokenSource(number: index + 1))
            }
        }
    }

    private var layout: AnyLayout {
        dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
    }
}

private struct PassageCell: View {
    let passage: Passage

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if dynamicTypeSize.isAccessibilitySize {
                title
                location
            } else {
                HStack(alignment: .firstTextBaseline) {
                    title.lineLimit(1)
                    Spacer()
                    location.fixedSize()
                }
            }
            Text(passage.chunk.text.split(whereSeparator: \.isNewline).joined(separator: " "))
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(4)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(.fill.tertiary, in: .rect(cornerRadius: 16))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text(passage.document.title)
            .font(.subheadline.weight(.semibold))
    }

    private var location: some View {
        Text(passage.location)
            .font(.caption)
            .foregroundStyle(.secondary)
    }
}

extension Turn {
    /// What VoiceOver says when the reply is done.
    var announcement: String? {
        switch state {
        case .searching, .writing, .stopped: nil
        case .answered: "Answer ready"
        case .unsupported: "Answer ready, with no supporting source"
        case .notFound: "Couldn’t find this in your notes"
        case .passages: "Passages found"
        case .failed(let message): message
        }
    }
}

extension Passage {
    func spokenSource(number: Int) -> String {
        "Source \(number), \(document.title), \(location)"
    }

    /// "Page 4" for PDFs and images, "Section 2" for text files.
    var location: String {
        switch document.kind {
        case .pdf, .image: "Page \(chunk.pageNumber)"
        case .text, .markdown: "Section \(chunk.pageNumber)"
        }
    }
}
