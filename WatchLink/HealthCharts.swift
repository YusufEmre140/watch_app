#if os(iOS)
import Charts
import SwiftUI
import WatchCore

/// Each bar spans the lowest and highest value of one hour. Touch a bar for its values.
struct HourlyRangeChart: View {
    let ranges: [HourlyRange]
    let unit: String
    let color: Color
    @State private var selectedDate: Date?

    private var selected: HourlyRange? {
        selectedDate.flatMap { date in
            ranges.first { date >= $0.hour && date < $0.hour + 3600 }
        }
    }

    var body: some View {
        let day = Calendar.current.startOfDay(for: ranges[0].hour)
        let locale = AppLanguage.shared.locale
        VStack(alignment: .leading, spacing: 8) {
            Text(caption).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            Chart(ranges) { range in
                BarMark(
                    x: .value(L("Hour"), range.hour + 1800),
                    // A single measurement still gets a visible mark.
                    yStart: .value(L("Lowest"), Double(range.low) - (range.low == range.high ? 1 : 0)),
                    yEnd: .value(L("Highest"), Double(range.high) + (range.low == range.high ? 1 : 0)),
                    width: 6)
                .cornerRadius(3)
                .foregroundStyle(color.opacity(selected == nil || selected == range ? 1 : 0.35))
                .accessibilityLabel(range.hour.formatted(.dateTime.hour().locale(locale)))
                .accessibilityValue("\(range.low)–\(range.high) \(unit)")
            }
            .chartXScale(domain: day...(day + 86400))
            .chartYScale(domain: .automatic(includesZero: false))
            .chartXAxis {
                AxisMarks(values: .stride(by: .hour, count: 6)) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.hour().locale(locale))
                }
            }
            .chartXSelection(value: $selectedDate)
            .frame(height: 150)
        }
        .padding(.vertical, 4)
    }

    private var caption: String {
        guard let selected else { return L("Today by hour, lowest to highest (%@)", unit) }
        let hour = selected.hour.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: AppLanguage.shared.locale))
        return "\(hour): \(selected.low)–\(selected.high) \(unit)"
    }
}

/// The recording on ECG paper: one large square is 0.2 seconds wide and 0.5 millivolts high.
struct ECGChart: View {
    let ecg: HealthSummary.ECG

    private static let square: CGFloat = 20
    private static let microvoltsPerSquare: CGFloat = 500

    var body: some View {
        let values = ecg.microvolts.map(CGFloat.init)
        let high = ((values.max() ?? 0) / Self.microvoltsPerSquare).rounded(.up) + 1
        let low = ((values.min() ?? 0) / Self.microvoltsPerSquare).rounded(.down) - 1
        let seconds = CGFloat(values.count) / CGFloat(HealthSummary.ECG.samplesPerSecond)
        ScrollView(.horizontal) {
            Canvas { context, size in
                var grid = Path()
                for x in stride(from: 0, through: size.width, by: Self.square) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: 0, through: size.height, by: Self.square) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(.red.opacity(0.2)), lineWidth: 1)

                var line = Path()
                line.addLines(values.enumerated().map { index, value in
                    CGPoint(
                        x: CGFloat(index) / CGFloat(HealthSummary.ECG.samplesPerSecond) * Self.square * 5,
                        y: (high - value / Self.microvoltsPerSquare) * Self.square)
                })
                context.stroke(
                    line, with: .color(.primary), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
            .frame(width: seconds * Self.square * 5, height: (high - low) * Self.square)
        }
        .accessibilityElement()
        .accessibilityLabel(L("ECG recording, %@ seconds", String(Int(seconds))))
    }
}
#endif
