import SwiftUI

struct RootView: View {
    let library: LibraryModel
    let ask: AskModel

    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView {
            Tab("Library", systemImage: "books.vertical") {
                LibraryView(library: library)
            }
            Tab("Ask", systemImage: "text.magnifyingglass") {
                AskView(model: ask, library: library)
            }
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                library.indexPendingDocuments()
                ask.refreshAvailability()
            }
        }
    }
}
