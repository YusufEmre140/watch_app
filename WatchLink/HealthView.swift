#if os(iOS)
import SwiftUI
import WatchCore

struct HealthView: View {
    @State private var receiver = WatchReceiver()
    @Environment(\.scenePhase) private var scenePhase

    private var isDemo: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "demo")
        #else
        false
        #endif
    }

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
        .onAppear {
            #if DEBUG
            if isDemo { return receiver.show(.demo) }
            #endif
            receiver.start()
        }
        .onChange(of: AppLanguage.shared.code) { receiver.requestUpdate() }
        .task(id: scenePhase) {
            while scenePhase == .active && !isDemo && !Task.isCancelled {
                receiver.requestUpdate()
                try? await Task.sleep(for: WatchReceiver.requestInterval)
            }
        }
    }

    private func dashboard(_ snapshot: WatchSnapshot) -> some View {
        let data = snapshot.summary
        return ScrollView {
            VStack(spacing: 14) {
                status(snapshot)
                ActivityCard(data: data)
                if HeartCard.hasContent(data) { HeartCard(data: data) }
                if let sleep = data.sleep, sleep > 0 { SleepCard(data: data, total: sleep) }
                if BodyCard.hasContent(data) { BodyCard(data: data) }
                if let noise = data.noise { SoundCard(noise: noise, today: data.noiseToday) }
                if let ecg = data.ecg { ECGCard(ecg: ecg) }
                if !data.workouts.isEmpty { WorkoutsCard(workouts: data.workouts) }
                Text(L("Values your watch has not measured are left out. If one is missing, check its access on the watch under Settings, Health, Apps, Pulsera."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.top, 4)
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
                Label(L("%@%%", String(level)), systemImage: batteryIcon(level, snapshot.isCharging))
                    .foregroundStyle(level <= 20 && !snapshot.isCharging ? AnyShapeStyle(.red) : AnyShapeStyle(.primary))
                    .accessibilityLabel(L("Battery") + " " + L("%@%%", String(level)))
            }
            Spacer()
            if isDemo {
                Text(L("Sample data, not real measurements"))
            } else {
                TimelineView(.periodic(from: .now, by: 20)) { _ in
                    Text(snapshot.date.timeIntervalSinceNow > -60
                        ? L("Updated just now") : L("Updated %@", Format.ago(snapshot.date)))
                }
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
        .monospacedDigit()
        .padding(.horizontal, 4)
    }

    private func batteryIcon(_ level: Int, _ isCharging: Bool) -> String {
        if isCharging { return "battery.100percent.bolt" }
        return switch level {
        case ..<13: "battery.0percent"
        case ..<38: "battery.25percent"
        case ..<63: "battery.50percent"
        case ..<88: "battery.75percent"
        default: "battery.100percent"
        }
    }
}
#endif
