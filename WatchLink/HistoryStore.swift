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

    /// Fails if there is a file that cannot be read, as before the first unlock after a restart.
    /// The caller must then not write, or the stored days would be lost.
    static func load() throws -> [HealthDay] {
        do {
            return try JSONDecoder().decode([HealthDay].self, from: Data(contentsOf: file))
        } catch CocoaError.fileReadNoSuchFile {
            return []
        }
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
