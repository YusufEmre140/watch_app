import SwiftUI
import WatchCore

struct ContentView: View {
    let manager: WatchManager

    var body: some View {
        NavigationStack {
            Form {
                if let message = manager.errorMessage {
                    Section { Label(L(message), systemImage: "exclamationmark.triangle") }
                }
                switch manager.state {
                case .starting:
                    ProgressSection(text: L("Starting Bluetooth…"))
                case .unavailable(let reason):
                    Section { Label(L(reason), systemImage: "antenna.radiowaves.left.and.right.slash") }
                case .idle, .scanning:
                    ScanSection(manager: manager)
                case .connecting(let name):
                    ProgressSection(text: L("Connecting to %@…", name), cancel: manager.disconnect)
                case .readingServices(let name):
                    ProgressSection(text: L("Reading what %@ offers…", name), cancel: manager.disconnect)
                case .reconnecting(let name, let attempt):
                    ProgressSection(
                        text: L("Connection lost. Reconnecting to %@, attempt %@…", name, String(attempt)),
                        cancel: manager.disconnect)
                case .connected(let name):
                    WatchSections(name: name, manager: manager)
                }
                LogSection(entries: manager.log)
            }
            .formStyle(.grouped)
            .navigationTitle("Pulsera")
            .toolbar { LanguageMenu() }
        }
    }
}

private struct ProgressSection: View {
    let text: String
    var cancel: (() -> Void)?

    var body: some View {
        Section {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text(text)
            }
            if let cancel { Button(L("Cancel"), action: cancel) }
        }
    }
}

private struct ScanSection: View {
    let manager: WatchManager
    @State private var showAll = false

    private var isScanning: Bool { manager.state == .scanning }
    private var visible: [DiscoveredWatch] {
        manager.watches.filter { showAll || $0.looksLikeWatch || $0.id == manager.pairedWatch?.id }
    }

    var body: some View {
        Section {
            Button(L(isScanning ? "Stop Scanning" : "Scan for Watches")) {
                isScanning ? manager.stopScan() : manager.startScan()
            }
            if manager.pairedWatch == nil {
                Toggle(L("Show all Bluetooth devices"), isOn: $showAll)
            } else {
                ForgetButton(manager: manager)
            }
        } footer: {
            Text(manager.pairedWatch.map { L("This app only connects to %@.", $0.name) }
                ?? L("The first watch you connect becomes the only one this app uses."))
        }
        Section(L("Nearby")) {
            if visible.isEmpty {
                Text(L(isScanning ? "Looking for watches…" : "No watches found yet."))
                    .foregroundStyle(.secondary)
            }
            ForEach(visible) { watch in
                HStack {
                    Image(systemName: watch.looksLikeWatch ? "applewatch" : "dot.radiowaves.right")
                        .accessibilityHidden(true)
                    Text(watch.name)
                    Spacer()
                    if let signal = watch.signalStrength {
                        Text("\(signal) dBm").foregroundStyle(.secondary).monospacedDigit()
                    }
                    Button(L("Connect")) { manager.connect(to: watch) }
                        .accessibilityLabel(L("Connect to %@", watch.name))
                }
            }
        }
    }
}

private struct ForgetButton: View {
    let manager: WatchManager
    @State private var isConfirming = false

    var body: some View {
        Button(L("Use a Different Watch"), role: .destructive) { isConfirming = true }
            .confirmationDialog(
                L("Use a different watch?"), isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button(L("Forget This Watch"), role: .destructive, action: manager.forgetWatch)
            } message: {
                Text(L("The next watch you connect becomes the one this app uses."))
            }
    }
}

private struct WatchSections: View {
    let name: String
    let manager: WatchManager

    var body: some View {
        let info = manager.info
        Section(L("Connected")) {
            Label(name, systemImage: "applewatch.radiowaves.left.and.right")
            row("Signal strength", info.signalStrength.map { "\($0) dBm" })
            row("Last updated", info.lastUpdated?.formatted(
                Date.FormatStyle(date: .omitted, time: .standard, locale: AppLanguage.shared.locale)))
        }
        Section(L("Information from the watch")) {
            row("Manufacturer", info.manufacturer)
            row("Model", info.modelName)
            if info.modelName != info.model { row("Model identifier", info.model) }
            row("Serial number", info.serialNumber)
            row("Firmware", info.firmware)
            row("Hardware", info.hardware)
            row("Software", info.software)
            row("Battery", info.batteryLevel.map { L("%@%%", String($0)) })
            row("Heart rate", info.heartRate.map { L("%@ bpm", String($0)) })
            row("Watch time", info.watchTime.flatMap { Calendar.current.date(from: $0) }?
                .formatted(Date.FormatStyle(
                    date: .abbreviated, time: .shortened, locale: AppLanguage.shared.locale)))
        }
        Section {
            Button(L("Refresh"), action: manager.refresh)
            Button(L("Disconnect"), role: .destructive, action: manager.disconnect)
        }
    }

    /// Values the watch does not share are left out.
    @ViewBuilder
    private func row(_ title: String, _ value: String?) -> some View {
        if let value {
            LabeledContent(L(title)) { Text(value).monospacedDigit().textSelection(.enabled) }
        }
    }
}

private struct LogSection: View {
    let entries: [LogEntry]

    var body: some View {
        Section(L("Connection log")) {
            ForEach(entries.suffix(12).reversed()) { entry in
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.date, format: .dateTime.hour().minute().second())
                        .foregroundStyle(.secondary).monospacedDigit()
                    Text(L(entry.message))
                }
                .font(.caption)
            }
        }
    }
}
