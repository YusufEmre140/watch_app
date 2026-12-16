import Foundation
import Observation
import WatchCore

/// The language chosen inside the app. Starts with the system's and is sent to the watch.
@MainActor
@Observable
final class AppLanguage {
    static let shared = AppLanguage()
    nonisolated static let key = "language"
    static let options = [(code: "tr", name: "Türkçe"), (code: "en", name: "English")]

    var code: String {
        didSet { UserDefaults.standard.set(code, forKey: Self.key) }
    }

    private init() {
        code = UserDefaults.standard.string(forKey: Self.key)
            ?? (Locale.preferredLanguages.first?.hasPrefix("tr") == true ? "tr" : "en")
    }

    var locale: Locale {
        Locale(identifier: "\(code)_\(Locale.current.region?.identifier ?? "US")")
    }

    /// The keys are the English texts, so English needs no table.
    fileprivate func format(_ key: String) -> String {
        guard code != "en", let path = Bundle.main.path(forResource: code, ofType: "lproj"),
              let bundle = Bundle(path: path) else { return key }
        return bundle.localizedString(forKey: key, value: key, table: nil)
    }
}

/// The text in the chosen language. Views that call this update when the language changes.
@MainActor
func L(_ key: String, _ arguments: String...) -> String {
    let format = AppLanguage.shared.format(key)
    return arguments.isEmpty ? format : String(format: format, arguments: arguments)
}

@MainActor
func L(_ message: Message) -> String {
    message.text(using: AppLanguage.shared.format(message.key))
}
