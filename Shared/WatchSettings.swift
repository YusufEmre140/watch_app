import Foundation
import Observation

/// How Pulsera behaves on the watch. Chosen on the iPhone and sent to the watch.
struct WatchSettings: Codable, Equatable {
    enum Pace: String, Codable, CaseIterable {
        case often, balanced, saving

        /// While one of the apps is on screen.
        var foreground: Duration {
            switch self {
            case .often: .seconds(60)
            case .balanced: .seconds(5 * 60)
            case .saving: .seconds(15 * 60)
            }
        }

        /// While both are closed. Only a request: watchOS picks the real time.
        var background: TimeInterval {
            switch self {
            case .often: 15 * 60
            case .balanced: 30 * 60
            case .saving: 60 * 60
            }
        }
    }

    var pace = Pace.often
    var showsRings = true
    var showsSteps = true
}

@MainActor
@Observable
final class SettingsStore {
    static let shared = SettingsStore()
    nonisolated static let key = "watchSettings"

    var value: WatchSettings {
        didSet { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    var data: Data? { try? JSONEncoder().encode(value) }

    private init() {
        value = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode(WatchSettings.self, from: $0) } ?? WatchSettings()
    }

    func apply(_ data: Data) {
        guard let new = try? JSONDecoder().decode(WatchSettings.self, from: data), new != value else { return }
        value = new
    }
}
