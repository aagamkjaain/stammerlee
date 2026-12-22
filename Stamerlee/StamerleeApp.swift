import SwiftUI
import TipKit

// MARK: - Application Entry Point
/// Root SwiftUI app entry point that bootstraps TipKit and presents `ContentView`.
@main
struct StamerleeApp: App {
    init() {
        TipKitBootstrap.configureIfNeeded()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(StamerleeTheme.primaryPurple)
        }
    }
}
