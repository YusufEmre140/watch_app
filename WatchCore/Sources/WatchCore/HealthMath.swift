import Foundation

/// The values measured within one hour.
public struct HourlyRange: Identifiable, Equatable, Codable, Sendable {
    public let hour: Date
    public let low: Int
    public let high: Int
    public let average: Int
    public var id: Date { hour }

    public init(hour: Date, low: Int, high: Int, average: Int) {
        self.hour = hour
        self.low = low
        self.high = high
        self.average = average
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
                let average = group.reduce(0) { $0 + $1.value } / Double(group.count)
                return HourlyRange(
                    hour: hour, low: values.min() ?? 0, high: values.max() ?? 0,
                    average: Int(average.rounded()))
            }
            .sorted { $0.hour < $1.hour }
    }

    /// Splits the hours wherever one is missing, so a line is not drawn across a gap.
    public static func withoutGaps(_ ranges: [HourlyRange]) -> [[HourlyRange]] {
        ranges.reduce(into: []) { parts, range in
            if let last = parts.last?.last, range.hour.timeIntervalSince(last.hour) <= 3600 {
                parts[parts.count - 1].append(range)
            } else {
                parts.append([range])
            }
        }
    }

    /// Replaces every group of neighbouring values with their average, to send fewer of them.
    public static func averaged(_ values: [Double], groupSize: Int) -> [Int] {
        let size = max(groupSize, 1)
        return stride(from: 0, to: values.count, by: size).map { start in
            let group = values[start..<min(start + size, values.count)]
            return Int((group.reduce(0, +) / Double(group.count)).rounded())
        }
    }

    /// The sum of the values of each day.
    public static func dailyTotals(
        _ samples: [(date: Date, value: Double)], calendar: Calendar = .current
    ) -> [Date: Double] {
        Dictionary(grouping: samples) { calendar.startOfDay(for: $0.date) }
            .mapValues { $0.reduce(0) { $0 + $1.value } }
    }

    /// Time asleep per night, under the day the night ends on. A night runs from 6 pm to 6 pm.
    public static func sleepPerNight(
        _ intervals: [DateInterval], calendar: Calendar = .current
    ) -> [Date: TimeInterval] {
        Dictionary(grouping: intervals) { calendar.startOfDay(for: $0.start + 6 * 3600) }
            .mapValues(coveredTime)
    }

    /// The nights whose sleep may be shown, best first. A night runs from 6 pm to 6 pm. Until 6 am
    /// the new night has often not been slept yet, so the one before it may be shown instead.
    public static func nightsToShow(at now: Date, calendar: Calendar = .current) -> [DateInterval] {
        let today = calendar.startOfDay(for: now)
        let days = calendar.component(.hour, from: now) < 6 ? [0, -1] : [0]
        return days.compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
            .map { DateInterval(start: $0 - 6 * 3600, duration: 24 * 3600) }
    }

    /// The longest sleep of each night, under the day the night ends on. Waking up for less than an
    /// hour does not end it, but an afternoon nap is not part of it.
    public static func mainSleepPerNight(
        _ intervals: [DateInterval], calendar: Calendar = .current
    ) -> [Date: DateInterval] {
        Dictionary(grouping: intervals) { calendar.startOfDay(for: $0.start + 6 * 3600) }
            .compactMapValues { night in
                var blocks: [DateInterval] = []
                for interval in night.sorted(by: { $0.start < $1.start }) {
                    if let last = blocks.last, interval.start.timeIntervalSince(last.end) < 3600 {
                        blocks[blocks.count - 1] = DateInterval(
                            start: last.start, end: max(last.end, interval.end))
                    } else {
                        blocks.append(interval)
                    }
                }
                return blocks.max { $0.duration < $1.duration }
            }
    }

    /// Whether a sleep that began at the given time may still be shown as the last one.
    public static func isLastSleep(from start: Date, at now: Date, calendar: Calendar = .current) -> Bool {
        nightsToShow(at: now, calendar: calendar).contains { start >= $0.start && start < $0.end }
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
