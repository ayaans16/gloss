import SwiftUI

struct RootView: View {
    let library: LibraryModel
    let ask: AskModel

    private enum Section {
        case library, ask
    }

    @Environment(\.scenePhase) private var scenePhase
    @State private var section = Section.library

    var body: some View {
        TabView(selection: $section) {
            Tab("Library", systemImage: "books.vertical", value: Section.library) {
                LibraryView(library: library)
            }
            Tab("Ask", systemImage: "text.magnifyingglass", value: Section.ask) {
                AskView(model: ask, library: library) { section = .library }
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
