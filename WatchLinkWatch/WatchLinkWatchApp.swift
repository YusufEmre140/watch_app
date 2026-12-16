import HealthKit
import SwiftUI
import WatchKit

@main
struct WatchLinkWatchApp: App {
    @WKApplicationDelegateAdaptor private var delegate: AppDelegate

    var body: some Scene {
        WindowGroup { WatchView(model: delegate.model) }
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
                        summary.heartRate.map { "\(Int($0.value.rounded())) bpm" } ?? "No heart rate",
                        systemImage: "heart.fill")
                        .font(.title3.monospacedDigit())
                    if let date = summary.heartRate?.date {
                        Text(date, style: .time).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Button(model.snapshot.isLive ? "Stop Live" : "Start Live") {
                    Task { model.snapshot.isLive ? model.stopLive() : await model.startLive() }
                }
                if let steps = summary.steps { LabeledContent("Steps", value: steps, format: .number.precision(.fractionLength(0))) }
                Button("Send to iPhone") { Task { await model.refresh() } }
                if let error = model.errorMessage {
                    Text(error).font(.caption)
                } else if let sent = model.lastSent {
                    Text("Sent at \(sent, style: .time)").font(.caption).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("WatchLink")
        }
    }
}
