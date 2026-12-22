import Foundation

/// Something the user may want to be told about.
public enum WatchAlert: Equatable, Sendable {
    case lowBattery(level: Int)
    case goalReached(calories: Int)
}

/// Decides when to alert, and remembers it so that no alert comes twice.
public struct AlertRules: Codable, Equatable, Sendable {
    static let lowLevel = 20
    /// The battery must recover to this level before it can be announced as low again.
    static let recoveredLevel = 30
    /// Older messages say nothing about now.
    static let maximumAge: TimeInterval = 3600

    private var batteryAnnounced = false
    private var goalDay: Date?

    public init() {}

    public mutating func alerts(
        sent: Date, battery: Int?, isCharging: Bool, measured: Date?, move: Double?, goal: Double?,
        now: Date = Date(), calendar: Calendar = .current
    ) -> [WatchAlert] {
        guard now.timeIntervalSince(sent) <= Self.maximumAge else { return [] }
        var alerts: [WatchAlert] = []
        if let battery {
            if isCharging || battery >= Self.recoveredLevel {
                batteryAnnounced = false
            } else if battery <= Self.lowLevel, !batteryAnnounced {
                batteryAnnounced = true
                alerts.append(.lowBattery(level: battery))
            }
        }
        // Values measured yesterday must not complete today's goal.
        if let measured, calendar.isDate(measured, inSameDayAs: now), let move, let goal, goal > 0,
           move >= goal, goalDay.map({ calendar.isDate($0, inSameDayAs: now) }) != true {
            goalDay = now
            alerts.append(.goalReached(calories: Int(move)))
        }
        return alerts
    }
}
