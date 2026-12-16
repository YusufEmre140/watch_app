#if os(iOS)
import SwiftUI

/// One topic on the Health screen: an icon and title, then whatever belongs to it.
struct Card<Content: View>: View {
    let title: String
    let icon: String
    let color: Color
    var detail: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: icon).foregroundStyle(color).accessibilityHidden(true)
                Text(L(title)).font(.headline)
                Spacer(minLength: 8)
                if let detail {
                    Text(detail).font(.footnote).foregroundStyle(.secondary).monospacedDigit()
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: .rect(cornerRadius: 24))
    }
}

/// A value with its unit in smaller type. `isLarge` is for the one value a card is about.
struct Measurement: View {
    let value: String
    var unit = ""
    var isLarge = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(value)
                .font(.system(isLarge ? .largeTitle : .title3, design: .rounded, weight: .bold))
                .monospacedDigit()
                .contentTransition(.numericText())
            if !unit.isEmpty {
                Text(unit)
                    .font(isLarge ? .callout : .footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

/// A smaller value with its name above it.
struct Stat: View {
    let title: String
    let value: String
    var unit = ""
    var color: Color?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if let color { Circle().fill(color).frame(width: 8, height: 8) }
                Text(L(title)).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            Measurement(value: value, unit: unit)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Puts values side by side, with fewer columns when the text is large.
struct StatGrid<Content: View>: View {
    /// Nil fits as many as there is room for.
    var columns: Int?
    @ViewBuilder let content: Content
    @ScaledMetric private var minimum: CGFloat = 92

    var body: some View {
        LazyVGrid(
            columns: columns.map { Array(repeating: GridItem(.flexible(), spacing: 12), count: $0) }
                ?? [GridItem(.adaptive(minimum: minimum), spacing: 12)],
            alignment: .leading, spacing: 14
        ) { content }
    }
}
#endif
