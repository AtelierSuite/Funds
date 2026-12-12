import Foundation

extension Decimal {
    var doubleValue: Double { NSDecimalNumber(decimal: self).doubleValue }

    var currencyString: String {
        currencyString(code: Locale.current.currency?.identifier ?? "USD", locale: .current)
    }

    var compactCurrencyString: String {
        currencyString(code: Locale.current.currency?.identifier ?? "USD", locale: .current)
    }

    func currencyString(code: String, locale: Locale = .current) -> String {
        var source = self
        var rounded = Decimal()
        NSDecimalRound(&rounded, &source, 2, .plain)

        if abs(rounded) >= 1000 {
            var rawScaled = self / 1000
            var scaled = Decimal()
            NSDecimalRound(&scaled, &rawScaled, 2, .plain)
            return scaled.formatted(
                .currency(code: code)
                .locale(locale)
                .precision(.fractionLength(0...2))
            ) + "k"
        }

        return rounded.formatted(
            .currency(code: code)
            .locale(locale)
            .precision(.fractionLength(0...2))
        )
    }
}
