import Foundation

public enum Playback {
    /// A position that is safe to show and seek to. Music players briefly report
    /// "not a number" while the song changes.
    public static func position(_ seconds: TimeInterval, in length: TimeInterval) -> TimeInterval {
        guard seconds.isFinite, length.isFinite, length > 0 else { return 0 }
        return min(max(seconds, 0), length)
    }
}
