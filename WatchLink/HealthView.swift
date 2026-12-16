#if os(iOS)
import SwiftUI
import WatchCore

struct HealthView: View {
    @State private var receiver = WatchReceiver()
    @Environment(\.scenePhase) private var scenePhase

    private var locale: Locale { AppLanguage.shared.locale }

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
                    summaryList(snapshot)
                } else {
                    ContentUnavailableView {
                        Label(L("Waiting for Your Watch"), systemImage: "applewatch.radiowaves.left.and.right")
                    } description: {
                        Text(L(receiver.isWatchAppInstalled
                            ? "Open Pulsera on your watch and allow access to your health data."
                            : "Install Pulsera on your watch first."))
                    }
                }
            }
            .navigationTitle(L("Health"))
            .toolbar { LanguageMenu() }
        }
        .onAppear {
            #if DEBUG
            if isDemo {
                var demo = WatchSnapshot.demo
                // `-partial YES` leaves out what some watches do not measure.
                if UserDefaults.standard.bool(forKey: "partial") {
                    demo.summary.ecg = nil
                    demo.summary.noise = nil
                    demo.summary.daylight = nil
                    demo.summary.workouts = []
                    demo.summary.wristTemperature = nil
                    demo.summary.cardioFitness = nil
                    demo.summary.walkingHeartRate = nil
                }
                return receiver.show(demo)
            }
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

    private func summaryList(_ snapshot: WatchSnapshot) -> some View {
        let data = snapshot.summary
        return List {
            if isDemo {
                Section { Label(L("Sample data, not real measurements"), systemImage: "info.circle") }
            }
            Section {
                row("Battery", snapshot.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                    snapshot.batteryLevel.map { L("%@%%", String($0)) })
                LabeledContent {
                    Text(snapshot.date.formatted(
                        .dateTime.day().month().hour().minute().second().locale(locale)))
                        .monospacedDigit()
                } label: {
                    Label(L("Received"), systemImage: "arrow.down.circle")
                }
            } header: {
                Text(L("Your watch"))
            } footer: {
                Text(L("New values arrive by themselves: every minute while Pulsera is open on the watch, and from time to time in the background. For the newest values, open it on the watch."))
            }
            Section(L("Activity today")) {
                if let move = data.move, let exercise = data.exercise, let stand = data.stand {
                    ActivityRings(move: move, exercise: exercise, stand: stand)
                }
                row("Steps", "figure.walk", data.steps.map { number($0) })
                row("Distance", "map", data.distance.map { number($0, digits: 2) + " km" })
                row("Flights climbed", "figure.stairs", data.flights.map { number($0) })
                row("Time in daylight", "sun.max", data.daylight.map { duration($0 * 60) })
            }
            Section(L("Heart")) {
                reading("Heart rate", "heart.fill", data.heartRate) { L("%@ bpm", number($0)) }
                if !data.heartRateToday.isEmpty { 
                    HourlyRangeChart(ranges: data.heartRateToday, unit: L("bpm"), color: .red)
                }
                reading("Walking heart rate", "figure.walk.motion", data.walkingHeartRate) {
                    L("%@ bpm", number($0))
                }
                reading("Resting heart rate", "heart", data.restingHeartRate) { L("%@ bpm", number($0)) }
                reading("Heart rate variability", "waveform.path.ecg", data.heartRateVariability) {
                    number($0) + " ms"
                }
                reading("Cardio fitness", "figure.run", data.cardioFitness) {
                    number($0, digits: 1) + " VO₂ max"
                }
            }
            if let ecg = data.ecg {
                Section {
                    LabeledContent {
                        VStack(alignment: .trailing) {
                            Text(L(ecg.result))
                            if let rate = ecg.heartRate { Text(L("%@ bpm", number(rate))).font(.caption) }
                        }
                    } label: {
                        Label(L("Result"), systemImage: "waveform.path.ecg.rectangle")
                        Text(ecg.date.formatted(
                            .dateTime.day().month().year().hour().minute().locale(locale)))
                    }
                    if !ecg.microvolts.isEmpty { ECGChart(ecg: ecg) }
                } header: {
                    Text(L("Last ECG"))
                } footer: {
                    Text(L("Record an ECG with the ECG app on your watch, then open Pulsera there. This is not a diagnosis."))
            }
            }
            if data.noise != nil {
                Section(L("Sound around you")) {
                    reading("Sound level", "ear", data.noise) { number($0) + " dB" }
                    if !data.noiseToday.isEmpty {
                        HourlyRangeChart(ranges: data.noiseToday, unit: "dB", color: .orange)
                    }
                }
            }
            if data.sleep != nil {
                Section(L("Last sleep")) {
                    if let start = data.sleepStart, let end = data.sleepEnd, start < end {
                        row("Time asleep", "clock", (start..<end).formatted(
                            Date.IntervalFormatStyle(
                                date: .abbreviated, time: .shortened, locale: locale)))
                    }
                    row("Asleep", "bed.double.fill", data.sleep.map(duration))
                    row("Deep", "moon.zzz", data.deepSleep.map(duration))
                    row("REM", "moon.stars", data.remSleep.map(duration))
                    if !data.sleepHeartRate.isEmpty {
                        SleepHeartRateChart(hours: data.sleepHeartRate)
                    }
                }
            }
            if data.bloodOxygen != nil || data.respiratoryRate != nil || data.wristTemperature != nil {
                Section(L("Body")) {
                    reading("Blood oxygen", "lungs", data.bloodOxygen) { L("%@%%", number($0 * 100)) }
                    reading("Respiratory rate", "wind", data.respiratoryRate) {
                        L("%@ breaths/min", number($0, digits: 1))
                    }
                    reading("Wrist temperature", "thermometer.medium", data.wristTemperature) {
                        number($0, digits: 1) + " °C"
                    }
                }
            }
            if !data.workouts.isEmpty {
                Section(L("Recent workouts")) {
                    ForEach(data.workouts) { workout in
                        LabeledContent {
                            VStack(alignment: .trailing) {
                                Text(duration(workout.duration))
                                if let calories = workout.calories { Text(number(calories) + " kcal").font(.caption) }
                            }
                        } label: {
                            Text(L(workout.name))
                            Text(workout.start.formatted(.dateTime.day().month().hour().minute().locale(locale)))
                        }
                    }
                }
            }
            Section {
            } footer: {
                Text(L("Measured and sent by your watch. Values it has not measured are left out. If one is missing, check its access on the watch under Settings, Health, Apps, Pulsera."))
            }
        }
        .refreshable { receiver.requestUpdate() }
    }

    /// Values the watch has not measured are left out, here and in `reading`.
    @ViewBuilder
    private func row(_ title: String, _ icon: String, _ value: String?) -> some View {
        if let value {
            LabeledContent {
                Text(value).monospacedDigit()
            } label: {
                Label(L(title), systemImage: icon)
            }
        }
    }

    @ViewBuilder
    private func reading(
        _ title: String, _ icon: String, _ reading: HealthSummary.Reading?, format: (Double) -> String
    ) -> some View {
        if let reading {
            LabeledContent {
                VStack(alignment: .trailing) {
                    Text(format(reading.value)).monospacedDigit()
                    Text(reading.date.formatted(.relative(presentation: .named).locale(locale)))
                        .font(.caption)
                }
            } label: {
                Label(L(title), systemImage: icon)
            }
        }
    }

    private func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    private func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }
}

