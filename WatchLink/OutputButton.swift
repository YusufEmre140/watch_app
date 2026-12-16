#if os(iOS)
import AVFoundation
import AVKit
import os
import SwiftUI

/// Shows where the sound comes out, such as AirPods, and opens Apple's list to change it.
struct OutputButton: View {
    @State private var output: AVAudioSessionPortDescription?

    private static let logger = Logger(subsystem: "WatchLink", category: "Music")

    var body: some View {
        Label(name, systemImage: icon)
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 16)
            .frame(minHeight: 44)
            .background(.thinMaterial, in: .capsule)
            .accessibilityHidden(true)
            // Only Apple's own button can open the list, so it lies on top, without its icon.
            .overlay { RoutePicker(label: L("Audio output"), value: name) }
            .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)
                .receive(on: DispatchQueue.main)) { _ in update() }
            .task {
                // Changes made in other apps are not always announced to this one.
                while !Task.isCancelled {
                    update()
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }

    private func update() {
        let session = AVAudioSession.sharedInstance()
        // Shares the output of the Music app. Without this, the app would show and change only
        // its own output. The session is never activated, so nothing is interrupted.
        // The system can refuse this right after the app opens, so it is tried again.
        if session.routeSharingPolicy != .longFormAudio {
            try? session.setCategory(.playback, mode: .default, policy: .longFormAudio)
        }
        let new = session.routeSharingPolicy == .longFormAudio ? session.currentRoute.outputs.first : nil
        guard new?.uid != output?.uid || new?.portName != output?.portName else { return }
        output = new
        Self.logger.notice("Output: \(new?.portType.rawValue ?? "none", privacy: .public)")
    }

    private var name: String {
        switch output?.portType {
        case .builtInSpeaker, .builtInReceiver: "iPhone"
        // The system does not always tell which AirPlay device it is.
        case .airPlay where output?.portName.hasPrefix("AirPlay") == true: L("AirPlay device")
        default: output?.portName ?? L("Choose output")
        }
    }

    private var icon: String {
        switch output?.portType {
        case .bluetoothA2DP, .bluetoothLE, .bluetoothHFP, .headphones: "headphones"
        case .builtInSpeaker, .builtInReceiver: "iphone"
        case .carAudio: "car"
        default: "airplayaudio"
        }
    }
}

private struct RoutePicker: UIViewRepresentable {
    let label: String
    let value: String

    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .clear
        picker.activeTintColor = .clear
        picker.prioritizesVideoDevices = false
        return picker
    }

    func updateUIView(_ picker: AVRoutePickerView, context: Context) {
        picker.isAccessibilityElement = true
        picker.accessibilityTraits = .button
        picker.accessibilityLabel = label
        picker.accessibilityValue = value
    }
}
#endif
