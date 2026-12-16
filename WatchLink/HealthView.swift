#if os(iOS)
import Charts
import SwiftUI
import WatchCore

struct HealthView: View {
    @State private var receiver = WatchReceiver()
    @State private var isStartingLive = false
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
                    summaryList(snapshot)
                } else {
                    ContentUnavailableView {
                        Label("Waiting for Your Watch", systemImage: "applewatch.radiowaves.left.and.right")
                    } description: {
                        Text(receiver.errorMessage ?? (receiver.isWatchAppInstalled
                            ? "Open WatchLink on your watch and allow access to your health data."
                            : "Install WatchLink on your watch first."))
                    } actions: {
                        if receiver.isWatchAppInstalled { liveButton(isLive: false) }
                    }
                }
            }
            .navigationTitle("Health")
        }
        .onAppear {
            #if DEBUG
            if isDemo { return receiver.show(.demo) }
            #endif
            receiver.start()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { receiver.requestUpdate() }
        }
    }

    private func liveButton(isLive: Bool) -> some View {
        Button(isLive ? "Stop Live Heart Rate" : "Start Live Heart Rate") {
            if isLive { return receiver.stopLive() }
            isStartingLive = true
            Task {
                await receiver.startLive()
                isStartingLive = false
            }
        }
        .disabled(isStartingLive)
    }

    private func summaryList(_ snapshot: WatchSnapshot) -> some View {
        let data = snapshot.summary
        return List {
            if isDemo {
                Section { Label("Sample data, not real measurements", systemImage: "info.circle") }
            }
            if let message = receiver.errorMessage {
                Section { Label(message, systemImage: "exclamationmark.triangle") }
            }
            Section {
                row("Battery", snapshot.isCharging ? "battery.100percent.bolt" : "battery.75percent",
                    snapshot.batteryLevel.map { "\($0)%" })
                LabeledContent {
                    Text(snapshot.date, format: .dateTime.day().month().hour().minute().second())
                        .monospacedDigit()
                } label: {
                    Label("Received", systemImage: "arrow.down.circle")
                }
                // Live mode ends if the watch goes out of reach, so do not claim it is still on.
                liveButton(isLive: snapshot.isLive && (receiver.isReachable || isDemo))
            } header: {
                Text("Your watch")
            } footer: {
                Text("Live mode stops after 10 minutes to protect the watch's battery. To update without it, open WatchLink on the watch.")
            }
            Section("Activity today") {
                if let move = data.move, let exercise = data.exercise, let stand = data.stand {
                    ActivityRings(move: move, exercise: exercise, stand: stand)
                }
                row("Steps", "figure.walk", data.steps.map { number($0) })
                row("Distance", "map", data.distance.map { number($0, digits: 2) + " km" })
                row("Flights climbed", "figure.stairs", data.flights.map { number($0) })
            }
            Section("Heart") {
                reading("Heart rate", "heart.fill", data.heartRate) { number($0) + " bpm" }
                if !data.heartRateToday.isEmpty { HeartRateChart(ranges: data.heartRateToday) }
                reading("Resting heart rate", "heart", data.restingHeartRate) { number($0) + " bpm" }
                reading("Heart rate variability", "waveform.path.ecg", data.heartRateVariability) {
                    number($0) + " ms"
                }
                reading("Cardio fitness", "figure.run", data.cardioFitness) {
                    number($0, digits: 1) + " VO₂ max"
                }
            }
            Section("Sleep last night") {
                row("Asleep", "bed.double.fill", data.sleep.map(duration))
                row("Deep", "moon.zzz", data.deepSleep.map(duration))
                row("REM", "moon.stars", data.remSleep.map(duration))
            }
            Section("Body") {
                reading("Blood oxygen", "lungs", data.bloodOxygen) { number($0 * 100) + "%" }
                reading("Respiratory rate", "wind", data.respiratoryRate) {
                    number($0, digits: 1) + " breaths/min"
                }
                reading("Wrist temperature", "thermometer.medium", data.wristTemperature) {
                    number($0, digits: 1) + " °C"
                }
            }
            Section("Recent workouts") {
                if data.workouts.isEmpty { Text("No workouts").foregroundStyle(.secondary) }
                ForEach(data.workouts) { workout in
                    LabeledContent {
                        VStack(alignment: .trailing) {
                            Text(duration(workout.duration))
                            if let calories = workout.calories { Text(number(calories) + " kcal").font(.caption) }
                        }
                    } label: {
                        Text(workout.name)
                        Text(workout.start, format: .dateTime.day().month().hour().minute())
                    }
                }
            }
            Section {
            } footer: {
                Text("Measured and sent by your watch. If everything is missing, allow access on the watch under Settings, Health, Apps, WatchLink.")
            }
        }
        .refreshable { receiver.requestUpdate() }
    }

    private func row(_ title: String, _ icon: String, _ value: String?) -> some View {
        LabeledContent {
            Text(value ?? "No data").monospacedDigit()
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private func reading(
        _ title: String, _ icon: String, _ reading: HealthSummary.Reading?, format: (Double) -> String
    ) -> some View {
        LabeledContent {
            VStack(alignment: .trailing) {
                Text(reading.map { format($0.value) } ?? "No data").monospacedDigit()
                if let date = reading?.date {
                    Text(date, format: .relative(presentation: .named)).font(.caption)
                }
            }
        } label: {
            Label(title, systemImage: icon)
        }
    }

    private func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)))
    }

    private func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated))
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
                legend("Exercise", exercise, "min", .green)
                legend("Stand", stand, "h", .cyan)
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
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text("\(Int(ring.value)) / \(Int(ring.goal)) \(unit)").monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Each bar spans the lowest and highest heart rate of one hour. Touch a bar for its values.
private struct HeartRateChart: View {
    let ranges: [HourlyRange]
    @State private var selectedDate: Date?

