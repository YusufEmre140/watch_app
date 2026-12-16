import SwiftUI
import WatchCore

@main
struct WatchLinkApp: App {
    @State private var manager = WatchManager()

    var body: some Scene {
        WindowGroup {
            ContentView(manager: manager)
                .onAppear { manager.start() }
        }
        #if os(macOS)
        .defaultSize(width: 460, height: 680)
        #endif
    }
}
