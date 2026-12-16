import HealthKit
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

    /// Live mode keeps the heart sensor on, so it ends by itself to protect the battery.
    private static let liveDuration: Duration = .seconds(600)

    @ObservationIgnored private let health = HealthStore()
    @ObservationIgnored private var session: HKWorkoutSession?
    @ObservationIgnored private var builder: HKLiveWorkoutBuilder?
    @ObservationIgnored private var liveTask: Task<Void, Never>?
    @ObservationIgnored private var isAuthorized = false

    func start() {
        WKInterfaceDevice.current().isBatteryMonitoringEnabled = true
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    /// Measures everything again and sends it.
    func refresh() async {
        guard await authorize() else { return }
        do {
            var summary = try await health.load()
            // A live measurement can be newer than the last one Health has stored.
            if let live = snapshot.summary.heartRate,
               live.date > summary.heartRate?.date ?? .distantPast {
                summary.heartRate = live
            }
            snapshot.summary = summary
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
        send(keep: true)
    }

    func startLive() async {
        guard session == nil, await authorize(), session == nil else { return }
        let configuration = HKWorkoutConfiguration()
        // Measured like any quiet activity; "other" would add exercise minutes.
        configuration.activityType = .mindAndBody
        do {
            let session = try HKWorkoutSession(
                healthStore: health.store, configuration: configuration)
            let builder = session.associatedWorkoutBuilder()
            let source = HKLiveWorkoutDataSource(
                healthStore: health.store, workoutConfiguration: configuration)
            source.enableCollection(for: HKQuantityType(.heartRate), predicate: nil)
            builder.dataSource = source
            session.delegate = self
            builder.delegate = self
            self.session = session
            self.builder = builder
            session.startActivity(with: Date())
            try await builder.beginCollection(at: Date())
            snapshot.isLive = true
            errorMessage = nil
            await refresh()
            liveTask = Task { [weak self] in
                try? await Task.sleep(for: Self.liveDuration)
                if !Task.isCancelled { self?.stopLive() }
            }
        } catch {
            stopLive()
            errorMessage = error.localizedDescription
        }
    }

    /// Ends live mode without saving a workout.
    func stopLive() {
        liveTask?.cancel()
        liveTask = nil
        session?.end()
        builder?.discardWorkout()
        session = nil
        builder = nil
        snapshot.isLive = false
        send(keep: true)
    }

    private func authorize() async -> Bool {
        if isAuthorized { return true }
        do {
            try await health.requestAccess()
            isAuthorized = true
        } catch {
            errorMessage = error.localizedDescription
        }
        return isAuthorized
    }

    private func updateHeartRate(_ value: Double, at date: Date) {
        snapshot.summary.heartRate = .init(value: value, date: date)
        send(keep: false)
    }

    /// - Parameter keep: also leave the snapshot for the iPhone to find when it is next opened.
    private func send(keep: Bool) {
        let device = WKInterfaceDevice.current()
        snapshot.batteryLevel = device.batteryLevel < 0 ? nil : Int((device.batteryLevel * 100).rounded())
        snapshot.isCharging = device.batteryState == .charging
        snapshot.date = Date()
        let connection = WCSession.default
        var outgoing = snapshot
        if !keep && connection.isReachable {
            outgoing.summary.ecg = nil
            outgoing.omitsECG = true
        }
        guard connection.activationState == .activated,
              let data = try? JSONEncoder().encode(outgoing) else { return }
        if connection.isReachable {
            connection.sendMessageData(data, replyHandler: nil)
            lastSent = Date()
        }
        if keep || !connection.isReachable {
            do {
                try connection.updateApplicationContext([WatchSnapshot.contextKey: data])
                lastSent = Date()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

extension WatchModel: WCSessionDelegate {
    nonisolated func session(
        _ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?
    ) {
        let language = session.receivedApplicationContext[AppLanguage.key] as? String
        Task { @MainActor in
            if let language { AppLanguage.shared.code = language }
            await self.refresh()
        }
    }

    nonisolated func session(
        _ session: WCSession, didReceiveApplicationContext applicationContext: [String: Any]
    ) {
        guard let language = applicationContext[AppLanguage.key] as? String else { return }
        Task { @MainActor in AppLanguage.shared.code = language }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        guard let command = (message[WatchCommand.key] as? String).flatMap(WatchCommand.init) else { return }
        Task { @MainActor in
            switch command {
            case .refresh: await self.refresh()
            case .stopLive: self.stopLive()
            }
        }
    }
}

extension WatchModel: HKWorkoutSessionDelegate, HKLiveWorkoutBuilderDelegate {
    nonisolated func workoutSession(
        _ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
        from fromState: HKWorkoutSessionState, date: Date
    ) {
        guard toState == .ended else { return }
        // Also covers the system ending it, for example when another workout starts.
        Task { @MainActor in
            if self.session === workoutSession { self.stopLive() }
        }
    }

    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in
            guard self.session === workoutSession else { return }
            self.stopLive()
            self.errorMessage = error.localizedDescription
        }
    }

    nonisolated func workoutBuilder(
        _ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>
    ) {
        let type = HKQuantityType(.heartRate)
        guard collectedTypes.contains(type),
              let statistics = workoutBuilder.statistics(for: type),
              let rate = statistics.mostRecentQuantity()?.doubleValue(for: HealthStore.bpm)
        else { return }
        let date = statistics.mostRecentQuantityDateInterval()?.end ?? Date()
        Task { @MainActor in
            if self.session != nil { self.updateHeartRate(rate, at: date) }
        }
    }

    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
}
