import GlossCore
import SwiftUI

struct AskView: View {
    @Bindable var model: AskModel
    let library: LibraryModel

    @State private var path: [Passage] = []
    /// Height of the thread between the title and the question bar.
    @State private var visibleHeight: CGFloat = 0

    var body: some View {
        NavigationStack(path: $path) {
            thread
                .navigationTitle("Ask")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
                .safeAreaBar(edge: .bottom) { QuestionBar(model: model) }
                .navigationDestination(for: Passage.self) { passage in
                    ReaderView(passage: passage, model: model)
                }
        }
        .task { model.prewarm() }
    }

    @ViewBuilder private var thread: some View {
        if model.turns.isEmpty {
            ContentUnavailableView {
                Label("Ask Your Notes", systemImage: "text.magnifyingglass")
            } description: {
                Text(model.writesAnswers
                    ? "Answers come only from your documents and cite the page."
                    : "Search shows the passage and the page it came from.")
                if let notice = model.availability.notice { Text(notice) }
            }
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let notice = model.availability.notice {
                            Text(notice)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        ForEach(model.turns) { turn in
                            // The newest question can only scroll to the top if
                            // there's a screenful below it.
                            TurnView(turn: turn) { path.append($0) }
                                .padding(.top, 12)
                                .frame(
                                    minHeight: turn.id == model.turns.last?.id ? visibleHeight : nil,
                                    alignment: .top
                                )
                                .id(turn.id)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding()
                }
                .scrollDismissesKeyboard(.interactively)
                .background {
                    // Sending a question closes the keyboard, so its height
                    // doesn't count.
                    Color.clear
                        .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
                        .ignoresSafeArea(.keyboard)
                }
                .onChange(of: model.turns.last?.id) { _, id in
                    guard let id else { return }
                    withAnimation { proxy.scrollTo(id, anchor: .top) }
                }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("New Chat", systemImage: "square.and.pencil") { model.startNewChat() }
                .disabled(model.turns.isEmpty)
        }
        ToolbarItem(placement: .topBarTrailing) {
            SearchOptionsMenu(model: model, collections: library.collections)
        }
    }
}

private struct QuestionBar: View {
    @Bindable var model: AskModel

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask your notes", text: $model.draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($isFocused)
                .padding(.vertical, 10)
            Group {
                if model.isWorking {
                    Button("Stop", systemImage: "stop.circle.fill") { model.stop() }
                } else {
                    Button("Send", systemImage: "arrow.up.circle.fill") {
                        isFocused = false
                        model.submit()
                    }
                    .disabled(!model.canSubmit)
                }
            }
            .labelStyle(.iconOnly)
            .font(.title)
            .padding(.vertical, 4)
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 24))
        .padding(.horizontal)
        .padding(.bottom, 8)
    }
}

private struct SearchOptionsMenu: View {
    @Bindable var model: AskModel
    let collections: [DocumentCollection]

    var body: some View {
        Menu {
            Picker("Search In", selection: $model.scope) {
                Text("All Documents").tag(SearchScope.allDocuments)
                ForEach(collections) { collection in
                    Text(collection.name).tag(SearchScope.collection(collection.id))
                }
            }
            if model.availability == .available {
                Divider()
                Toggle("Passages Only", systemImage: "text.quote", isOn: $model.prefersPassagesOnly)
            }
        } label: {
            Label("Search In", systemImage: model.scope == .allDocuments
                ? "line.3.horizontal.decrease.circle"
                : "line.3.horizontal.decrease.circle.fill")
        }
        .onChange(of: collections) {
            if case .collection(let id) = model.scope, !collections.contains(where: { $0.id == id }) {
                model.scope = .allDocuments
            }
        }
    }
}

extension GeneratorAvailability {
    /// Why there are no written answers. Nil when there are.
    var notice: String? {
        switch self {
        case .available:
            nil
        case .deviceNotEligible:
            "This device can’t write answers because it doesn’t support Apple Intelligence. You’ll see matching passages instead."
        case .appleIntelligenceOff:
            "Turn on Apple Intelligence in Settings to get written answers. Until then, you’ll see matching passages."
        case .modelNotReady:
            "The answer model is still downloading. Until it’s ready, you’ll see matching passages."
        case .unavailable:
            "Written answers aren’t available right now. You’ll see matching passages instead."
        }
    }
}
