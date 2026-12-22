import SwiftUI
import WatchCore

@main
struct WatchLinkApp: App {
    @State private var manager = WatchManager()
    #if os(iOS)
    @State private var receiver: WatchReceiver

    /// iOS also starts the app in the background for new values, when no screen appears.
    init() {
        let receiver = WatchReceiver()
        receiver.start()
        _receiver = State(initialValue: receiver)
    }
    #endif

    var body: some Scene {
        WindowGroup {
            #if os(iOS)
            RootView(manager: manager, receiver: receiver)
                .onAppear { manager.start() }
            #else
            RootView(manager: manager)
                .onAppear { manager.start() }
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 460, height: 680)
        #endif
    }
}

#if os(iOS)
private struct RootView: View {
    let manager: WatchManager
    let receiver: WatchReceiver
    @Environment(\.scenePhase) private var scenePhase
    /// The app opens on the tab that was used last.
    @AppStorage("tab") private var tab = "health"

    var body: some View {
        TabView(selection: $tab) {
            HealthView(receiver: receiver)
                .tabItem { Label(L("Health"), systemImage: "heart.fill") }
                .tag("health")
            MusicView()
                .tabItem { Label(L("Music"), systemImage: "music.note") }
                .tag("music")
            ContentView(manager: manager)
                .tabItem { Label(L("Watch"), systemImage: "applewatch") }
                .tag("watch")
        }
        .onChange(of: AppLanguage.shared.code) { receiver.requestUpdate() }
        .onChange(of: SettingsStore.shared.value) { receiver.requestUpdate() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { manager.resume() }
        }
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                receiver.requestUpdate()
                try? await Task.sleep(for: SettingsStore.shared.value.pace.foreground)
            }
        }
    }
}
#else
/// Health data only exists on iPhone, so the Mac app shows the watch connection alone.
private struct RootView: View {
    let manager: WatchManager

    var body: some View { ContentView(manager: manager) }
}
#endif