private struct ActivityRings: View {
    let move: HealthSummary.Ring
    let exercise: HealthSummary.Ring
    let stand: HealthSummary.Ring

    var body: some View {
        HStack(spacing: 24) {
            ZStack {
                ring(move, .pink, inset: 0)
                ring(exercise, .green, inset: 15)
                ring(stand, .cyan, inset: 30)
            }
            .frame(width: 112, height: 112)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                legend("Move", move, "kcal", .pink)
                legend("Exercise", exercise, L("min"), .green)
                legend("Stand", stand, L("h"), .cyan)
            }
        }
        .padding(.vertical, 8)
    }

    private func ring(_ ring: HealthSummary.Ring, _ color: Color, inset: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: 12)
            Circle()
                .trim(from: 0, to: ring.goal > 0 ? min(ring.value / ring.goal, 1) : 0)
                .stroke(color, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(inset + 6)
    }

    private func legend(
        _ title: String, _ ring: HealthSummary.Ring, _ unit: String, _ color: Color
    ) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            VStack(alignment: .leading) {
                Text(L(title)).font(.caption).foregroundStyle(.secondary)
                Text("\(Int(ring.value)) / \(Int(ring.goal)) \(unit)").monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
private extension WatchSnapshot {
    /// Made-up values for checking the layout in the Simulator (launch with `-demo YES`).
    static var demo: WatchSnapshot {
        let today = Calendar.current.startOfDay(for: Date())
        let hours = [(0, 52, 60), (1, 50, 58), (2, 49, 57), (3, 50, 61), (7, 58, 92),
                     (8, 66, 104), (9, 64, 88), (11, 62, 96), (12, 70, 141), (13, 68, 99)]
        return WatchSnapshot(
            summary: HealthSummary(
                move: .init(value: 412, goal: 500), exercise: .init(value: 34, goal: 30),
                stand: .init(value: 9, goal: 12), heartRate: .init(value: 72, date: Date() - 240),
                heartRateToday: hours.map {
                    .init(hour: today + Double($0.0) * 3600, low: $0.1, high: $0.2, average: ($0.1 + $0.2) / 2)
                },
                restingHeartRate: .init(value: 57, date: Date() - 3600),
                walkingHeartRate: .init(value: 96, date: Date() - 4000),
                heartRateVariability: .init(value: 48, date: Date() - 7200),
                ecg: .init(
                    date: Date() - 260000, result: "Sinus rhythm", heartRate: 68,
                    microvolts: (0..<(30 * 128)).map { index in
                        let beat = Double(index % 112) / 112
                        func wave(_ at: Double, _ width: Double, _ height: Double) -> Double {
                            height * exp(-pow((beat - at) / width, 2))
                        }
                        return Int(wave(0.2, 0.03, 120) - wave(0.33, 0.01, 110) + wave(0.36, 0.012, 900)
                            - wave(0.39, 0.012, 220) + wave(0.6, 0.05, 240))
                    }),
                bloodOxygen: .init(value: 0.97, date: Date() - 5400),
                respiratoryRate: .init(value: 14.5, date: Date() - 30000),
                wristTemperature: .init(value: 35.8, date: Date() - 30000),
                cardioFitness: .init(value: 43.2, date: Date() - 200000),
                noise: .init(value: 63, date: Date() - 900),
                noiseToday: hours.map {
                    .init(hour: today + Double($0.0) * 3600, low: $0.1 - 15, high: $0.2 - 22,
                          average: ($0.1 + $0.2) / 2 - 18)
                },
                daylight: 74, steps: 7384, distance: 5.42, flights: 6,
                sleepStart: today + 600, sleepEnd: today + 27300, sleep: 26100,
                sleepHeartRate: [(0, 58, 71, 64), (1, 54, 63, 58), (2, 50, 58, 53), (3, 48, 55, 51),
                                 (4, 49, 66, 56), (5, 51, 60, 55), (6, 53, 69, 60), (7, 57, 74, 65)].map {
                    .init(hour: today + Double($0.0) * 3600, low: $0.1, high: $0.2, average: $0.3)
                },
                deepSleep: 3900, remSleep: 5700,
                workouts: [.init(
                    id: UUID(), name: "Running", start: Date() - 90000, duration: 1920, calories: 301)]),
            batteryLevel: 83)
    }
}
#endif
#endif
