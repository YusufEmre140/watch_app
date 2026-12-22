#if os(iOS)
import Foundation
import Observation
import UserNotifications
import WatchCore

/// Turns new values from the watch into notifications, if the user switched them on.
@MainActor
@Observable
final class AlertCenter: NSObject {
    static let shared = AlertCenter()

    var announcesBattery: Bool { didSet { save(announcesBattery, "alertBattery") } }
    var announcesGoal: Bool { didSet { save(announcesGoal, "alertGoal") } }
    /// Notifications are switched off for the app in the Settings app.
    private(set) var isDenied = false

    private static let rulesKey = "alertRules"
    /// Sample data must not change what has really been announced.
    @ObservationIgnored private let isDemo: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "demo")
        #else
        false
        #endif
    }()
    @ObservationIgnored private var rules: AlertRules

    private override init() {
        let defaults = UserDefaults.standard
        announcesBattery = defaults.bool(forKey: "alertBattery")
        announcesGoal = defaults.bool(forKey: "alertGoal")
        rules = isDemo ? AlertRules() : defaults.data(forKey: Self.rulesKey)
            .flatMap { try? JSONDecoder().decode(AlertRules.self, from: $0) } ?? AlertRules()
        super.init()
        UNUserNotificationCenter.current().delegate = self
    }

    private func save(_ isOn: Bool, _ key: String) {
        UserDefaults.standard.set(isOn, forKey: key)
        if isOn { Task { await askPermission() } }
    }

    private func askPermission() async {
        let isAllowed = (try? await UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound])) ?? false
        isDenied = !isAllowed
        if !isAllowed {
            announcesBattery = false
            announcesGoal = false
        }
    }

    func check(_ snapshot: WatchSnapshot) {
        let alerts = rules.alerts(
            sent: snapshot.date, battery: snapshot.batteryLevel, isCharging: snapshot.isCharging,
            measured: snapshot.measured, move: snapshot.summary.move?.value, goal: snapshot.summary.move?.goal)
        if !isDemo {
            UserDefaults.standard.set(try? JSONEncoder().encode(rules), forKey: Self.rulesKey)
        }
        for alert in alerts {
            switch alert {
            case .lowBattery(let level) where announcesBattery:
                notify("battery", L("Watch battery low"),
                       L("Your watch is at %@%%. Charge it before you go to sleep.", String(level)))
            case .goalReached(let calories) where announcesGoal:
                notify("goal", L("Move goal reached"),
                       L("You have burned %@ kcal today.", String(calories)))
            default: break
            }
        }
    }

    private func notify(_ id: String, _ title: String, _ body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }
}

extension AlertCenter: UNUserNotificationCenterDelegate {
    /// Without this, nothing would be shown while the app is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
#endif
