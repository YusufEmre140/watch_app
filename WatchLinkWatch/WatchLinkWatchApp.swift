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
    @State private var isSending = false

    var body: some View {
        let summary = model.snapshot.summary
        let settings = SettingsStore.shared.value
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    heartRate(summary.heartRate)
                    if settings.showsRings, let move = summary.move, let exercise = summary.exercise, let stand = summary.stand {
                        HStack(spacing: 12) {
                            ActivityRings(move: move, exercise: exercise, stand: stand, lineWidth: 7)
                                .frame(width: 68, height: 68)
                            VStack(alignment: .leading, spacing: 2) {
                                goal(move, "kcal", .move, "Move")
                                goal(exercise, L("min"), .exercise, "Exercise")
                                goal(stand, L("h"), .stand, "Stand")
                            }
                            Spacer(minLength: 0)
                        }
                        .tile()
                    }
                    if settings.showsSteps, let steps = summary.steps {
                        HStack {
                            Label(L("Steps"), systemImage: "figure.walk").foregroundStyle(.secondary)
                            Spacer()
                            Text(steps.formatted(.number.precision(.fractionLength(0))
                                .locale(AppLanguage.shared.locale)))
                                .font(.system(.title3, design: .rounded, weight: .bold))
                        }
                        .tile()
                    }
                    Button {
                        Task {
                            isSending = true
                            await model.refresh()
                            isSending = false
                        }
                    } label: {
                        Label(L("Send to iPhone"), systemImage: "arrow.up.circle.fill")
                    }
                    .tint(.accentColor)
                    .disabled(isSending)
                    Group {
                        if let error = model.errorMessage {
                            Text(error)
                        } else if let sent = model.lastSent {
                            Text(L("Sent at %@", sent.formatted(Date.FormatStyle(
                                date: .omitted, time: .shortened, locale: AppLanguage.shared.locale))))
                        }
                    }
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Pulsera")
        }
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                await model.refresh()
                try? await Task.sleep(for: SettingsStore.shared.value.pace.foreground)
            }
        }
        // watchOS does not announce battery changes, so the level is checked while on screen.
        .task(id: scenePhase) {
            while scenePhase == .active && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(15))
                model.sendIfBatteryChanged()
            }
        }
    }

    private func heartRate(_ reading: HealthSummary.Reading?) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.fill").font(.title3)
                .foregroundStyle(Color.accentColor).accessibilityHidden(true)
            if let reading {
                Text(String(Int(reading.value.rounded())))
                    .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    .contentTransition(.numericText())
                VStack(alignment: .leading) {
                    Text(L("bpm"))
                    Text(reading.date.formatted(Date.FormatStyle(
                        date: .omitted, time: .shortened, locale: AppLanguage.shared.locale)))
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            } else {
                Text(L("No heart rate"))
            }
            Spacer(minLength: 0)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
        .tile()
    }

    private func goal(
        _ ring: HealthSummary.Ring, _ unit: String, _ color: Color, _ name: String
    ) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text("\(Int(ring.value))").font(.system(.body, design: .rounded, weight: .semibold))
                .foregroundStyle(color)
            Text("/\(Int(ring.goal)) \(unit)").font(.footnote).foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(L(name) + " \(Int(ring.value)) / \(Int(ring.goal)) \(unit)")
    }
}

private extension View {
    func tile() -> some View {
        padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.white.opacity(0.11), in: .rect(cornerRadius: 16))
    }
}
