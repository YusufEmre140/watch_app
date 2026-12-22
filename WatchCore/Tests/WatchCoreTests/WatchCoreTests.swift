import XCTest
@testable import WatchCore

final class WatchCoreTests: XCTestCase {
    func testTextIsTrimmedAndEmptyTextRejected() {
        XCTAssertEqual(GATTParser.text(Data("Apple Inc.\0".utf8)), "Apple Inc.")
        XCTAssertNil(GATTParser.text(Data()))
        XCTAssertNil(GATTParser.text(Data([0xFF, 0xFE])))
    }

    func testBatteryLevel() {
        XCTAssertEqual(GATTParser.batteryLevel(Data([0])), 0)
        XCTAssertEqual(GATTParser.batteryLevel(Data([100])), 100)
        XCTAssertNil(GATTParser.batteryLevel(Data([101])))
        XCTAssertNil(GATTParser.batteryLevel(Data()))
    }

    func testHeartRateInBothSizes() {
        XCTAssertEqual(GATTParser.heartRate(Data([0x00, 72])), 72)
        XCTAssertEqual(GATTParser.heartRate(Data([0x01, 0x2C, 0x01])), 300)
        XCTAssertEqual(GATTParser.heartRate(Data([0x10, 80, 0x34, 0x03])), 80)
    }

    func testTruncatedHeartRateIsRejected() {
        XCTAssertNil(GATTParser.heartRate(Data()))
        XCTAssertNil(GATTParser.heartRate(Data([0x00])))
        XCTAssertNil(GATTParser.heartRate(Data([0x01, 72])))
    }

    func testCurrentTime() {
        let time = GATTParser.currentTime(Data([0xEA, 0x07, 12, 16, 23, 5, 30, 3, 0, 0]))
        XCTAssertEqual(time, DateComponents(year: 2026, month: 12, day: 16, hour: 23, minute: 5, second: 30))
        XCTAssertNil(GATTParser.currentTime(Data([0xEA, 0x07, 13, 16, 23, 5, 30])))
        XCTAssertNil(GATTParser.currentTime(Data([0xEA, 0x07])))
    }

    func testInfoStoresReceivedValues() {
        var info = WatchInfo()
        XCTAssertEqual(info.apply(Data("Watch7,9".utf8), from: "2A24"), Message("Model: %@", "Watch7,9"))
        XCTAssertEqual(info.apply(Data([55]), from: "2a19"), Message("Battery: %@%%", "55"))
        XCTAssertEqual(info.modelName, "Apple Watch Series 10")
        XCTAssertEqual(info.batteryLevel, 55)
        XCTAssertNil(info.heartRate)
        XCTAssertNotNil(info.lastUpdated)
    }

    func testInfoIgnoresUnknownAndMalformedValues() {
        var info = WatchInfo()
        XCTAssertNil(info.apply(Data([1]), from: "FFFF"))
        XCTAssertNil(info.apply(Data([200]), from: GATT.batteryLevel))
        XCTAssertEqual(info, WatchInfo())
    }

    func testSerialNumberStaysOutOfTheLog() {
        var info = WatchInfo()
        let message = info.apply(Data("SECRET123".utf8), from: GATT.serialNumber)
        XCTAssertEqual(info.serialNumber, "SECRET123")
        XCTAssertEqual(message?.english.contains("SECRET123"), false)
    }

    func testWatchDetection() {
        XCTAssertTrue(WatchDetector.looksLikeWatch(name: "Someone's Apple Watch", offersHeartRate: false))
        XCTAssertTrue(WatchDetector.looksLikeWatch(name: "X200", offersHeartRate: true))
        XCTAssertFalse(WatchDetector.looksLikeWatch(name: "Headphones", offersHeartRate: false))
    }

    func testReconnectWaitsLongerThenGivesUp() {
        let policy = ReconnectPolicy()
        XCTAssertEqual((1...4).map { policy.delay(beforeAttempt: $0) }, [1, 2, 4, nil])
    }

    func testOnlyThisWatchCounts() {
        XCTAssertTrue(HealthMath.recorded(by: "Watch7,9", sourceModel: "Watch7,9", deviceModel: nil))
        XCTAssertTrue(HealthMath.recorded(by: "Watch7,9", sourceModel: nil, deviceModel: "Watch7,9"))
        XCTAssertFalse(HealthMath.recorded(by: "Watch7,9", sourceModel: "iPhone17,2", deviceModel: "iPhone17,2"))
        XCTAssertFalse(HealthMath.recorded(by: "Watch7,9", sourceModel: "Watch6,18", deviceModel: nil))
        XCTAssertFalse(HealthMath.recorded(by: "Watch7,9", sourceModel: nil, deviceModel: nil))
    }

