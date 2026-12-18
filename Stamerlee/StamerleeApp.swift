import SwiftUI
import TipKit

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
