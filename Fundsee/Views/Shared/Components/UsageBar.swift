import SwiftUI

struct UsageBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var used: Decimal
    var budget: Decimal

    private var accessibilityPercent: String {
        let ratio = budget > 0 ? (used.doubleValue / budget.doubleValue) : (used > 0 ? 1 : 0)
        return ratio.formatted(.percent.precision(.fractionLength(0)))
    }

    var body: some View {
        GeometryReader { proxy in
            let fraction = budget > 0 ? min(1, used.doubleValue / budget.doubleValue) : (used > 0 ? 1 : 0)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.gray.opacity(0.18))
                Capsule()
                    .fill(used > budget ? Color.red : Color.accentColor)
                    .frame(width: max(fraction > 0 ? 6 : 0, proxy.size.width * fraction))
            }
        }
        .frame(height: 8)
        .animation(Animation.adaptive(.standard, reduceMotion: reduceMotion), value: used)
        .animation(Animation.adaptive(.standard, reduceMotion: reduceMotion), value: budget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Accessibility.UsageBar"))
        .accessibilityValue(accessibilityPercent)
    }
}