    private var selected: HourlyRange? {
        selectedDate.flatMap { date in
            ranges.first { date >= $0.hour && date < $0.hour + 3600 }
        }
    }

    var body: some View {
        let day = Calendar.current.startOfDay(for: ranges[0].hour)
        VStack(alignment: .leading, spacing: 8) {
            Text(caption).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Chart(ranges) { range in
                BarMark(
                    x: .value("Hour", range.hour + 1800),
                    // A single measurement still gets a visible mark.
                    yStart: .value("Lowest", Double(range.low) - (range.low == range.high ? 1 : 0)),
                    yEnd: .value("Highest", Double(range.high) + (range.low == range.high ? 1 : 0)),
                    width: 6)
                .cornerRadius(3)
                .foregroundStyle(.red.opacity(selected == nil || selected == range ? 1 : 0.35))
                .accessibilityLabel(range.hour.formatted(.dateTime.hour()))
                .accessibilityValue("\(range.low) to \(range.high) beats per minute")
            }
            .chartXScale(domain: day...(day + 86400))
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour())
                }
            }
            .chartXSelection(value: $selectedDate)
            .frame(height: 150)
        }
        .padding(.vertical, 4)
    }

    private var caption: String {
        guard let selected else { return "Today by hour, lowest to highest (bpm)" }
        let hour = selected.hour.formatted(date: .omitted, time: .shortened)
        return "From \(hour): \(selected.low)–\(selected.high) bpm"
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
                    .init(hour: today + Double($0.0) * 3600, low: $0.1, high: $0.2)
                },
                restingHeartRate: .init(value: 57, date: Date() - 3600),
                heartRateVariability: .init(value: 48, date: Date() - 7200),
                bloodOxygen: .init(value: 0.97, date: Date() - 5400),
                respiratoryRate: .init(value: 14.5, date: Date() - 30000),
                wristTemperature: .init(value: 35.8, date: Date() - 30000),
                cardioFitness: .init(value: 43.2, date: Date() - 200000),
                steps: 7384, distance: 5.42, flights: 6,
                sleep: 26100, deepSleep: 3900, remSleep: 5700,
                workouts: [.init(
                    id: UUID(), name: "Running", start: Date() - 90000, duration: 1920, calories: 301)]),
            batteryLevel: 83, isLive: true)
    }
}
#endif
#endif
