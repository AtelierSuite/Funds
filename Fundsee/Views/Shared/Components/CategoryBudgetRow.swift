import SwiftUI

struct CategoryBudgetRow: View {
    let item: CategoryBudgetProgress

    var body: some View {
        VStack(spacing: 6) {
            HStack {
                Image(systemName: item.iconName)
                    .foregroundStyle(CategoryIconPalette.color(for: item.iconName))
                    .frame(width: 20)
                Text(item.name)
                    .font(.subheadline.weight(.medium))
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    if item.budget > 0 {
                        Text(verbatim: "\(item.spent.currencyString) / \(item.budget.currencyString)")
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(item.spent > item.budget ? .red : .primary)
                        let diff = item.budget - item.spent
                        Text(verbatim: diff >= 0 ? "+\(diff.currencyString)" : diff.currencyString)
                            .font(.caption2)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(diff >= 0 ? Color.green : Color.red)
                    } else {
                        Text(verbatim: item.spent.currencyString)
                            .font(.caption.weight(.medium))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                            .foregroundStyle(.primary)
                    }
                }
            }
            if item.budget > 0 {
                UsageBar(used: item.spent, budget: item.budget)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}
