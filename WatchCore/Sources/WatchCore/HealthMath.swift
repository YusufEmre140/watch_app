import Foundation

/// Lowest and highest heart rate measured within one hour.
public struct HourlyRange: Identifiable, Equatable, Codable, Sendable {
    public let hour: Date
    public let low: Int
    public let high: Int
    public var id: Date { hour }

    public init(hour: Date, low: Int, high: Int) {
        self.hour = hour
        self.low = low
        self.high = high
    }
}

public enum HealthMath {
    /// Health samples carry the model of the device that recorded them.
    public static func recorded(by model: String, sourceModel: String?, deviceModel: String?) -> Bool {
        sourceModel == model || deviceModel == model
    }

    /// Hours without a measurement are left out, so a chart never invents values.
    public static func hourlyRanges(
        _ samples: [(date: Date, value: Double)], calendar: Calendar = .current
    ) -> [HourlyRange] {
        Dictionary(grouping: samples) { calendar.dateInterval(of: .hour, for: $0.date)?.start ?? $0.date }
            .map { hour, group in
                let values = group.map { Int($0.value.rounded()) }
                return HourlyRange(hour: hour, low: values.min() ?? 0, high: values.max() ?? 0)
            }
            .sorted { $0.hour < $1.hour }
    }

    /// Replaces every group of neighbouring values with their average, to send fewer of them.
    public static func averaged(_ values: [Double], groupSize: Int) -> [Int] {
        let size = max(groupSize, 1)
        return stride(from: 0, to: values.count, by: size).map { start in
            let group = values[start..<min(start + size, values.count)]
            return Int((group.reduce(0, +) / Double(group.count)).rounded())
        }
    }

    /// Total time covered by the intervals, counting overlapping time once.
    public static func coveredTime(_ intervals: [DateInterval]) -> TimeInterval {
        var total: TimeInterval = 0
        var end = Date.distantPast
        for interval in intervals.sorted(by: { $0.start < $1.start }) where interval.end > end {
            total += interval.end.timeIntervalSince(max(interval.start, end))
            end = interval.end
        }
        return total
    }
}
