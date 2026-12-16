import Foundation

/// Decides which advertising devices are likely to be smartwatches.
public enum WatchDetector {
    static let nameHints = [
        "watch", "amazfit", "garmin", "forerunner", "fenix", "venu", "fitbit", "versa",
        "mi band", "smart band", "ticwatch", "polar", "suunto", "coros",
    ]

    public static func looksLikeWatch(name: String, offersHeartRate: Bool) -> Bool {
        let name = name.lowercased()
        return offersHeartRate || nameHints.contains { name.contains($0) }
    }
}

/// How often, and after what delay, a lost connection is retried.
public struct ReconnectPolicy {
    public let maxAttempts: Int

    public init(maxAttempts: Int = 3) {
        self.maxAttempts = maxAttempts
    }

    /// Seconds to wait before the given attempt (starting at 1), or nil to give up.
    public func delay(beforeAttempt attempt: Int) -> TimeInterval? {
        guard (1...maxAttempts).contains(attempt) else { return nil }
        return pow(2, Double(attempt - 1))
    }
}
