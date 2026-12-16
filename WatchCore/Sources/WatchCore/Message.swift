import Foundation

/// Text for the user that the app can translate: an English format and the values in it.
public struct Message: Equatable, Sendable {
    public let key: String
    public let arguments: [String]

    public init(_ key: String, _ arguments: String...) {
        self.key = key
        self.arguments = arguments
    }

    /// Fills the values into the given translation of `key`.
    public func text(using format: String) -> String {
        String(format: format, arguments: arguments)
    }

    public var english: String { text(using: key) }
}