    func testPairedWatchIsRememberedAndForgotten() throws {
        let defaults = try XCTUnwrap(UserDefaults(suiteName: "WatchCoreTests"))
        defer { defaults.removePersistentDomain(forName: "WatchCoreTests") }
        let watch = PairedWatch(id: UUID(), name: "Mine", model: "Watch7,9")
        PairedWatch.save(watch, to: defaults)
        XCTAssertEqual(PairedWatch.load(from: defaults), watch)
        PairedWatch.save(nil, to: defaults)
        XCTAssertNil(PairedWatch.load(from: defaults))
    }

    func testHourlyRangesSkipEmptyHours() {
        let start = Date(timeIntervalSince1970: 0)
        let samples = [(0.0, 61.6), (600, 90), (1200, 75), (7200, 70)]
            .map { (date: start + $0.0, value: $0.1) }
        XCTAssertEqual(HealthMath.hourlyRanges(samples), [
            HourlyRange(hour: start, low: 62, high: 90, average: 76),
            HourlyRange(hour: start + 7200, low: 70, high: 70, average: 70),
        ])
    }

    func testOverlappingSleepIsCountedOnce() {
        let start = Date(timeIntervalSince1970: 0)
        let intervals = [(0.0, 100.0), (20, 50), (50, 150), (200, 300)]
            .map { DateInterval(start: start + $0.0, end: start + $0.1) }
        XCTAssertEqual(HealthMath.coveredTime(intervals), 250)
    }

    func testMessagesFillInTheirValues() {
        let message = Message("Battery: %@%%", "55")
        XCTAssertEqual(message.english, "Battery: 55%")
        XCTAssertEqual(message.text(using: "Pil: %%%@"), "Pil: %55")
    }

    func testAveragingShortensARecording() {
        XCTAssertEqual(HealthMath.averaged([1, 3, 10, 20, 7], groupSize: 2), [2, 15, 7])
        XCTAssertEqual(HealthMath.averaged([1, 2], groupSize: 0), [1, 2])
        XCTAssertEqual(HealthMath.averaged([], groupSize: 4), [])
    }

    func testPlaybackPositionIsAlwaysUsable() {
        XCTAssertEqual(Playback.position(.nan, in: 200), 0)
        XCTAssertEqual(Playback.position(50, in: .nan), 0)
        XCTAssertEqual(Playback.position(-5, in: 200), 0)
        XCTAssertEqual(Playback.position(250, in: 200), 200)
        XCTAssertEqual(Playback.position(50, in: 200), 50)
    }

    func testLinesAreSplitAtMissingHours() {
        let start = Date(timeIntervalSince1970: 0)
        let hours = [0.0, 1, 3].map {
            HourlyRange(hour: start + $0 * 3600, low: 50, high: 60, average: 55)
        }
        XCTAssertEqual(HealthMath.withoutGaps(hours).map(\.count), [2, 1])
        XCTAssertEqual(HealthMath.withoutGaps([]).count, 0)
    }

