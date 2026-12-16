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
    var sleep: TimeInterval?
    var deepSleep: TimeInterval?
    var remSleep: TimeInterval?
    var workouts: [Workout] = []
}

/// What the watch app sends to the iPhone app.
struct WatchSnapshot: Codable {
    var summary = HealthSummary()
    var batteryLevel: Int?
    var isCharging = false
    var isLive = false
    /// Live updates leave out the ECG recording, which is large and does not change.
    var omitsECG = false
    var date = Date()

    static let contextKey = "snapshot"
}

/// What the iPhone app can ask of the watch app.
enum WatchCommand: String {
    case refresh, stopLive
    static let key = "command"
}
