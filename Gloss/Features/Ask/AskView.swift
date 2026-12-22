import GlossCore
import GlossRetrieve
import SwiftUI

struct AskView: View {
    @Bindable var model: AskModel
    let library: LibraryModel

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Ask")
                .searchable(text: $model.question, prompt: "Search your notes")
                .onSubmit(of: .search) { model.submit() }
                .onChange(of: model.question) {
                    if model.question.isEmpty { model.clear() }
                }
                .onChange(of: model.scope) { model.submit() }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        ScopeMenu(scope: $model.scope, collections: library.collections)
                    }
                }
                .navigationDestination(for: Passage.self) { passage in
                    ReaderView(passage: passage, model: model)
                }
                .alert(
                    "Search Failed",
                    isPresented: Binding { model.message != nil } set: { if !$0 { model.message = nil } },
                    presenting: model.message
                ) { _ in
                    Button("OK") {}
                } message: { message in
                    Text(message)
                }
        }
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle:
            ContentUnavailableView(
                "Search Your Notes",
                systemImage: "text.magnifyingglass",
                description: Text("Results show the passage and the page it came from.")
            )
        case .searching:
            ProgressView()
        case .finished(let question, let result):
            ResultsList(question: question, result: result)
        }
    }
}

private struct ResultsList: View {
    let question: String
    let result: RetrievalResult

    /// When nothing clears the relevance gate, only the closest few are shown.
    private static let closestCount = 3

    var body: some View {
        if result.passages.isEmpty {
            ContentUnavailableView.search(text: question)
        } else {
            List {
                Section {
                    ForEach(passages, id: \.passage.id) { retrieved in
                        NavigationLink(value: retrieved.passage) {
                            PassageRow(passage: retrieved.passage)
                        }
                    }
                } header: {
                    if !result.isRelevant {
                        Text("Couldn’t find this in your notes. The closest passages are:")
                            .textCase(nil)
                    }
                } footer: {
                    if !result.usedVectorSearch {
                        Text("Matched by keyword only. Searching by meaning starts once the language model is ready.")
                    }
                }
            }
        }
    }

    private var passages: ArraySlice<RetrievedPassage> {
        result.isRelevant ? result.passages[...] : result.passages.prefix(Self.closestCount)
    }
}

private struct PassageRow: View {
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
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

private struct ScopeMenu: View {
    @Binding var scope: SearchScope
    let collections: [DocumentCollection]

    var body: some View {
        Menu {
            Picker("Search In", selection: $scope) {
                Text("All Documents").tag(SearchScope.allDocuments)
                ForEach(collections) { collection in
                    Text(collection.name).tag(SearchScope.collection(collection.id))
                }
            }
        } label: {
            Label("Search In", systemImage: scope == .allDocuments
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
        .onChange(of: collections) {
            if case .collection(let id) = scope, !collections.contains(where: { $0.id == id }) {
                scope = .allDocuments
            }
        }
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
