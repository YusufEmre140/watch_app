import Foundation
import WatchCore

/// Health values measured by the watch. Nil means the watch has no such measurement.
struct HealthSummary: Codable {
    struct Ring: Codable {
        let value: Double
        let goal: Double
    }
    struct Reading: Codable {
        let value: Double
        let date: Date
    }
    struct ECG: Codable {
        static let samplesPerSecond = 128
        let date: Date
        /// English name of the result; translated when shown.
        let result: String
        let heartRate: Double?
        /// The recording in microvolts, 128 values per second.
        let microvolts: [Int]
    }
    struct Workout: Codable, Identifiable {
        let id: UUID
        let name: String
        let start: Date
        let duration: TimeInterval
        let calories: Double?
    }

    var move: Ring?
    var exercise: Ring?
    var stand: Ring?
    var heartRate: Reading?
    var heartRateToday: [HourlyRange] = []
    var restingHeartRate: Reading?
    var walkingHeartRate: Reading?
    var heartRateVariability: Reading?
    var ecg: ECG?
    var bloodOxygen: Reading?
    var respiratoryRate: Reading?
    var wristTemperature: Reading?
    var cardioFitness: Reading?
    var noise: Reading?
    var noiseToday: [HourlyRange] = []
    var daylight: Double?
    var steps: Double?
    var distance: Double?
    var flights: Double?
    var sleepStart: Date?
    var sleepEnd: Date?
    var sleep: TimeInterval?
    var sleepHeartRate: [HourlyRange] = []
    var deepSleep: TimeInterval?
    var remSleep: TimeInterval?
    /// Time awake between falling asleep and getting up.
    var awake: TimeInterval?
    /// The last seven days.
    var history: [HealthDay] = []
    var workouts: [Workout] = []
}

extension HealthSummary {
    /// Without the values that are out of date by now. The watch may not have sent anything since
    /// yesterday, and its numbers must not be shown as today's.
    func current(measured: Date, at now: Date = Date()) -> HealthSummary {
        var result = self
        if !Calendar.current.isDate(measured, inSameDayAs: now) {
            result.move = nil
            result.exercise = nil
            result.stand = nil
            result.steps = nil
            result.distance = nil
            result.flights = nil
            result.daylight = nil
            result.heartRateToday = []
            result.noiseToday = []
        }
        if let sleepStart, !HealthMath.isLastSleep(from: sleepStart, at: now) { result.sleep = nil }
        return result
    }
}

/// What the watch app sends to the iPhone app.
struct WatchSnapshot: Codable {
    var summary = HealthSummary()
    var batteryLevel: Int?
    var isCharging = false
    /// When this was sent.
    var date = Date()
    /// When the summary was read. Nil if only the battery could be read.
    var measured: Date?

    /// Version of the watch app, to tell whether the iPhone has updated it.
    var appVersion: String?

    static let contextKey = "snapshot"
}
