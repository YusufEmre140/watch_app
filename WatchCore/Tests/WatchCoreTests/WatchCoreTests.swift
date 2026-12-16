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
        XCTAssertEqual(info.apply(Data("Watch7,9".utf8), from: "2A24"), "Model: Watch7,9")
        XCTAssertEqual(info.apply(Data([55]), from: "2a19"), "Battery: 55%")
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
        XCTAssertEqual(message?.contains("SECRET123"), false)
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
}
