#if os(iOS)
import SwiftUI
import WatchCore

/// Numbers and dates in the language chosen in the app.
@MainActor
enum Format {
    private static var locale: Locale { AppLanguage.shared.locale }

    static func number(_ value: Double, digits: Int = 0) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(locale))
    }

    static func duration(_ seconds: TimeInterval) -> String {
        Duration.seconds(seconds).formatted(
            .units(allowed: [.hours, .minutes], width: .abbreviated).locale(locale))
    }

    static func ago(_ date: Date) -> String {
        date.formatted(.relative(presentation: .named).locale(locale))
    }

    static func dayAndTime(_ date: Date) -> String {
        date.formatted(.dateTime.day().month().hour().minute().locale(locale))
    }

    static func times(_ range: Range<Date>) -> String {
        range.formatted(Date.IntervalFormatStyle(date: .omitted, time: .shortened, locale: locale))
    }
}

struct ActivityCard: View {
    let data: HealthSummary

    var body: some View {
        Card(title: "Activity today", icon: "figure.walk", color: .move) {
            if let move = data.move, let exercise = data.exercise, let stand = data.stand {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 24) { rings(move, exercise, stand) }
                    VStack(alignment: .leading, spacing: 16) { rings(move, exercise, stand) }
                }
            }
            if data.move == nil, data.steps == nil {
                Text(L("No data from today yet")).foregroundStyle(.secondary)
            }
            StatGrid {
                if let steps = data.steps { Stat(title: "Steps", value: Format.number(steps)) }
                if let distance = data.distance {
                    Stat(title: "Distance", value: Format.number(distance, digits: 2), unit: "km")
                }
                if let flights = data.flights { Stat(title: "Floors", value: Format.number(flights)) }
                if let daylight = data.daylight {
                    Stat(title: "Daylight", value: Format.duration(daylight * 60))
                }
            }
        }
    }

    @ViewBuilder
    private func rings(
        _ move: HealthSummary.Ring, _ exercise: HealthSummary.Ring, _ stand: HealthSummary.Ring
    ) -> some View {
        ActivityRings(move: move, exercise: exercise, stand: stand)
            .frame(width: 136, height: 136)
        VStack(alignment: .leading, spacing: 10) {
            goal("Move", move, "kcal", .move)
            goal("Exercise", exercise, L("min"), .exercise)
            goal("Stand", stand, L("h"), .stand)
        }
    }

    private func goal(
        _ title: String, _ ring: HealthSummary.Ring, _ unit: String, _ color: Color
    ) -> some View {
        Stat(title: title, value: String(Int(ring.value)), unit: "/ \(Int(ring.goal)) \(unit)", color: color)
    }
}

struct HeartCard: View {
    let data: HealthSummary

    var body: some View {
        Card(title: "Heart rate", icon: "heart.fill", color: .accentColor,
             detail: data.heartRate.map { Format.ago($0.date) }) {
            if let rate = data.heartRate {
                Measurement(value: Format.number(rate.value), unit: L("bpm"), isLarge: true)
            }
            if !data.heartRateToday.isEmpty {
                HourlyRangeChart(ranges: data.heartRateToday, unit: L("bpm"), color: .accentColor)
            }
            StatGrid {
                if let resting = data.restingHeartRate {
                    Stat(title: "Resting", value: Format.number(resting.value), unit: L("bpm"))
                }
                if let walking = data.walkingHeartRate {
                    Stat(title: "While walking", value: Format.number(walking.value), unit: L("bpm"))
                }
                if let variability = data.heartRateVariability {
                    Stat(title: "Variability", value: Format.number(variability.value), unit: "ms")
                }
                if let fitness = data.cardioFitness {
                    Stat(title: "Fitness", value: Format.number(fitness.value, digits: 1), unit: "VO₂")
                }
            }
        }
    }

    static func hasContent(_ data: HealthSummary) -> Bool {
        data.heartRate != nil || data.restingHeartRate != nil || data.heartRateVariability != nil
    }
}

struct SleepCard: View {
    let data: HealthSummary
    let total: TimeInterval

    private struct Stage {
        let title: String
        let time: TimeInterval
        let color: Color
    }

