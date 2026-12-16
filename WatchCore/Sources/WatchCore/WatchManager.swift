import CoreBluetooth
import Foundation
import Observation
import os

public struct DiscoveredWatch: Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public var signalStrength: Int?
    public var looksLikeWatch: Bool
}

public struct LogEntry: Identifiable {
    public let id = UUID()
    public let date = Date()
    public let message: Message
}

public enum ConnectionState: Equatable {
    case starting
    case unavailable(Message)
    case idle
    case scanning
    case connecting(String)
    case readingServices(String)
    case connected(String)
    case reconnecting(String, attempt: Int)
}

/// Scans for watches, keeps the connection alive and collects the data the watch sends.
/// CoreBluetooth is given the main queue, so all state changes happen there.
@Observable
public final class WatchManager: NSObject {
    public private(set) var state: ConnectionState = .starting
    public private(set) var watches: [DiscoveredWatch] = []
    public private(set) var info = WatchInfo()
    public private(set) var log: [LogEntry] = []
    public private(set) var errorMessage: Message?
    /// Once set, the app only finds and connects to this watch.
    public private(set) var pairedWatch = PairedWatch.load(from: .standard)

    private static let lastWatchKey = "lastWatchID"
    private static let connectTimeout: TimeInterval = 15
    private static let signalInterval: TimeInterval = 5

    @ObservationIgnored private var central: CBCentralManager?
    @ObservationIgnored private var peripherals: [UUID: CBPeripheral] = [:]
    @ObservationIgnored private var current: CBPeripheral?
    @ObservationIgnored private var currentName = ""
    @ObservationIgnored private var attempt = 0
    @ObservationIgnored private var pendingWork: DispatchWorkItem?
    @ObservationIgnored private var signalTimer: Timer?
    @ObservationIgnored private var pendingServices = 0
    @ObservationIgnored private let policy = ReconnectPolicy()
    @ObservationIgnored private let logger = Logger(subsystem: "WatchLink", category: "Bluetooth")

    /// Turns Bluetooth on for the app. This is what triggers the system permission prompt.
    public func start() {
        guard central == nil else { return }
        central = CBCentralManager(delegate: self, queue: .main)
    }

    public func startScan() {
        guard let central, central.state == .poweredOn, current == nil else { return }
        errorMessage = nil
        watches = []
        state = .scanning
        if let pairedWatch {
            for peripheral in central.retrievePeripherals(withIdentifiers: [pairedWatch.id]) {
                add(peripheral, name: pairedWatch.name, signal: nil, offersHeartRate: false)
            }
        }
        // A watch already connected to this device may not advertise, so ask for those too.
        let services = GATT.services.map { CBUUID(string: $0) }
        for peripheral in central.retrieveConnectedPeripherals(withServices: services) {
            add(peripheral, name: peripheral.name, signal: nil, offersHeartRate: false)
        }
        central.scanForPeripherals(withServices: nil)
        record(Message("Scanning for watches"))
    }

    public func stopScan() {
        guard state == .scanning else { return }
        central?.stopScan()
        state = .idle
        record(Message("Scan stopped"))
    }

    public func connect(to watch: DiscoveredWatch) {
        guard current == nil, let peripheral = peripherals[watch.id] else { return }
        attempt = 0
        begin(peripheral, name: watch.name)
    }

    /// Connects to the watch this app belongs to, without a scan. If the system no longer knows
    /// it, a scan is started instead.
    public func connectToPairedWatch() {
        guard let central, central.state == .poweredOn, current == nil, let pairedWatch else { return }
        guard let peripheral = central.retrievePeripherals(withIdentifiers: [pairedWatch.id]).first
        else { return startScan() }
        attempt = 0
        begin(peripheral, name: pairedWatch.name)
    }

    /// Disconnects on the user's request, so the app does not reconnect by itself.
    public func disconnect() {
        guard let peripheral = current else { return }
        UserDefaults.standard.removeObject(forKey: Self.lastWatchKey)
        release()
        central?.cancelPeripheralConnection(peripheral)
        state = .idle
        record(Message("Disconnected by user"))
    }

