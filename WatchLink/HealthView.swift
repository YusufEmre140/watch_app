#if os(iOS)
import SwiftUI
import WatchCore

struct HealthView: View {
    let receiver: WatchReceiver

    private var isDemo: Bool { receiver.isDemo }

    var body: some View {
        NavigationStack {
            Group {
                if let snapshot = receiver.snapshot {
                    dashboard(snapshot)
                } else {
                    ContentUnavailableView {
                        Label(L("Waiting for Your Watch"), systemImage: "applewatch.radiowaves.left.and.right")
                    } description: {
                        Text(L(receiver.isWatchAppInstalled
                            ? "Open Pulsera on your watch and allow access to your health data."
                            : "Install Pulsera on your watch first."))
                    } actions: {
                        Button(L("Try Again")) { receiver.requestUpdate() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle(L("Health"))
            .toolbar { LanguageMenu() }
        }
    }

    private func dashboard(_ snapshot: WatchSnapshot) -> some View {
        let data = isDemo ? snapshot.summary : snapshot.summary.current(measured: snapshot.measured ?? snapshot.date)
        return ScrollView {
            VStack(spacing: 14) {
                status(snapshot)
                ActivityCard(data: data)
                if HeartCard.hasContent(data) { HeartCard(data: data) }
                if let sleep = data.sleep, sleep > 0 {
                    SleepCard(data: data, total: sleep)
                } else {
                    Card(title: "Last sleep", icon: "moon.fill", color: .indigo) {
                        Text(L("No sleep data")).foregroundStyle(.secondary)
                    }
                }
                if let schedule = SleepSchedule(receiver.lastWeek) {
                    SleepScheduleCard(schedule: schedule, days: receiver.lastWeek)
                }
                if !receiver.history.isEmpty { HistoryCard(stored: receiver.history) }
                if BodyCard.hasContent(data) { BodyCard(data: data) }
                if let noise = data.noise { SoundCard(noise: noise, today: data.noiseToday) }
                if let ecg = data.ecg { ECGCard(ecg: ecg) }
                if !data.workouts.isEmpty { WorkoutsCard(workouts: data.workouts) }
            }
            .frame(maxWidth: 640)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
            .animation(.default, value: snapshot.date)
        }
        .background {
            ZStack(alignment: .top) {
                Color(.systemGroupedBackground)
                LinearGradient(
                    colors: [Color.accentColor.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: 320)
            }
            .ignoresSafeArea()
        }
        .refreshable { await receiver.refresh() }
    }

    /// Watch battery on the left, age of the values on the right.
    private func status(_ snapshot: WatchSnapshot) -> some View {
        HStack(spacing: 6) {
            if let level = snapshot.batteryLevel {
                HStack(spacing: 4) {
                    Image(systemName: batteryIcon(level))
                        .foregroundStyle(snapshot.isCharging ? .green : level <= 20 ? .red : .primary)
                    if snapshot.isCharging {
                        Image(systemName: "bolt.fill").font(.caption).foregroundStyle(.green)
                    }
                    Text(L("%@%%", String(level))).foregroundStyle(Color.primary)
                    // The battery is as old as the last message from the watch.
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        if snapshot.date.timeIntervalSinceNow < -120 {
                            Text("· " + Format.ago(snapshot.date))
                        }
                    }
                }
                .accessibilityElement()
                .accessibilityLabel(L("Battery"))
                .accessibilityValue(L("%@%%", String(level)) + (snapshot.isCharging ? ", " + L("Charging") : "")
                    + ", " + Format.ago(snapshot.date))
            }
            Spacer()
            if isDemo {
                Text(L("Sample data, not real measurements"))
            } else {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    let measured = snapshot.measured ?? snapshot.date
                    Text(measured.timeIntervalSinceNow > -60
                        ? L("Updated just now") : L("Updated %@", Format.ago(measured)))
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .padding(.horizontal, 4)
    }

    private func batteryIcon(_ level: Int) -> String {
        switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
#endif
