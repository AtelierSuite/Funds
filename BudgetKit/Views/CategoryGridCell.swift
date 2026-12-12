import SwiftUI

struct CategoryGridCell: View {
    static let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
    static let spacing: CGFloat = 10

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @ScaledMetric(relativeTo: .subheadline) private var slashHeight = 10.5
    @ScaledMetric(relativeTo: .title3) private var iconSize: CGFloat = 20
    @ScaledMetric(relativeTo: .title3) private var iconHeight: CGFloat = 26

    let category: CategorySnapshot
    var showBudget: Bool = true

    private var labelColor: Color {
        if colorSchemeContrast == .increased {
            return .primary
        }
        return colorScheme == .light
            ? category.iconColor.mix(with: .black, by: 0.62)
            : Color.primary.opacity(0.88)
    }

    private func spentColor(over: Bool) -> Color {
        if colorScheme == .dark {
            return over ? Color(red: 1.0, green: 0.42, blue: 0.42) : .primary
        }
        guard over else { return labelColor }
        return Color.red.mix(with: .black, by: 0.2)
    }

    private func spentText(over: Bool) -> some View {
        Text(category.used.compactCurrencyString)
            .font(.system(.subheadline, design: .rounded, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(spentColor(over: over))
            .contentTransition(.numericText())
    }

    private var budgetText: some View {
        let slashColor = colorScheme == .dark ? Color.secondary.opacity(0.7) : labelColor.opacity(0.4)
        let denominatorColor = colorScheme == .dark ? Color.secondary : labelColor.opacity(0.6)
        return HStack(alignment: .firstTextBaseline, spacing: 2) {
            ValueSlash()
                .stroke(slashColor, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                .frame(width: slashHeight * 0.45, height: slashHeight)
                .padding(.horizontal, 1)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Text(category.amount.compactCurrencyString)
                .font(.system(.caption2, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(denominatorColor)
        }
    }

    private var accessibilitySummary: String {
        let spent = category.used.currencyString
        guard showBudget, category.amount > 0 else {
            return String(localized: "CategoryCell.Accessibility.Spent", defaultValue: "\(category.name), \(spent) spent")
        }
        let budget = category.amount.currencyString
        let delta = category.amount - category.used
        if delta < 0 {
            let over = (-delta).currencyString
            return String(localized: "CategoryCell.Accessibility.Over", defaultValue: "\(category.name), \(spent) spent of \(budget), \(over) over")
        } else {
            let remaining = delta.currencyString
            return String(localized: "CategoryCell.Accessibility.Remaining", defaultValue: "\(category.name), \(spent) spent of \(budget), \(remaining) left")
        }
    }

    var body: some View {
        let over = showBudget && category.used > category.amount
        let fraction = category.amount > 0
            ? min(1, category.used.doubleValue / category.amount.doubleValue)
            : (category.used > 0 ? 1 : 0)
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: category.iconName)
                .font(.system(size: iconSize))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(colorScheme == .dark ? category.iconColor : labelColor)
                .frame(height: iconHeight)
            Text(category.name)
                .font(.caption.weight(.medium))
                .foregroundStyle(colorScheme == .dark ? labelColor : labelColor.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            let valueLayout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 2))
            valueLayout {
                spentText(over: over)
                if showBudget {
                    budgetText
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            if colorScheme == .dark && showBudget {
                GeometryReader { barProxy in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.10))
                        Capsule()
                            .fill(over ? AnyShapeStyle(Color.red.gradient) : AnyShapeStyle(category.iconColor.gradient))
                            .frame(width: fraction > 0 ? max(4, barProxy.size.width * fraction) : 0)
                            .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1.0), value: fraction)
                    }
                }
                .frame(height: 4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .padding(.horizontal, 12)
        .background {
            if colorScheme == .dark {
                let glowOpacity = showBudget
                    ? (over ? 0.16 : 0.12)
                    : (category.used > 0 ? 0.16 : 0.08)
                ZStack {
                    Color(uiColor: .secondarySystemGroupedBackground)
                    RadialGradient(
                        colors: [category.iconColor.opacity(glowOpacity), .clear],
                        center: .topLeading,
                        startRadius: 0,
                        endRadius: 90
                    )
                }
            } else {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        if showBudget {
                            Rectangle()
                                .fill(category.iconColor.gradient)
                                .opacity(0.22)
                            Rectangle()
                                .fill(category.iconColor.gradient)
                                .opacity(0.5)
                                .frame(width: proxy.size.width * fraction)
                                .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 1.0), value: fraction)

                            if over {
                                RadialGradient(
                                    colors: [Color.red.opacity(0.28), .clear],
                                    center: .topTrailing,
                                    startRadius: 0,
                                    endRadius: max(proxy.size.width, proxy.size.height) * 0.75
                                )
                                VStack(spacing: 0) {
                                    Spacer(minLength: 0)
                                    Rectangle()
                                        .fill(Color.red)
                                        .frame(height: 3)
                                }
                            }
                        } else {
                            let active = category.used > 0
                            Rectangle()
                                .fill(category.iconColor.gradient)
                                .opacity(active ? 0.42 : 0.22)
                        }
                    }
                }
            }
        }
        .compositingGroup()
        .clipShape(.rect(cornerRadius: 22))
        .overlay {
            if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 22)
                    .strokeBorder(over ? Color.red.opacity(0.55) : Color.white.opacity(0.08), lineWidth: 1)
            }
        }
        .shadow(
            color: colorScheme == .light ? category.iconColor.opacity(0.32) : .clear,
            radius: 6, y: 3
        )
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }
}

private struct ValueSlash: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        }
    }
}
