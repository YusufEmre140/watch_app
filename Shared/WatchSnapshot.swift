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
    /// One day of the history. Sleep is the night that ended on this day.
    struct Day: Codable {
        let date: Date
        var steps: Double?
        var sleep: TimeInterval?
        var restingHeartRate: Double?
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
    var history: [Day] = []
    var workouts: [Workout] = []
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
