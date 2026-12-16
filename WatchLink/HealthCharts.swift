#if os(iOS)
import Charts
import SwiftUI
import WatchCore

/// The values of the hour being touched, shown over the chart.
private struct SelectionLabel: View {
    let text: String?

    var body: some View {
        if let text {
            Text(text)
                .font(.footnote.weight(.medium)).monospacedDigit()
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(.thickMaterial, in: .capsule)
                .allowsHitTesting(false)
        }
    }
}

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
        .chartYScale(domain: scale)
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: 6)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().locale(locale))
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 150)
        .overlay(alignment: .top) { SelectionLabel(text: selectedText) }
        .accessibilityLabel(L("Today by hour, lowest to highest (%@)", unit))
        .padding(.vertical, 4)
    }

    /// From just below the lowest to just above the highest value, in steps of 20.
    private var scale: ClosedRange<Int> {
        let low = (ranges.map(\.low).min() ?? 0) - 1
        let high = (ranges.map(\.high).max() ?? 0) + 1
        return max(low / 20 * 20, 0)...((high / 20 + 1) * 20)
    }

    private var selectedText: String? {
        guard let selected else { return nil }
        let hour = selected.hour.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: AppLanguage.shared.locale))
        return "\(hour): \(selected.low)–\(selected.high) \(unit)"
    }
}

/// Heart rate while asleep: a line through the average of each hour, in front of bars from the
/// lowest to the highest value. Touch an hour for its values.
struct SleepHeartRateChart: View {
    let hours: [HourlyRange]
    @State private var selectedDate: Date?

    private var selected: HourlyRange? {
        selectedDate.flatMap { date in
            hours.first { date >= $0.hour && date < $0.hour + 3600 }
        }
    }

    var body: some View {
        let locale = AppLanguage.shared.locale
        let parts = HealthMath.withoutGaps(hours)
        Chart {
            ForEach(hours) { hour in
                BarMark(
                    x: .value(L("Hour"), hour.hour + 1800),
                    yStart: .value(L("Lowest"), hour.low),
                    yEnd: .value(L("Highest"), hour.high),
                    width: 10)
                .cornerRadius(4)
                .foregroundStyle(Color.accentColor.opacity(selected == hour ? 0.45 : 0.2))
                .accessibilityHidden(true)
            }
            ForEach(Array(parts.enumerated()), id: \.offset) { index, part in
                ForEach(part) { hour in
                    LineMark(
                        x: .value(L("Hour"), hour.hour + 1800),
                        y: .value(L("Average"), hour.average),
                        series: .value("", index))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    PointMark(
                        x: .value(L("Hour"), hour.hour + 1800),
                        y: .value(L("Average"), hour.average))
                    .symbolSize(50)
                    .accessibilityLabel(hour.hour.formatted(.dateTime.hour().locale(locale)))
                    .accessibilityValue(L("%@ bpm", String(hour.average)))
                }
            }
            .foregroundStyle(Color.accentColor)
        }
        .chartXScale(domain: hours[0].hour...(hours[hours.count - 1].hour + 3600))
        .chartYScale(domain: .automatic(includesZero: false))
        .chartXAxis {
            AxisMarks(values: .stride(by: .hour, count: hours.count > 5 ? 2 : 1)) {
                AxisGridLine()
                AxisValueLabel(format: .dateTime.hour().locale(locale))
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 170)
        .overlay(alignment: .top) { SelectionLabel(text: selectedText) }
        .accessibilityLabel(L("Heart rate while asleep, average of each hour (bpm)"))
        .padding(.vertical, 4)
    }

    private var selectedText: String? {
        guard let selected else { return nil }
        let hour = selected.hour.formatted(
            Date.FormatStyle(date: .omitted, time: .shortened, locale: AppLanguage.shared.locale))
        return L("%@: average %@, lowest %@, highest %@", hour, String(selected.average),
                 String(selected.low), String(selected.high))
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
