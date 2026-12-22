#if os(iOS)
import Observation
import os
import WatchCore
import WatchConnectivity

/// Receives measurements from the Pulsera app on the watch paired with this iPhone.
/// It never reads the iPhone's own health records.
@MainActor
@Observable
final class WatchReceiver: NSObject {
    private(set) var snapshot: WatchSnapshot?
    private(set) var isWatchAppInstalled = true
    /// Up to 30 days, kept on this iPhone.
    private(set) var history: [HealthDay] = []
    @ObservationIgnored private var isHistoryLoaded = false
    @ObservationIgnored private var lastRequest = Date.distantPast
    var lastWeek: [HealthDay] { HealthDay.last(7, of: history, until: Date()) }

    @ObservationIgnored private let logger = Logger(subsystem: "WatchLink", category: "Health")

    let isDemo: Bool = {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "demo")
        #else
        false
        #endif
    }()

    func start() {
        #if DEBUG
        if isDemo {
            snapshot = .demo
            history = WatchSnapshot.demo.summary.history
            if UserDefaults.standard.bool(forKey: "alerts") { AlertCenter.shared.check(.demo) }
        }
        #endif
        guard !isDemo, WCSession.isSupported(), WCSession.default.delegate == nil else { return }
        loadHistoryIfNeeded()
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Asks the watch to measure again and tells it the language and settings. A changed context makes
    /// watchOS wake the watch app in the background if it is not running.
    func requestUpdate() {
        guard WCSession.default.activationState == .activated else { return }
        var context: [String: Any] = [
            AppLanguage.key: AppLanguage.shared.code,
            "requested": Date().timeIntervalSince1970,
        ]
        context[SettingsStore.key] = SettingsStore.shared.data
        try? WCSession.default.updateApplicationContext(context)
        lastRequest = Date()
        logger.notice("Asked the watch for new values")
    }

    /// For pull to refresh: waits until new values arrive, but no longer than five seconds.
    func refresh() async {
        let previous = snapshot?.date
        requestUpdate()
        for _ in 0..<25 where snapshot?.date == previous {
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private func receive(_ data: Data) {
        guard var new = try? JSONDecoder().decode(WatchSnapshot.self, from: data),
              new.date > snapshot?.date ?? .distantPast else { return }
        if new.measured == nil {
            // Only the battery is new.
            guard let snapshot, snapshot.measured != nil else { return }
            new.summary = snapshot.summary
            new.measured = snapshot.measured
        }
        snapshot = new
        AlertCenter.shared.check(new)
        loadHistoryIfNeeded()
        do {
            if isHistoryLoaded { history = try HistoryStore.add(new.summary.history, to: history) }
        } catch {
            logger.error("Could not store the history: \(error.localizedDescription, privacy: .public)")
        }
        logger.notice("Received values measured \(Int(-new.date.timeIntervalSinceNow), privacy: .public) s ago")
        logger.notice("Watch app version: \(new.appVersion ?? "older than 1.1", privacy: .public)")
        let days = new.summary.history
        logger.notice("Stored days: \(self.history.count, privacy: .public)")
        logger.notice("""
            Days with steps: \(days.filter { $0.steps != nil }.count, privacy: .public), \
            sleep: \(days.filter { $0.sleep != nil }.count, privacy: .public), \
            resting heart rate: \(days.filter { $0.restingHeartRate != nil }.count, privacy: .public)
            """)
    }

    private func loadHistoryIfNeeded() {
        guard !isHistoryLoaded else { return }
        do {
            history = try HistoryStore.load()
            isHistoryLoaded = true
        } catch {
            logger.error("Could not read the history: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func updateStatus() {
        isWatchAppInstalled = WCSession.default.isWatchAppInstalled
    }

}

extension WatchReceiver: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        let data = session.receivedApplicationContext[WatchSnapshot.contextKey] as? Data
        Task { @MainActor in
            self.updateStatus()
            if let data { self.receive(data) }
            self.requestUpdate()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in self.updateStatus() }
    }

    /// The watch app is in reach again: ask at once instead of at the next minute. Our own request
    /// also brings it into reach, so not right after one.
    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        guard session.isReachable else { return }
        Task { @MainActor in
            if self.lastRequest.timeIntervalSinceNow < -30 { self.requestUpdate() }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessageData messageData: Data) {
        Task { @MainActor in self.receive(messageData) }
    }

    nonisolated func session(
        _ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        guard let data = applicationContext[WatchSnapshot.contextKey] as? Data else { return }
        Task { @MainActor in self.receive(data) }
    }
}
#endif
