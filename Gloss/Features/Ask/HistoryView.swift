import GlossCore
import SwiftUI

struct HistoryView: View {
    let model: AskModel

    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("History")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { toolbar }
        }
    }

    @ViewBuilder private var content: some View {
        if model.history.isEmpty {
            ContentUnavailableView(
                "No Chats Yet",
                systemImage: "clock.arrow.circlepath",
                description: Text("Questions you ask are kept here, on this device only.")
            )
        } else {
            List(model.history) { chat in
                Button {
                    Task {
                        await model.open(chat)
                        dismiss()
                    }
                } label: {
                    ChatRow(chat: chat)
                }
                .buttonStyle(.plain)
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) {
                        Task { await model.delete(chat) }
                    }
                }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button("Delete All", role: .destructive) { isConfirmingDelete = true }
                .disabled(model.history.isEmpty)
                .confirmationDialog(
                    "Delete all chats?",
                    isPresented: $isConfirmingDelete,
                    titleVisibility: .visible
                ) {
                    Button("Delete All", role: .destructive) {
                        Task { await model.deleteHistory() }
                    }
                } message: {
                    Text("This can’t be undone. Your documents stay in your library.")
                }
        }
        ToolbarItem(placement: .confirmationAction) {
            Button("Done") { dismiss() }
        }
    }
}

private struct ChatRow: View {
    let chat: ChatSummary

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(chat.title)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            Text("^[\(chat.questionCount) question](inflect: true), \(chat.lastAskedAt, format: .relative(presentation: .named))")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
