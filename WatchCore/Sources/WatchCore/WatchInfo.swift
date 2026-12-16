import Foundation

/// Everything the app has learned from the connected watch. Nil means "not received".
public struct WatchInfo: Equatable {
    public var manufacturer: String?
    public var model: String?
    public var serialNumber: String?
    public var firmware: String?
    public var hardware: String?
    public var software: String?
    public var batteryLevel: Int?
    public var heartRate: Int?
    public var watchTime: DateComponents?
    public var signalStrength: Int?
    public var lastUpdated: Date?

    public init() {}

    /// Stores a value read from the watch.
    /// - Returns: a message for the log, or nil if the value is unknown or malformed.
    public mutating func apply(_ data: Data, from characteristicID: String) -> Message? {
        let description: Message
        switch characteristicID.uppercased() {
        case GATT.manufacturer:
            guard let text = GATTParser.text(data) else { return nil }
            manufacturer = text
            description = Message("Manufacturer: %@", text)
        case GATT.model:
            guard let text = GATTParser.text(data) else { return nil }
            model = text
            description = Message("Model: %@", text)
        case GATT.serialNumber:
            guard let text = GATTParser.text(data) else { return nil }
            serialNumber = text
            description = Message("Serial number received")
        case GATT.firmware:
            guard let text = GATTParser.text(data) else { return nil }
            firmware = text
            description = Message("Firmware: %@", text)
        case GATT.hardware:
            guard let text = GATTParser.text(data) else { return nil }
            hardware = text
            description = Message("Hardware: %@", text)
        case GATT.software:
            guard let text = GATTParser.text(data) else { return nil }
            software = text
            description = Message("Software: %@", text)
        case GATT.batteryLevel:
            guard let level = GATTParser.batteryLevel(data) else { return nil }
            batteryLevel = level
            description = Message("Battery: %@%%", String(level))
        case GATT.heartRate:
            guard let rate = GATTParser.heartRate(data) else { return nil }
            heartRate = rate
            description = Message("Heart rate: %@ bpm", String(rate))
        case GATT.currentTime:
            guard let time = GATTParser.currentTime(data) else { return nil }
            watchTime = time
            description = Message("Watch time received")
        default:
            return nil
        }
        lastUpdated = Date()
        return description
    }

    /// A friendly name for Apple's model identifiers; other models are shown as received.
    public var modelName: String? {
        guard let model else { return nil }
        switch model {
        case "Watch6,14", "Watch6,15", "Watch6,16", "Watch6,17": return "Apple Watch Series 8"
        case "Watch6,18": return "Apple Watch Ultra"
        case "Watch7,1", "Watch7,2", "Watch7,3", "Watch7,4": return "Apple Watch Series 9"
        case "Watch7,5": return "Apple Watch Ultra 2"
        case "Watch7,8", "Watch7,9", "Watch7,10", "Watch7,11": return "Apple Watch Series 10"
        default: return model
        }
    }
}
