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

    var body: some View {
        #if os(iOS)
        TabView {
            HealthView()
                .tabItem { Label(L("Health"), systemImage: "heart.fill") }
            MusicView()
                .tabItem { Label(L("Music"), systemImage: "music.note") }
            ContentView(manager: manager)
                .tabItem { Label(L("Watch"), systemImage: "applewatch") }
        }
        #else
        ContentView(manager: manager)
        #endif
    }
}
