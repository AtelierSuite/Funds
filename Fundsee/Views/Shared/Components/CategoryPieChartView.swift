import Charts
import SwiftUI

struct CategoryPieChartView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let items: [CategorySpend]
    let totalSpent: Decimal
    let emptyText: LocalizedStringKey
    var onSelectCategory: ((CategorySpend) -> Void)? = nil

    @State private var selectedAngle: Double?

    private var positiveItems: [CategorySpend] {
        items.filter { $0.amount > 0 }
    }

    private var selectedSlice: (index: Int, item: CategorySpend)? {
        guard let selectedAngle else { return nil }
        var cumulative = 0.0
        for (index, item) in positiveItems.enumerated() {
            cumulative += item.amount.doubleValue
            if selectedAngle <= cumulative {
                return (index, item)
            }
        }
        return nil
    }

    var body: some View {
        if positiveItems.isEmpty {
            Text(emptyText)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, 24)
        } else {
            VStack(spacing: 16) {
                Chart(Array(positiveItems.enumerated()), id: \.offset) { index, item in
                    let isSelected = selectedSlice == nil || selectedSlice?.index == index
                    SectorMark(
                        angle: .value("Chart.Series.Spent", item.amount.doubleValue),
                        innerRadius: .ratio(0.56),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(color(for: item))
                    .opacity(isSelected ? 1.0 : 0.45)
                }
                .chartAngleSelection(value: $selectedAngle)
                .frame(height: 210)
                .chartBackground { proxy in
                    GeometryReader { geometry in
                        if let anchor = proxy.plotFrame {
                            let frame = geometry[anchor]
                            VStack(spacing: 2) {
                                if let item = selectedSlice?.item {
                                    let share = totalSpent > 0 ? (item.amount.doubleValue / totalSpent.doubleValue) : 0
                                    Text(item.name)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                    Text(verbatim: item.amount.currencyString)
                                        .font(.subheadline.bold())
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                    Text(verbatim: share.formatted(.percent.precision(.fractionLength(1))))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                } else {
                                    Text("Stat.Spent")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                    Text(verbatim: totalSpent.currencyString)
                                        .font(.subheadline.bold())
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                }
                            }
                            .frame(maxWidth: frame.width * 0.48)
                            .animation(Animation.adaptive(.snappy, reduceMotion: reduceMotion), value: selectedSlice?.index)
                            .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }
                .sensoryFeedback(.selection, trigger: selectedSlice?.item.name)

                VStack(spacing: 8) {
                    ForEach(Array(positiveItems.enumerated()), id: \.offset) { _, item in
                        legendRow(for: item)
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private func legendRow(for item: CategorySpend) -> some View {
        let share = totalSpent > 0 ? (item.amount.doubleValue / totalSpent.doubleValue) : 0
        let content = HStack(spacing: 10) {
            Circle()
                .fill(color(for: item))
                .frame(width: 8, height: 8)
            Image(systemName: item.iconName ?? "tag.fill")
                .font(.caption)
                .foregroundStyle(color(for: item))
                .frame(width: 16)
            Text(item.name)
                .font(.subheadline)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(verbatim: share.formatted(.percent.precision(.fractionLength(1))))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            Text(verbatim: item.amount.currencyString)
                .font(.subheadline.weight(.medium))
                .monospacedDigit()
            if onSelectCategory != nil {
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
        }
        .contentShape(.rect)

        if let onSelectCategory {
            Button {
                onSelectCategory(item)
            } label: {
                content
            }
            .buttonStyle(.plain)
        } else {
            content
        }
    }

    private func color(for item: CategorySpend) -> Color {
        CategoryIconPalette.color(for: item.iconName ?? "tag.fill")
    }
}