    /// Releases the app from its watch, so that another one can be chosen.
    public func forgetWatch() {
        disconnect()
        stopScan()
        PairedWatch.save(nil, to: .standard)
        pairedWatch = nil
        watches = []
        record(Message("Watch forgotten"))
    }

    /// Reads every supported value again.
    public func refresh() {
        guard let peripheral = current, peripheral.state == .connected else { return }
        record(Message("Refreshing values"))
        peripheral.readRSSI()
        for characteristic in peripheral.services?.flatMap({ $0.characteristics ?? [] }) ?? []
        where characteristic.properties.contains(.read) {
            peripheral.readValue(for: characteristic)
        }
    }

    // MARK: - Connection steps

    private func begin(_ peripheral: CBPeripheral, name: String) {
        central?.stopScan()
        errorMessage = nil
        info = WatchInfo()
        current = peripheral
        currentName = name
        peripheral.delegate = self
        state = attempt == 0 ? .connecting(name) : .reconnecting(name, attempt: attempt)
        record(attempt == 0 ? Message("Connecting") : Message("Reconnecting, attempt %@", String(attempt)))
        central?.connect(peripheral)
        schedule(after: Self.connectTimeout) { [weak self] in
            guard let self, self.current === peripheral else { return }
            self.central?.cancelPeripheralConnection(peripheral)
            self.connectionLost(reason: Message("The watch did not respond in time."))
        }
    }

    /// Retries the connection, or gives up once the policy says so.
    private func connectionLost(reason: Message) {
        guard let peripheral = current else { return }
        let name = currentName
        record(Message("Connection lost"))
        record(reason)
        stopTimers()
        attempt += 1
        guard let delay = policy.delay(beforeAttempt: attempt) else {
            release()
            state = .idle
            errorMessage = Message("Could not stay connected to %@.", name)
            record(Message("Gave up reconnecting"))
            return
        }
        state = .reconnecting(name, attempt: attempt)
        schedule(after: delay) { [weak self] in
            guard let self, self.current === peripheral else { return }
            self.begin(peripheral, name: name)
        }
    }

    private func finishDiscovery() {
        guard case .readingServices(let name) = state else { return }
        attempt = 0
        state = .connected(name)
        record(Message("Connected and ready"))
        signalTimer = Timer.scheduledTimer(withTimeInterval: Self.signalInterval, repeats: true) {
            [weak self] _ in self?.current?.readRSSI()
        }
    }

    private func pairIfNeeded(with peripheral: CBPeripheral) {
        guard pairedWatch == nil, let model = info.model else { return }
        let watch = PairedWatch(id: peripheral.identifier, name: currentName, model: model)
        PairedWatch.save(watch, to: .standard)
        pairedWatch = watch
        record(Message("This app now belongs to this watch"))
    }

    private func release() {
        stopTimers()
        current?.delegate = nil
        current = nil
        info = WatchInfo()
    }

    private func stopTimers() {
        pendingWork?.cancel()
        pendingWork = nil
        signalTimer?.invalidate()
        signalTimer = nil
    }

