#if os(iOS)
import HealthKit
import Observation
import WatchConnectivity

/// Receives measurements from the WatchLink app on the watch paired with this iPhone.
/// It never reads the iPhone's own health records.
@MainActor
@Observable
final class WatchReceiver: NSObject {
    private(set) var snapshot: WatchSnapshot?
    private(set) var isWatchAppInstalled = true
    private(set) var isReachable = false
    private(set) var errorMessage: String?

    @ObservationIgnored private let store = HKHealthStore()

    func start() {
        guard WCSession.isSupported(), WCSession.default.delegate == nil else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Asks the watch to measure again. It can only answer while its app is running.
    func requestUpdate() {
        send(.refresh)
    }

    /// Opens the watch app and turns on its heart sensor.
    func startLive() async {
        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .mindAndBody
        do {
            // The system requires this permission to open the watch app. No workout is saved.
            try await store.requestAuthorization(toShare: [.workoutType()], read: [])
            try await store.startWatchApp(toHandle: configuration)
            errorMessage = nil
        } catch {
            errorMessage = L("The watch app could not be opened. %@", error.localizedDescription)
        }
    }

    func stopLive() {
        send(.stopLive)
    }

    /// Makes the watch app use the language chosen on the iPhone.
    func sendLanguage() {
        guard WCSession.default.activationState == .activated else { return }
        try? WCSession.default.updateApplicationContext([AppLanguage.key: AppLanguage.shared.code])
    }

    private func send(_ command: WatchCommand) {
        guard WCSession.default.isReachable else { return }
        WCSession.default.sendMessage([WatchCommand.key: command.rawValue], replyHandler: nil)
    }

    private func receive(_ data: Data) {
        guard var new = try? JSONDecoder().decode(WatchSnapshot.self, from: data),
              new.date > snapshot?.date ?? .distantPast else { return }
        if new.omitsECG { new.summary.ecg = snapshot?.summary.ecg }
        snapshot = new
        errorMessage = nil
    }

    private func updateStatus() {
        isWatchAppInstalled = WCSession.default.isWatchAppInstalled
        isReachable = WCSession.default.isReachable
    }

    #if DEBUG
    func show(_ demo: WatchSnapshot) { snapshot = demo }
    #endif
}

extension WatchReceiver: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        let data = session.receivedApplicationContext[WatchSnapshot.contextKey] as? Data
        Task { @MainActor in
            self.updateStatus()
            if let data { self.receive(data) }
            self.sendLanguage()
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

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in self.updateStatus() }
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
