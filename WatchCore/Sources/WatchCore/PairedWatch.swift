import Foundation

/// The one watch this app belongs to. Chosen by the first successful connection.
public struct PairedWatch: Codable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    /// The identifier the watch reports over Bluetooth, such as "Watch7,9".
    public let model: String

    public init(id: UUID, name: String, model: String) {
        self.id = id
        self.name = name
        self.model = model
    }

    static let storageKey = "pairedWatch"

    static func load(from defaults: UserDefaults) -> PairedWatch? {
        defaults.data(forKey: storageKey).flatMap { try? JSONDecoder().decode(Self.self, from: $0) }
    }

    static func save(_ watch: PairedWatch?, to defaults: UserDefaults) {
        defaults.set(watch.flatMap { try? JSONEncoder().encode($0) }, forKey: storageKey)
    }
}
