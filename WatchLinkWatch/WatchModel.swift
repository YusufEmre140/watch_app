import Observation
import WatchConnectivity
import WatchKit

/// Collects measurements on the watch and sends them straight to the iPhone app.
@MainActor
@Observable
final class WatchModel: NSObject {
    private(set) var snapshot = WatchSnapshot()
    private(set) var lastSent: Date?
    private(set) var errorMessage: String?

    @ObservationIgnored private let health = HealthStore()
    @ObservationIgnored private var isAuthorized = false
    @ObservationIgnored private var refreshTask: Task<Void, Never>?

    func start() {
        WKInterfaceDevice.current().isBatteryMonitoringEnabled = true
        WCSession.default.delegate = self
        WCSession.default.activate()
        scheduleBackgroundRefresh()
    }

    func scheduleBackgroundRefresh() {
        WKApplication.shared().scheduleBackgroundRefresh(
            withPreferredDate: Date() + SettingsStore.shared.value.pace.background, userInfo: nil) { _ in }
    }

    /// Measures everything again and sends it. Calls made meanwhile wait for the same result.
    func refresh() async {
        if let refreshTask { return await refreshTask.value }
        let task = Task { await measureAndSend() }
        refreshTask = task
        await task.value
        refreshTask = nil
    }

    /// Health cannot be read while the watch is locked, as it is on the charger. The battery is
    /// still sent then, and `measured` keeps telling how old the other values are.
    private func measureAndSend() async {
        do {
            if !isAuthorized {
                try await health.requestAccess()
                isAuthorized = true
            }
            snapshot.summary = try await health.load()
            snapshot.measured = Date()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        send()
    }

    /// Sends at once when the battery level or charging changed. Cheap, so it runs often.
    func sendIfBatteryChanged() {
        let (level, isCharging) = Self.battery()
        guard level != snapshot.batteryLevel || isCharging != snapshot.isCharging else { return }
        send()
    }

    private static func battery() -> (level: Int?, isCharging: Bool) {
        let device = WKInterfaceDevice.current()
        let level = device.batteryLevel < 0 ? nil : Int((device.batteryLevel * 100).rounded())
        return (level, device.batteryState == .charging || device.batteryState == .full)
    }

    private func send() {
        (snapshot.batteryLevel, snapshot.isCharging) = Self.battery()
        snapshot.date = Date()
        snapshot.appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String
        let connection = WCSession.default
        guard connection.activationState == .activated,
              let data = try? JSONEncoder().encode(snapshot) else { return }
        // The message arrives at once; the context waits until the iPhone app is next opened.
        if connection.isReachable { connection.sendMessageData(data, replyHandler: nil) }
        // Without measurements, do not replace the last ones waiting for the iPhone.
        guard snapshot.measured != nil else { return }
        do {
            try connection.updateApplicationContext([WatchSnapshot.contextKey: data])
            lastSent = Date()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func receive(language: String?, settings: Data?) async {
        if let language { AppLanguage.shared.code = language }
        if let settings {
            SettingsStore.shared.apply(settings)
            scheduleBackgroundRefresh()
        }
        await refresh()
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        let language = session.receivedApplicationContext[AppLanguage.key] as? String
        let settings = session.receivedApplicationContext[SettingsStore.key] as? Data
        Task { await self.receive(language: language, settings: settings) }
    }

    /// The iPhone is back in range: send what it missed at once.
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            // Our own messages also bring the iPhone into reach, so not right after one.
            guard self.snapshot.date.timeIntervalSinceNow < -30 || self.snapshot.measured == nil else { return }
            await self.refresh()
        }
    }

    /// The iPhone app was opened, or its language or settings changed.
    nonisolated func session(
        _ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        let language = applicationContext[AppLanguage.key] as? String
        let settings = applicationContext[SettingsStore.key] as? Data
        Task { await self.receive(language: language, settings: settings) }
    }
}
