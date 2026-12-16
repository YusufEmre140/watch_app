import Foundation

/// Identifiers assigned by the Bluetooth SIG for the data this app reads.
public enum GATT {
    public static let deviceInformationService = "180A"
    public static let batteryService = "180F"
    public static let heartRateService = "180D"
    public static let currentTimeService = "1805"
    public static let services = [
        deviceInformationService, batteryService, heartRateService, currentTimeService,
    ]

    public static let model = "2A24"
    public static let serialNumber = "2A25"
    public static let firmware = "2A26"
    public static let hardware = "2A27"
    public static let software = "2A28"
    public static let manufacturer = "2A29"
    public static let batteryLevel = "2A19"
    public static let heartRate = "2A37"
    public static let currentTime = "2A2B"
    public static let characteristics = [
        model, serialNumber, firmware, hardware, software, manufacturer,
        batteryLevel, heartRate, currentTime,
    ]
}

/// Turns the raw bytes of standard characteristics into values.
/// Every function returns nil for malformed data instead of crashing.
public enum GATTParser {
    public static func text(_ data: Data) -> String? {
        let trimmed = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\0"))
        guard let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: trimmed),
              !text.isEmpty else { return nil }
        return text
    }

    public static func batteryLevel(_ data: Data) -> Int? {
        guard let level = data.first, level <= 100 else { return nil }
        return Int(level)
    }

    /// Bit 0 of the first byte says whether the rate takes one byte or two (little-endian).
    public static func heartRate(_ data: Data) -> Int? {
        let bytes = [UInt8](data)
        guard let flags = bytes.first else { return nil }
        if flags & 0x01 == 0 {
            return bytes.count >= 2 ? Int(bytes[1]) : nil
        }
        return bytes.count >= 3 ? Int(bytes[1]) | Int(bytes[2]) << 8 : nil
    }

    /// Year (two bytes, little-endian), month, day, hours, minutes, seconds.
    public static func currentTime(_ data: Data) -> DateComponents? {
        let bytes = [UInt8](data)
        guard bytes.count >= 7,
              (1...12).contains(bytes[2]), (1...31).contains(bytes[3]),
              bytes[4] < 24, bytes[5] < 60, bytes[6] < 60 else { return nil }
        return DateComponents(
            year: Int(bytes[0]) | Int(bytes[1]) << 8, month: Int(bytes[2]), day: Int(bytes[3]),
            hour: Int(bytes[4]), minute: Int(bytes[5]), second: Int(bytes[6]))
    }
}
