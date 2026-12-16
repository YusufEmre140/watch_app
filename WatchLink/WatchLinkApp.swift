import SwiftUI
import WatchCore

@main
struct WatchLinkApp: App {
    @State private var manager = WatchManager()

    var body: some Scene {
        WindowGroup {
            RootView(manager: manager)
                .onAppear { manager.start() }
        }
        #if os(macOS)
        .defaultSize(width: 460, height: 680)
        #endif
    }
}

/// Health data only exists on iPhone, so the Mac app shows the watch connection alone.
private struct RootView: View {
    let manager: WatchManager
    /// The app opens on the tab that was used last.
    @AppStorage("tab") private var tab = "health"

    var body: some View {
        #if os(iOS)
        TabView(selection: $tab) {
            HealthView()
                .tabItem { Label(L("Health"), systemImage: "heart.fill") }
                .tag("health")
            MusicView()
                .tabItem { Label(L("Music"), systemImage: "music.note") }
                .tag("music")
            ContentView(manager: manager)
                .tabItem { Label(L("Watch"), systemImage: "applewatch") }
                .tag("watch")
        }
        #else
        ContentView(manager: manager)
        #endif
    }
}
