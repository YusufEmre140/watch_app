#if os(iOS)
import Charts
import SwiftUI
import WatchCore

/// The last 7 or 30 days of one measurement at a time. Days without a value stay empty.
struct HistoryCard: View {
    let stored: [HealthDay]
    @AppStorage("historyDays") private var length = 7
    @State private var topic = Topic.steps
    @State private var selectedDate: Date?

    private enum Topic: String, CaseIterable {
        case steps = "Steps", sleep = "Sleep", heart = "Heart rate"

        var color: Color {
            switch self {
            case .steps: .move
            case .sleep: .indigo
            case .heart: .accentColor
            }
        }

        var averageTitle: String {
            switch self {
            case .steps: "Average steps"
            case .sleep: "Average sleep"
            case .heart: "Average resting heart rate"
            }
        }
    }

    private struct Point: Identifiable {
        let day: Date
        let value: Double
        /// Changes after every day without a value, so the line is not drawn across it.
        let part: Int
        var id: Date { day }
    }

    private var days: [HealthDay] { HealthDay.last(length, of: stored, until: Date()) }

    /// Sleep is in hours, so that the axis has round numbers.
    private var points: [Point] {
        var missing = 0
        return days.compactMap { day in
            let value = switch topic {
            case .steps: day.steps
            case .sleep: day.sleep.map { $0 / 3600 }
            case .heart: day.restingHeartRate
            }
            guard let value else {
                missing += 1
                return nil
            }
            return Point(day: day.date, value: value, part: missing)
        }
    }

    /// Today's steps are still being counted, so they would pull the average down.
    private var average: Double? {
        let complete = topic == .steps ? points.filter { !Calendar.current.isDateInToday($0.day) } : points
        return complete.isEmpty ? nil : complete.map(\.value).reduce(0, +) / Double(complete.count)
    }

    var body: some View {
        Card(title: "History", icon: "calendar", color: topic.color) {
            Picker(L("History"), selection: $topic) {
                ForEach(Topic.allCases, id: \.self) { Text(L($0.rawValue)).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            HStack(alignment: .top) {
                if let average {
                    Stat(title: topic.averageTitle, value: text(average), unit: topic == .heart ? L("bpm") : "")
                }
                Spacer(minLength: 8)
                Picker(L("Period"), selection: $length) {
                    Text(L("7 days")).tag(7)
                    Text(L("30 days")).tag(30)
                }
                .pickerStyle(.menu)
                .buttonStyle(.bordered)
                .fixedSize()
            }
            chart
        }
        .onChange(of: topic) { selectedDate = nil }
        .onChange(of: length) { selectedDate = nil }
    }

    private var chart: some View {
        let calendar = Calendar.current
        let locale = AppLanguage.shared.locale
        let first = days.first?.date ?? calendar.startOfDay(for: Date())
        let last = days.last?.date ?? first
        let end = calendar.date(byAdding: .day, value: 1, to: last) ?? last
        let selected = selectedDate.flatMap { date in
            points.first { calendar.isDate($0.day, inSameDayAs: date) }
        }
        return Chart(points) { point in
            if topic == .heart {
                LineMark(
                    x: .value(L("Day"), point.day, unit: .day), y: .value(L(topic.rawValue), point.value),
                    series: .value("", point.part))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
                    .foregroundStyle(topic.color)
                PointMark(
                    x: .value(L("Day"), point.day, unit: .day), y: .value(L(topic.rawValue), point.value))
                    .symbolSize(length == 7 ? 60 : 24)
                    .foregroundStyle(topic.color)
                    .accessibilityLabel(dayName(point.day))
                    .accessibilityValue(text(point.value))
            } else {
                BarMark(
                    x: .value(L("Day"), point.day, unit: .day), y: .value(L(topic.rawValue), point.value),
                    width: .ratio(0.55))
                    .cornerRadius(length == 7 ? 5 : 2)
                    .foregroundStyle(topic.color.opacity(selected == nil || selected?.day == point.day ? 1 : 0.35))
                    .accessibilityLabel(dayName(point.day))
                    .accessibilityValue(text(point.value))
            }
        }
        .chartXScale(domain: first...end)
        .chartYScale(domain: .automatic(includesZero: topic != .heart))
        .chartXAxis {
            if length == 7 {
                AxisMarks(values: .stride(by: .day)) {
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated).locale(locale), centered: true)
                }
            } else {
                // One label a week; one right at the end would have no room.
                let weeks = stride(from: 0, to: length - 5, by: 7).compactMap {
                    calendar.date(byAdding: .day, value: $0, to: first)
                }
                AxisMarks(values: weeks) {
                    AxisGridLine()
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated).locale(locale))
                }
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 160)
        .overlay(alignment: .top) {
            SelectionLabel(text: selected.map { "\(dayName($0.day)): \(text($0.value))" })
        }
    }

    private func dayName(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month().locale(AppLanguage.shared.locale))
    }

    private func text(_ value: Double) -> String {
        topic == .sleep ? Format.duration(value * 3600) : Format.number(value)
    }
}
#endif
