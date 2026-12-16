#if !os(macOS)
import SwiftUI

extension Color {
    static let move = Color.pink
    static let exercise = Color.green
    static let stand = Color.cyan
}

/// The three rings alone. The numbers belong next to them, so this is hidden from VoiceOver.
struct ActivityRings: View {
    let move: HealthSummary.Ring
    let exercise: HealthSummary.Ring
    let stand: HealthSummary.Ring
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            ring(move, .move, index: 0)
            ring(exercise, .exercise, index: 1)
            ring(stand, .stand, index: 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func ring(_ ring: HealthSummary.Ring, _ color: Color, index: CGFloat) -> some View {
        ZStack {
            Circle().stroke(color.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: ring.goal > 0 ? min(ring.value / ring.goal, 1) : 0)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2 + index * (lineWidth + 3))
    }
}
#endif
