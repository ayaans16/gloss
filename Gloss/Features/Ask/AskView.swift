import SwiftUI

struct AskView: View {
    var body: some View {
        NavigationStack {
            ContentUnavailableView(
                "Ask Your Notes",
                systemImage: "text.magnifyingglass",
                description: Text("Answers will cite the page they came from.")
            )
            .navigationTitle("Ask")
        }
    }
}

#Preview {
    AskView()
}
