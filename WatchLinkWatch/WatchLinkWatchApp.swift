import HealthKit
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

    func applicationDidBecomeActive() {
        Task { await model.refresh() }
    }

    /// Called when the iPhone app starts live mode.
    func handle(_ workoutConfiguration: HKWorkoutConfiguration) {
        Task { await model.startLive() }
    }
}

private struct WatchView: View {
    let model: WatchModel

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
                Button(L(model.snapshot.isLive ? "Stop Live" : "Start Live")) {
                    Task { model.snapshot.isLive ? model.stopLive() : await model.startLive() }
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
    }
}
