#if os(iOS)
import Foundation
import WatchCore

/// Keeps the daily values on this iPhone, because the watch forgets old days.
/// The file stays out of iCloud and other backups.
enum HistoryStore {
    private static let maximumDays = 30

    private static var file: URL {
        URL.applicationSupportDirectory.appending(path: "history.json")
    }

    static func load() -> [HealthDay] {
        (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode([HealthDay].self, from: $0) } ?? []
    }

    /// - Returns: all stored days, including the new ones.
    static func add(_ days: [HealthDay], to stored: [HealthDay]) throws -> [HealthDay] {
        let merged = HealthDay.merge(stored, with: days, keeping: maximumDays)
        guard merged != stored else { return stored }
        try FileManager.default.createDirectory(
            at: .applicationSupportDirectory, withIntermediateDirectories: true)
        // Readable in the background once the iPhone has been unlocked after a restart.
        try JSONEncoder().encode(merged).write(
            to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var url = file
        try url.setResourceValues(values)
        return merged
    }
}
#endif