    /// Sleep that is neither deep nor REM is shown as core sleep, so the parts add up.
    private var stages: [Stage] {
        guard let deep = data.deepSleep, let rem = data.remSleep else { return [] }
        return [
            Stage(title: "Deep", time: deep, color: .indigo),
            Stage(title: "Core", time: max(total - deep - rem, 0), color: .indigo.opacity(0.68)),
            Stage(title: "REM", time: rem, color: .indigo.opacity(0.42)),
            Stage(title: "Awake", time: data.awake ?? 0, color: .orange),
        ].filter { $0.time > 0 }
    }

    var body: some View {
        Card(title: "Last sleep", icon: "moon.fill", color: .indigo, detail: times) {
            Measurement(value: Format.duration(total), isLarge: true)
            if !stages.isEmpty {
                GeometryReader { space in
                    let all = stages.map(\.time).reduce(0, +)
                    let width = space.size.width - CGFloat(stages.count - 1) * 2
                    HStack(spacing: 2) {
                        ForEach(stages, id: \.title) { stage in
                            stage.color.frame(width: max(width * stage.time / all, 2))
                        }
                    }
                }
                .frame(height: 14)
                .clipShape(.capsule)
                .accessibilityHidden(true)
                StatGrid(columns: stages.count == 4 ? 2 : nil) {
                    ForEach(stages, id: \.title) { stage in
                        Stat(title: stage.title, value: Format.duration(stage.time), color: stage.color)
                    }
                }
            }
            if !data.sleepHeartRate.isEmpty { SleepHeartRateChart(hours: data.sleepHeartRate) }
        }
    }

    private var times: String? {
        guard let start = data.sleepStart, let end = data.sleepEnd, start < end else { return nil }
        return Format.times(start..<end)
    }
}

struct BodyCard: View {
    let data: HealthSummary

    var body: some View {
        Card(title: "Body", icon: "lungs.fill", color: .teal) {
            StatGrid {
                if let oxygen = data.bloodOxygen {
                    Stat(title: "Blood oxygen", value: L("%@%%", Format.number(oxygen.value * 100)))
                }
                if let breathing = data.respiratoryRate {
                    Stat(title: "Breathing", value: Format.number(breathing.value, digits: 1), unit: L("/min"))
                }
                if let temperature = data.wristTemperature {
                    Stat(title: "Wrist", value: Format.number(temperature.value, digits: 1), unit: "°C")
                }
            }
        }
    }

    static func hasContent(_ data: HealthSummary) -> Bool {
        data.bloodOxygen != nil || data.respiratoryRate != nil || data.wristTemperature != nil
    }
}

struct SoundCard: View {
    let noise: HealthSummary.Reading
    let today: [HourlyRange]

    var body: some View {
        Card(title: "Sound around you", icon: "ear.fill", color: .orange, detail: Format.ago(noise.date)) {
            Measurement(value: Format.number(noise.value), unit: "dB", isLarge: true)
            if !today.isEmpty { HourlyRangeChart(ranges: today, unit: "dB", color: .orange) }
        }
    }
}

struct ECGCard: View {
    let ecg: HealthSummary.ECG

    var body: some View {
        Card(title: "Last ECG", icon: "waveform.path.ecg", color: .accentColor,
             detail: Format.dayAndTime(ecg.date)) {
            Text(L(ecg.result)).font(.system(.title2, design: .rounded, weight: .bold))
            if !ecg.microvolts.isEmpty { ECGChart(ecg: ecg) }
            if let rate = ecg.heartRate {
                Stat(title: "Average", value: Format.number(rate), unit: L("bpm"))
            }
            Text(L("This is not a diagnosis.")).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

struct WorkoutsCard: View {
    let workouts: [HealthSummary.Workout]

    var body: some View {
        Card(title: "Recent workouts", icon: "figure.run", color: .exercise) {
            ForEach(workouts) { workout in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L(workout.name))
                        Text(Format.dayAndTime(workout.start)).font(.footnote).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Format.duration(workout.duration)).fontWeight(.semibold)
                        if let calories = workout.calories {
                            Text(Format.number(calories) + " kcal").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
                if workout.id != workouts.last?.id { Divider() }
            }
        }
    }
}
#endif
