#if os(iOS)
import Foundation
import WatchCore

#if DEBUG
extension WatchSnapshot {
    /// Made-up values for checking the layout in the Simulator (launch with `-demo YES`).
    /// `-partial YES` leaves out what some watches do not measure.
    static var demo: WatchSnapshot {
        var demo = fullDemo
        if UserDefaults.standard.bool(forKey: "partial") {
            demo.summary.ecg = nil
            demo.summary.noise = nil
            demo.summary.daylight = nil
            demo.summary.workouts = []
            demo.summary.wristTemperature = nil
            demo.summary.cardioFitness = nil
            demo.summary.walkingHeartRate = nil
        }
        // `-alerts YES` has a low battery and a completed move goal.
        if UserDefaults.standard.bool(forKey: "alerts") {
            demo.batteryLevel = 18
            demo.measured = Date()
            demo.summary.move = .init(value: 520, goal: 500)
        }
        // `-nosleep YES` shows a night without the watch.
        if UserDefaults.standard.bool(forKey: "nosleep") { demo.summary.sleep = nil }
        // `-charging YES` shows the watch on its charger.
        if UserDefaults.standard.bool(forKey: "charging") {
            demo.isCharging = true
            demo.batteryLevel = 45
        }
        return demo
    }

    private static var fullDemo: WatchSnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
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
                deepSleep: 3900, remSleep: 5700, awake: 1500,
                history: (0..<30).compactMap { ago in
                    // Days 4 and 17 are missing, as if the watch was not worn.
                    guard ago != 4, ago != 17 else { return nil }
                    let day = calendar.date(byAdding: .day, value: -ago, to: today)!
                    let wave = Double((ago * 37) % 10)
                    let bedtime = day + (wave * 12 - 40) * 60
                    let hours = 6.3 + Double((ago * 23) % 8) / 4
                    return HealthDay(
                        date: day, steps: 5200 + wave * 560, sleep: hours * 3600,
                        restingHeartRate: 56 + Double((ago * 13) % 7),
                        bedtime: bedtime, wakeTime: bedtime + (hours + 0.3) * 3600)
                },
                workouts: [.init(
                    id: UUID(), name: "Running", start: Date() - 90000, duration: 1920, calories: 301)]),
            batteryLevel: 83)
    }
}
#endif
#endif
