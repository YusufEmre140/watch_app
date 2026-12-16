import SwiftUI
import WatchCore

/// The Bluetooth connection: what is happening on top, details below.
struct ContentView: View {
    let manager: WatchManager
    @State private var showAll = false

    var body: some View {
        NavigationStack {
            Form {
                Section { ConnectionHeader(manager: manager) }
                    .listRowBackground(Color.clear)
                if case .connected = manager.state {
                    InformationSection(info: manager.info)
                }
                if showsDevices { devices }
                Section {
                    if manager.pairedWatch != nil { ForgetButton(manager: manager) }
                    DisclosureGroup(L("Connection log")) { LogRows(entries: manager.log) }
                }
            }
            .formStyle(.grouped)
            #if os(iOS)
            .navigationTitle(L("Watch"))
            #else
            .navigationTitle("Pulsera")
            #endif
            .toolbar { LanguageMenu() }
            .animation(.default, value: manager.state)
        }
    }

    private var showsDevices: Bool {
        manager.state == .scanning || (manager.state == .idle && !manager.watches.isEmpty)
    }

    @ViewBuilder
    private var devices: some View {
        let visible = manager.watches.filter {
            showAll || $0.looksLikeWatch || $0.id == manager.pairedWatch?.id
        }
        Section(L("Nearby")) {
            if visible.isEmpty { Text(L("No watches found yet.")).foregroundStyle(.secondary) }
            ForEach(visible) { watch in
                HStack(spacing: 12) {
                    Image(systemName: watch.looksLikeWatch ? "applewatch" : "dot.radiowaves.right")
                        .font(.title3).foregroundStyle(.tint).frame(width: 28)
                        .accessibilityHidden(true)
                    Text(watch.name)
                    Spacer()
                    SignalBars(strength: watch.signalStrength)
                    Button(L("Connect")) { manager.connect(to: watch) }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(L("Connect to %@", watch.name))
                }
            }
            if manager.pairedWatch == nil {
                Toggle(L("Show all Bluetooth devices"), isOn: $showAll)
            }
        }
    }
}

/// Says in one place what the connection is doing and offers the one next step.
private struct ConnectionHeader: View {
    let manager: WatchManager

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 44))
                .foregroundStyle(isConnected ? AnyShapeStyle(.white) : AnyShapeStyle(.tint))
                .symbolEffect(.variableColor.iterative, isActive: isBusy)
                .frame(width: 104, height: 104)
                .background(
                    isConnected ? AnyShapeStyle(Color.accentColor.gradient)
                        : AnyShapeStyle(Color.accentColor.opacity(0.14)),
                    in: .circle)
                .accessibilityHidden(true)
            VStack(spacing: 4) {
                Text(title).font(.title2.bold())
                Text(detail).foregroundStyle(.secondary)
                if isConnected { SignalBars(strength: manager.info.signalStrength, showsValue: true) }
            }
            .multilineTextAlignment(.center)
            if let message = manager.errorMessage {
                Label(L(message), systemImage: "exclamationmark.triangle").font(.callout)
            }
            actions
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var actions: some View {
        switch manager.state {
        case .idle:
            if manager.pairedWatch == nil {
                primary("Scan for Watches", manager.startScan)
            } else {
                primary("Connect", manager.connectToPairedWatch)
            }
        case .scanning:
            Button(L("Stop Scanning"), action: manager.stopScan).buttonStyle(.bordered).controlSize(.large)
        case .connecting, .readingServices, .reconnecting:
            Button(L("Cancel"), action: manager.disconnect).buttonStyle(.bordered).controlSize(.large)
        case .connected:
            HStack(spacing: 12) {
                Button(L("Refresh"), action: manager.refresh)
                Button(L("Disconnect"), action: manager.disconnect)
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
        case .starting, .unavailable:
            EmptyView()
        }
    }

    private func primary(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(L(title)).fontWeight(.semibold).frame(maxWidth: 260)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }

    private var isConnected: Bool {
        if case .connected = manager.state { true } else { false }
    }

    private var isBusy: Bool {
        switch manager.state {
        case .starting, .scanning, .connecting, .readingServices, .reconnecting: true
        default: false
        }
    }

    private var icon: String {
        switch manager.state {
        case .unavailable: "antenna.radiowaves.left.and.right.slash"
        case .idle: "applewatch"
        default: "applewatch.radiowaves.left.and.right"
        }
    }

    private var title: String {
        switch manager.state {
        case .starting: L("Starting Bluetooth…")
        case .unavailable: L("Bluetooth is not available")
        case .idle: manager.pairedWatch?.name ?? L("Connect your watch")
        case .scanning: L("Looking for watches…")
        case .connecting(let name), .readingServices(let name), .connected(let name),
             .reconnecting(let name, _): name
        }
    }

    private var detail: String {
        switch manager.state {
        case .starting: ""
        case .unavailable(let reason): L(reason)
        case .idle:
            manager.pairedWatch == nil
                ? L("The first watch you connect becomes the only one this app uses.") : L("Not connected")
        case .scanning: L("Keep your watch unlocked and nearby.")
        case .connecting: L("Connecting")
        case .readingServices: L("Reading information…")
        case .connected: L("Connected")
        case .reconnecting(_, let attempt): L("Reconnecting, attempt %@", String(attempt))
        }
    }
}

/// Three steps are enough to tell whether the watch is close.
private struct SignalBars: View {
    let strength: Int?
    var showsValue = false

    var body: some View {
        if let strength {
            HStack(spacing: 6) {
                Image(systemName: "cellularbars", variableValue: level(strength))
                if showsValue { Text("\(strength) dBm").monospacedDigit() }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityElement()
            .accessibilityLabel(L("Signal strength"))
            .accessibilityValue("\(strength) dBm")
        }
    }

    private func level(_ strength: Int) -> Double {
        switch strength {
        case (-55)...: 1
        case (-70)...: 0.7
        case (-85)...: 0.45
        default: 0.2
        }
    }
}

private struct InformationSection: View {
    let info: WatchInfo

    var body: some View {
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
    }

    /// Values the watch does not share are left out.
    @ViewBuilder
    private func row(_ title: String, _ value: String?) -> some View {
        if let value {
            LabeledContent(L(title)) { Text(value).monospacedDigit().textSelection(.enabled) }
        }
    }
}

private struct ForgetButton: View {
    let manager: WatchManager
    @State private var isConfirming = false

    var body: some View {
        Button(L("Use a Different Watch")) { isConfirming = true }
            .confirmationDialog(
                L("Use a different watch?"), isPresented: $isConfirming, titleVisibility: .visible
            ) {
                Button(L("Forget This Watch"), role: .destructive, action: manager.forgetWatch)
            } message: {
                Text(L("The next watch you connect becomes the one this app uses."))
            }
    }
}

private struct LogRows: View {
    let entries: [LogEntry]

    var body: some View {
        ForEach(entries.suffix(20).reversed()) { entry in
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date, format: .dateTime.hour().minute().second())
                    .foregroundStyle(.secondary).monospacedDigit()
                Text(L(entry.message))
            }
            .font(.caption)
        }
    }
}
