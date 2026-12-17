import SwiftUI

struct RootView: View {
    let library: LibraryModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Library", systemImage: "books.vertical") {
                LibraryView(library: library)
            }
            Tab("Ask", systemImage: "text.magnifyingglass") {
                AskView()
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                library.indexPendingDocuments()
            }
        }
    }
}
