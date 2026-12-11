import Charts
import SwiftUI

struct CategoryPieChartView: View {
    let items: [CategorySpend]
    let totalSpent: Decimal
    let emptyText: LocalizedStringKey

    private var positiveItems: [CategorySpend] {
        items.filter { $0.amount > 0 }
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
                Chart(positiveItems, id: \.name) { item in
                    SectorMark(
                        angle: .value("Chart.Series.Spent", item.amount.doubleValue),
                        innerRadius: .ratio(0.56),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(color(for: item))
                }
                .frame(height: 210)
                .chartBackground { proxy in
                    GeometryReader { geometry in
                        if let anchor = proxy.plotFrame {
                            let frame = geometry[anchor]
                            VStack(spacing: 2) {
                                Text("Stat.Spent")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                Text(verbatim: totalSpent.currencyString)
                                    .font(.subheadline.bold())
                            }
                            .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }

                VStack(spacing: 8) {
                    ForEach(positiveItems, id: \.name) { item in
                        let share = totalSpent > 0 ? (item.amount.doubleValue / totalSpent.doubleValue) : 0
                        HStack(spacing: 10) {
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
                            Spacer()
                            Text(verbatim: share.formatted(.percent.precision(.fractionLength(1))))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text(verbatim: item.amount.currencyString)
                                .font(.subheadline.weight(.medium))
                                .frame(minWidth: 76, alignment: .trailing)
                        }
                    }
                }
            }
            .padding(.vertical, 6)
        }
    }

    private func color(for item: CategorySpend) -> Color {
        CategoryIconPalette.color(for: item.iconName ?? "tag.fill")
    }
}
