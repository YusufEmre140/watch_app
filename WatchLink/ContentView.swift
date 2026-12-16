import SwiftUI
import WatchCore

struct ContentView: View {
    let manager: WatchManager

    var body: some View {
        NavigationStack {
            Form {
                if let message = manager.errorMessage {
                    Section { Label(message, systemImage: "exclamationmark.triangle") }
                }
                switch manager.state {
                case .starting:
                    ProgressSection(text: "Starting Bluetooth…")
                case .unavailable(let reason):
                    Section { Label(reason, systemImage: "antenna.radiowaves.left.and.right.slash") }
                case .idle, .scanning:
                    ScanSection(manager: manager)
                case .connecting(let name):
                    ProgressSection(text: "Connecting to \(name)…", cancel: manager.disconnect)
                case .readingServices(let name):
                    ProgressSection(text: "Reading what \(name) offers…", cancel: manager.disconnect)
                case .reconnecting(let name, let attempt):
                    ProgressSection(
                        text: "Connection lost. Reconnecting to \(name), attempt \(attempt)…",
                        cancel: manager.disconnect)
                case .connected(let name):
                    WatchSections(name: name, manager: manager)
                }
                LogSection(entries: manager.log)
            }
            .formStyle(.grouped)
            .navigationTitle("WatchLink")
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
            if let cancel { Button("Cancel", action: cancel) }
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
            Button(isScanning ? "Stop Scanning" : "Scan for Watches") {
                isScanning ? manager.stopScan() : manager.startScan()
            }
            if manager.pairedWatch == nil {
                Toggle("Show all Bluetooth devices", isOn: $showAll)
            } else {
                ForgetButton(manager: manager)
            }
        } footer: {
            Text(manager.pairedWatch.map { "This app only connects to \($0.name)." }
                ?? "The first watch you connect becomes the only one this app uses.")
        }
        Section("Nearby") {
            if visible.isEmpty {
                Text(isScanning ? "Looking for watches…" : "No watches found yet.")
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
                    Button("Connect") { manager.connect(to: watch) }
                        .accessibilityLabel("Connect to \(watch.name)")
                }
            }
        }
    }
}

private struct ForgetButton: View {
    let manager: WatchManager
    @State private var isConfirming = false

    var body: some View {
        Button("Use a Different Watch", role: .destructive) { isConfirming = true }
            .confirmationDialog(
                "Use a different watch?", isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button("Forget This Watch", role: .destructive, action: manager.forgetWatch)
            } message: {
                Text("The next watch you connect becomes the one this app uses.")
            }
    }
}

private struct WatchSections: View {
    let name: String
    let manager: WatchManager

    var body: some View {
        let info = manager.info
        Section("Connected") {
            Label(name, systemImage: "applewatch.radiowaves.left.and.right")
            row("Signal strength", info.signalStrength.map { "\($0) dBm" })
            row("Last updated", info.lastUpdated?.formatted(date: .omitted, time: .standard))
        }
        Section("Information from the watch") {
            row("Manufacturer", info.manufacturer)
            row("Model", info.modelName)
            if info.modelName != info.model { row("Model identifier", info.model) }
            row("Serial number", info.serialNumber)
            row("Firmware", info.firmware)
            row("Hardware", info.hardware)
            row("Software", info.software)
            row("Battery", info.batteryLevel.map { "\($0)%" })
            row("Heart rate", info.heartRate.map { "\($0) bpm" })
            row("Watch time", info.watchTime.flatMap { Calendar.current.date(from: $0) }?
                .formatted(date: .abbreviated, time: .shortened))
        }
        Section {
            Button("Refresh", action: manager.refresh)
            Button("Disconnect", role: .destructive, action: manager.disconnect)
        }
    }

    /// Values the watch does not share are left out.
    @ViewBuilder
    private func row(_ title: String, _ value: String?) -> some View {
        if let value {
            LabeledContent(title) { Text(value).monospacedDigit().textSelection(.enabled) }
        }
    }
}

private struct LogSection: View {
    let entries: [LogEntry]

    var body: some View {
        Section("Connection log") {
            ForEach(entries.suffix(12).reversed()) { entry in
                HStack(alignment: .firstTextBaseline) {
                    Text(entry.date, format: .dateTime.hour().minute().second())
                        .foregroundStyle(.secondary).monospacedDigit()
                    Text(entry.message)
                }
                .font(.caption)
            }
        }
    }
}