    private func schedule(after delay: TimeInterval, _ action: @escaping () -> Void) {
        pendingWork?.cancel()
        let work = DispatchWorkItem(block: action)
        pendingWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func add(_ peripheral: CBPeripheral, name: String?, signal: Int?, offersHeartRate: Bool) {
        guard let name, !name.isEmpty,
              pairedWatch == nil || pairedWatch?.id == peripheral.identifier else { return }
        peripherals[peripheral.identifier] = peripheral
        let isWatch = WatchDetector.looksLikeWatch(name: name, offersHeartRate: offersHeartRate)
        if let index = watches.firstIndex(where: { $0.id == peripheral.identifier }) {
            watches[index].signalStrength = signal ?? watches[index].signalStrength
            watches[index].looksLikeWatch = watches[index].looksLikeWatch || isWatch
        } else {
            watches.append(DiscoveredWatch(
                id: peripheral.identifier, name: name, signalStrength: signal, looksLikeWatch: isWatch))
            if isWatch { record(Message("Found a watch")) }
        }
    }

    /// Messages never contain the device name or serial number, so the log is safe to share.
    private func record(_ message: Message) {
        logger.notice("\(message.english, privacy: .public)")
        log.append(LogEntry(message: message))
        if log.count > 200 { log.removeFirst() }
    }
}

// MARK: - CBCentralManagerDelegate

extension WatchManager: CBCentralManagerDelegate {
    public func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard central.state == .poweredOn else {
            release()
            watches = []
            peripherals = [:]
            switch central.state {
            case .poweredOff: state = .unavailable(Message("Bluetooth is off. Turn it on to connect to your watch."))
            case .unauthorized: state = .unavailable(Message("This app is not allowed to use Bluetooth. Allow it in Settings, under Privacy & Security."))
            case .unsupported: state = .unavailable(Message("This device does not support Bluetooth Low Energy."))
            default: state = .starting
            }
            record(Message("Bluetooth is not available"))
            return
        }
        state = .idle
        record(Message("Bluetooth is on"))
        if let saved = UserDefaults.standard.string(forKey: Self.lastWatchKey).flatMap(UUID.init),
           let peripheral = central.retrievePeripherals(withIdentifiers: [saved]).first {
            record(Message("Returning to the last watch"))
            attempt = 0
            begin(peripheral, name: peripheral.name ?? "Watch")
        }
    }

    public func centralManager(
        _ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any], rssi RSSI: NSNumber
    ) {
        let advertised = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String
        // 127 means "signal strength not available".
        add(peripheral, name: name, signal: RSSI.intValue == 127 ? nil : RSSI.intValue,
            offersHeartRate: advertised.contains(CBUUID(string: GATT.heartRateService)))
    }

    public func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === current else { return }
        UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: Self.lastWatchKey)
        state = .readingServices(currentName)
        record(Message("Link established, discovering services"))
        peripheral.readRSSI()
        // The connect timeout keeps running until discovery has finished.
        peripheral.discoverServices(GATT.services.map { CBUUID(string: $0) })
    }

    public func centralManager(
        _ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?
    ) {
        guard peripheral === current else { return }
        connectionLost(reason: error.map { Message("%@", $0.localizedDescription) } ?? Message("The connection failed."))
    }

    public func centralManager(
        _ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?
    ) {
        // After a timeout the retry is already scheduled, so ignore that disconnect.
        if case .reconnecting = state { return }
        guard peripheral === current else { return }
        connectionLost(reason: error.map { Message("%@", $0.localizedDescription) } ?? Message("The watch disconnected."))
    }
}

// MARK: - CBPeripheralDelegate

extension WatchManager: CBPeripheralDelegate {
    public func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === current else { return }
        let services = peripheral.services ?? []
        record(Message("Supported services found: %@", String(services.count)))
        pendingServices = services.count
        for service in services {
            peripheral.discoverCharacteristics(
                GATT.characteristics.map { CBUUID(string: $0) }, for: service)
        }
        if services.isEmpty {
            pendingWork?.cancel()
            finishDiscovery()
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?
    ) {
        guard peripheral === current else { return }
        for characteristic in service.characteristics ?? [] {
            if characteristic.properties.contains(.read) { peripheral.readValue(for: characteristic) }
            if characteristic.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: characteristic)
            }
        }
        pendingServices -= 1
        if pendingServices == 0 {
            pendingWork?.cancel()
            finishDiscovery()
        }
    }

    public func peripheral(
        _ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?
    ) {
        guard peripheral === current else { return }
        let id = characteristic.uuid.uuidString
        if let error {
            record(Message("Could not read %@: %@", id, error.localizedDescription))
        } else if let data = characteristic.value, let description = info.apply(data, from: id) {
            record(description)
            if id == GATT.model { pairIfNeeded(with: peripheral) }
        }
    }

    public func peripheral(_ peripheral: CBPeripheral, didReadRSSI RSSI: NSNumber, error: Error?) {
        guard peripheral === current, error == nil, RSSI.intValue != 127 else { return }
        info.signalStrength = RSSI.intValue
        info.lastUpdated = Date()
    }
}
