import Foundation

/// One day of the history. Sleep is the night that ended on this day.
public struct HealthDay: Codable, Equatable, Sendable {
    public let date: Date
    public var steps: Double?
    public var sleep: TimeInterval?
    public var restingHeartRate: Double?
    /// Start and end of the longest sleep of the night, without naps.
    public var bedtime: Date?
    public var wakeTime: Date?

    public init(
        date: Date, steps: Double? = nil, sleep: TimeInterval? = nil, restingHeartRate: Double? = nil,
        bedtime: Date? = nil, wakeTime: Date? = nil
    ) {
        self.date = date
        self.steps = steps
        self.sleep = sleep
        self.restingHeartRate = restingHeartRate
        self.bedtime = bedtime
        self.wakeTime = wakeTime
    }

    /// Adds new days to the stored ones. The watch forgets old days, so a missing value never
    /// replaces a stored one.
    public static func merge(
        _ stored: [HealthDay], with new: [HealthDay], keeping count: Int, calendar: Calendar = .current
    ) -> [HealthDay] {
        var days = Dictionary(
            stored.map { (calendar.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { _, last in last })
        for day in new {
            let key = calendar.startOfDay(for: day.date)
            let old = days[key]
            days[key] = HealthDay(
                date: key, steps: day.steps ?? old?.steps, sleep: day.sleep ?? old?.sleep,
                restingHeartRate: day.restingHeartRate ?? old?.restingHeartRate,
                bedtime: day.bedtime ?? old?.bedtime, wakeTime: day.wakeTime ?? old?.wakeTime)
        }
        return Array(days.values.sorted { $0.date < $1.date }.suffix(count))
    }

    /// The given number of days up to today, with empty ones where nothing is stored.
    public static func last(
        _ count: Int, of stored: [HealthDay], until now: Date, calendar: Calendar = .current
    ) -> [HealthDay] {
        let today = calendar.startOfDay(for: now)
        return (0..<count).reversed().compactMap { ago in
            guard let date = calendar.date(byAdding: .day, value: -ago, to: today) else { return nil }
            return stored.first { calendar.isDate($0.date, inSameDayAs: date) } ?? HealthDay(date: date)
        }
    }
}

/// How regular the bedtimes and wake times of several nights are.
public struct SleepSchedule: Equatable, Sendable {
    public struct Night: Equatable, Sendable {
        public let day: Date
        /// Hours after 6 pm of the evening before, so that a night never crosses zero.
        public let bedtime: Double
        public let wakeTime: Double
    }

    public let nights: [Night]
    public let averageBedtime: Double
    public let averageWakeTime: Double
    /// Average distance of the bedtimes from their average, in hours.
    public let bedtimeVariation: Double

    /// Nil with fewer than two nights, which say nothing about regularity.
    public init?(_ days: [HealthDay], calendar: Calendar = .current) {
        let nights: [Night] = days.compactMap { day in
            guard let bedtime = day.bedtime, let wakeTime = day.wakeTime else { return nil }
            let evening = calendar.startOfDay(for: day.date) - 6 * 3600
            return Night(
                day: day.date, bedtime: bedtime.timeIntervalSince(evening) / 3600,
                wakeTime: wakeTime.timeIntervalSince(evening) / 3600)
        }
        guard nights.count >= 2 else { return nil }
        func average(_ values: [Double]) -> Double { values.reduce(0, +) / Double(values.count) }
        self.nights = nights
        let averageBedtime = average(nights.map(\.bedtime))
        self.averageBedtime = averageBedtime
        averageWakeTime = average(nights.map(\.wakeTime))
        bedtimeVariation = average(nights.map { abs($0.bedtime - averageBedtime) })
    }
}
