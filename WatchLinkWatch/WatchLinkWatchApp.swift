import SwiftUI
import WatchKit

@main
struct WatchLinkWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup {
            TabView {
                WatchView(model: delegate.model)
                // Apple's own view: shows and controls whatever is playing, from any app.
                NowPlayingView()
            }
        }
    }
}

@MainActor
final class AppDelegate: NSObject, WKApplicationDelegate {
    let model = WatchModel()

    func applicationDidFinishLaunching() {
        model.start()
    }

    /// Called for the scheduled refresh, and when the iPhone asked for new values.
    func handle(_ backgroundTasks: Set<WKRefreshBackgroundTask>) {
        for task in backgroundTasks {
            switch task {
            case is WKApplicationRefreshBackgroundTask, is WKWatchConnectivityRefreshBackgroundTask:
                model.scheduleBackgroundRefresh()
                Task {
                    await model.refresh()
                    task.setTaskCompletedWithSnapshot(false)
                }
            default:
                task.setTaskCompletedWithSnapshot(false)
            }
        }
    }
}

private struct WatchView: View {
    let model: WatchModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        let summary = model.snapshot.summary
        NavigationStack {
            List {
                VStack(alignment: .leading) {
                    Label(
                        summary.heartRate.map { L("%@ bpm", String(Int($0.value.rounded()))) } ?? L("No heart rate"),
                        systemImage: "heart.fill")
                        .font(.title3.monospacedDigit())
                    if let date = summary.heartRate?.date {
                        Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                    }
                }
                if let steps = summary.steps { LabeledContent(L("Steps"), value: steps, format: .number.precision(.fractionLength(0))) }
                Button(L("Send to iPhone")) { Task { await model.refresh() } }
                if let error = model.errorMessage {
                    Text(error).font(.caption)
                } else if let sent = model.lastSent {
                    Text(L("Sent at %@", sent.formatted(date: .omitted, time: .shortened))).font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Pulsera")
        }
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: WatchModel.foregroundInterval)
            }
        }
    }
}
