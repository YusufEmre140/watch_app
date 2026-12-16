#if os(iOS)
import AVFoundation
import AVKit
import SwiftUI

/// Shows where the sound comes out, such as AirPods, and opens Apple's list to change it.
struct OutputButton: View {
    @State private var output = AVAudioSession.sharedInstance().currentRoute.outputs.first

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
            .onReceive(NotificationCenter.default.publisher(
                for: UIApplication.didBecomeActiveNotification)) { _ in update() }
    }

    private func update() {
        output = AVAudioSession.sharedInstance().currentRoute.outputs.first
    }

    private var name: String {
        switch output?.portType {
        case .builtInSpeaker, .builtInReceiver: "iPhone"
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
