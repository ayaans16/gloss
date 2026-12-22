import SwiftUI

@main
struct GlossApp: App {
    private let dependencies = Result { try AppDependencies() }

    var body: some Scene {
        WindowGroup {
            switch dependencies {
            case .success(let dependencies):
                RootView(library: dependencies.library, ask: dependencies.ask)
            case .failure(let error):
                ContentUnavailableView(
                    "Can’t Open Your Library",
                    systemImage: "exclamationmark.triangle",
                    description: Text(error.localizedDescription)
                )
            }
        }
    }
}
