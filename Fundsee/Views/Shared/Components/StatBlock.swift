import SwiftUI

struct StatBlock: View {
    var title: LocalizedStringKey
    var amount: Decimal

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(amount.currencyString)
                .font(.system(.headline, design: .rounded))
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
