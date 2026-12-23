import SwiftUI
import TipKit

// MARK: - Application Entry Point
/// Root SwiftUI app entry point that bootstraps TipKit and presents `ContentView`.
@main
struct StamerleeApp: App {
    /// Configures TipKit datastore state before the root view hierarchy renders any walkthrough tips.
    init() {
        TipKitBootstrap.configureIfNeeded()
    }

    /// Root scene hosting `ContentView` with the app's primary purple accent tint.
    var body: some Scene {
        WindowGroup {
            ContentView()
                .tint(StamerleeTheme.primaryPurple)
        }
    }
}