    func testDailyTotalsAndNights() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let day = Date(timeIntervalSince1970: 0)
        let next = day + 86400
        XCTAssertEqual(
            HealthMath.dailyTotals([(day + 60, 10), (day + 86399, 5), (next, 7)], calendar: calendar),
            [day: 15, next: 7])
        // 23:00 to 01:00, then 02:00 to 03:00: one night that belongs to the next day.
        let night = [
            DateInterval(start: day + 23 * 3600, duration: 7200),
            DateInterval(start: next + 2 * 3600, duration: 3600),
        ]
        XCTAssertEqual(HealthMath.sleepPerNight(night, calendar: calendar), [next: 10800])
    }

    func testThePreviousNightIsOnlyShownUntilMorning() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let day = Date(timeIntervalSince1970: 10 * 86400)
        let lastNight = DateInterval(start: day - 6 * 3600, duration: 86400)
        let nightBefore = DateInterval(start: day - 30 * 3600, duration: 86400)
        XCTAssertEqual(HealthMath.nightsToShow(at: day + 1800, calendar: calendar), [lastNight, nightBefore])
        XCTAssertEqual(HealthMath.nightsToShow(at: day + 6 * 3600, calendar: calendar), [lastNight])
        XCTAssertEqual(HealthMath.nightsToShow(at: day + 23 * 3600, calendar: calendar), [lastNight])
    }

    private func utcCalendar() throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        return calendar
    }

    func testStoredDaysSurviveWhenTheWatchForgetsThem() throws {
        let calendar = try utcCalendar()
        let days = (0..<4).map { Date(timeIntervalSince1970: Double($0) * 86400) }
        let stored = [HealthDay(date: days[0], steps: 100), HealthDay(date: days[1], steps: 200, sleep: 50)]
        let new = [HealthDay(date: days[1], steps: 250), HealthDay(date: days[2], restingHeartRate: 60)]
        let merged = HealthDay.merge(stored, with: new, keeping: 30, calendar: calendar)
        XCTAssertEqual(merged, [
            HealthDay(date: days[0], steps: 100), HealthDay(date: days[1], steps: 250, sleep: 50),
            HealthDay(date: days[2], restingHeartRate: 60),
        ])
        XCTAssertEqual(
            HealthDay.merge(stored, with: new, keeping: 2, calendar: calendar).map(\.date), [days[1], days[2]])
        XCTAssertEqual(
            HealthDay.last(3, of: merged, until: days[3] + 60, calendar: calendar).map(\.steps), [250, nil, nil])
    }

    func testTheMainSleepLeavesOutNaps() throws {
        let day = Date(timeIntervalSince1970: 10 * 86400)
        let night = [
            DateInterval(start: day - 1800, end: day + 3 * 3600),
            DateInterval(start: day + 3.5 * 3600, end: day + 7 * 3600),
            DateInterval(start: day + 14 * 3600, end: day + 15 * 3600),
        ]
        XCTAssertEqual(
            HealthMath.mainSleepPerNight(night, calendar: try utcCalendar()),
            [day: DateInterval(start: day - 1800, end: day + 7 * 3600)])
    }

    func testSleepScheduleAcrossMidnight() throws {
        let calendar = try utcCalendar()
        let days = (10..<12).map { Date(timeIntervalSince1970: Double($0) * 86400) }
        // 23:00 to 07:00, then 01:00 to 09:00.
        let nights = [
            HealthDay(date: days[0], bedtime: days[0] - 3600, wakeTime: days[0] + 7 * 3600),
            HealthDay(date: days[1], bedtime: days[1] + 3600, wakeTime: days[1] + 9 * 3600),
        ]
        let schedule = try XCTUnwrap(SleepSchedule(nights, calendar: calendar))
        XCTAssertEqual(schedule.averageBedtime, 6, accuracy: 0.001) // midnight
        XCTAssertEqual(schedule.averageWakeTime, 14, accuracy: 0.001) // 08:00
        XCTAssertEqual(schedule.bedtimeVariation, 1, accuracy: 0.001)
        XCTAssertNil(SleepSchedule([nights[0], HealthDay(date: days[1])], calendar: calendar))
    }

    func testAlertsComeOnce() throws {
        let calendar = try utcCalendar()
        let now = Date(timeIntervalSince1970: 10 * 86400 + 12 * 3600)
        var rules = AlertRules()
        func check(
            _ battery: Int, charging: Bool = false, move: Double = 0, at time: Date, measured: Date? = nil
        ) -> [WatchAlert] {
            rules.alerts(
                sent: time, battery: battery, isCharging: charging, measured: measured ?? time,
                move: move, goal: 500, now: time, calendar: calendar)
        }
        XCTAssertEqual(check(21, at: now), [])
        XCTAssertEqual(check(20, at: now), [.lowBattery(level: 20)])
        XCTAssertEqual(check(15, at: now), [])
        XCTAssertEqual(check(16, charging: true, at: now), [])
        XCTAssertEqual(check(18, at: now), [.lowBattery(level: 18)])
        XCTAssertEqual(check(80, move: 510, at: now), [.goalReached(calories: 510)])
        XCTAssertEqual(check(80, move: 600, at: now + 60), [])
        // The next day, yesterday's values do not count, but a new goal does.
        XCTAssertEqual(check(80, move: 600, at: now + 86400, measured: now), [])
        XCTAssertEqual(check(80, move: 505, at: now + 86400), [.goalReached(calories: 505)])
    }

    func testOldMessagesDoNotAlert() {
        var rules = AlertRules()
        let now = Date()
        XCTAssertEqual(rules.alerts(
            sent: now - 7200, battery: 5, isCharging: false, measured: now, move: 900, goal: 500, now: now), [])
    }

    func testOldSleepIsNotTheLastSleep() throws {
        let calendar = try utcCalendar()
        let day = Date(timeIntervalSince1970: 10 * 86400)
        let bedtime = day - 3600
        XCTAssertTrue(HealthMath.isLastSleep(from: bedtime, at: day + 8 * 3600, calendar: calendar))
        XCTAssertTrue(HealthMath.isLastSleep(from: bedtime, at: day + 23 * 3600, calendar: calendar))
        // After the next midnight it stays until morning, then it is gone.
        XCTAssertTrue(HealthMath.isLastSleep(from: bedtime, at: day + 25 * 3600, calendar: calendar))
        XCTAssertFalse(HealthMath.isLastSleep(from: bedtime, at: day + 31 * 3600, calendar: calendar))
    }
}
