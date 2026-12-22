#if os(iOS)
import Charts
import SwiftUI
import WatchCore

/// When the user went to bed and got up in the last nights, one bar per night.
struct SleepScheduleCard: View {
    let schedule: SleepSchedule
    /// All days to show, also those without a night.
    let days: [HealthDay]
    @State private var selectedDate: Date?

    var body: some View {
        Card(title: "Sleep schedule", icon: "bed.double.fill", color: .indigo) {
            StatGrid {
                Stat(title: "Bedtime", value: clock(schedule.averageBedtime))
                Stat(title: "Wake-up", value: clock(schedule.averageWakeTime))
                Stat(title: "Varies by", value: "±" + Format.duration(schedule.bedtimeVariation * 3600))
            }
            chart
        }
    }

    private var chart: some View {
        let calendar = Calendar.current
        let locale = AppLanguage.shared.locale
        let first = days.first?.date ?? Date()
        let end = calendar.date(byAdding: .day, value: 1, to: days.last?.date ?? first) ?? first
        // Whole even hours around all nights.
        let top = floor((schedule.nights.map(\.bedtime).min() ?? 0) / 2) * 2
        let bottom = ceil((schedule.nights.map(\.wakeTime).max() ?? 24) / 2) * 2
        let selected = selectedDate.flatMap { date in
            schedule.nights.first { calendar.isDate($0.day, inSameDayAs: date) }
        }
        // Hours are negative, so that the evening is at the top and the morning below it.
        return Chart(schedule.nights, id: \.day) { night in
            BarMark(
                x: .value(L("Day"), night.day, unit: .day),
                yStart: .value(L("Bedtime"), -night.bedtime),
                yEnd: .value(L("Wake-up"), -night.wakeTime), width: .ratio(0.45))
                .cornerRadius(6)
                .foregroundStyle(Color.indigo.opacity(selected == nil || selected == night ? 1 : 0.35))
                .accessibilityLabel(day(night.day))
                .accessibilityValue(clock(night.bedtime) + "–" + clock(night.wakeTime))
        }
        .chartXScale(domain: first...end)
        .chartYScale(domain: -bottom ... -top)
        .chartXAxis {
            AxisMarks(values: .stride(by: .day)) {
                AxisValueLabel(format: .dateTime.weekday(.abbreviated).locale(locale), centered: true)
            }
        }
        .chartYAxis {
            AxisMarks(values: Array(stride(from: -bottom, through: -top, by: 2))) { mark in
                AxisGridLine()
                AxisValueLabel { if let value = mark.as(Double.self) { Text(clock(-value)) } }
            }
        }
        .chartXSelection(value: $selectedDate)
        .frame(height: 180)
        .overlay(alignment: .top) {
            SelectionLabel(text: selected.map {
                "\(day($0.day)): \(clock($0.bedtime))–\(clock($0.wakeTime))"
            })
        }
    }

    private func day(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.wide).day().month().locale(AppLanguage.shared.locale))
    }

    /// Hours after 6 pm as a time of day.
    private func clock(_ hours: Double) -> String {
        let date = Calendar.current.startOfDay(for: Date()) + (hours - 6) * 3600
        return date.formatted(Date.FormatStyle(
            date: .omitted, time: .shortened, locale: AppLanguage.shared.locale))
    }
}
#endif
