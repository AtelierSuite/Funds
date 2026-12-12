import Charts
import SwiftData
import SwiftUI

struct YearView: View {
    private struct CategoryDetailRoute: Identifiable, Hashable {
        let id: String
        let name: String
        let categoryID: String?
        let iconName: String
        let budget: Decimal
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(BudgetStore.self) private var store

    @State private var yearOffset: Int
    @State private var selectedCategoryRoute: CategoryDetailRoute?
    @State private var selectedChartMonth: Date?
    @State private var chartSelectionHaptic = 0

    @ScaledMetric(relativeTo: .largeTitle) private var balanceFontSize: CGFloat = 40

    init() {
        #if DEBUG
        _yearOffset = State(initialValue: UserDefaults.standard.integer(forKey: "initialYearOffset"))
        #else
        _yearOffset = State(initialValue: 0)
        #endif
    }

    private var engine: BudgetEngine { store.engine(around: referenceDate) }

    private var referenceDate: Date {
        Calendar.current.date(byAdding: .year, value: yearOffset, to: .now) ?? .now
    }

    private var months: [Date] {
        let calendar = Calendar.current
        guard let year = calendar.dateInterval(of: .year, for: referenceDate) else { return [] }
        return (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: year.start) }
    }

    var body: some View {
        NavigationStack {
            List {
                yearSummarySection
                chartSection
                categoryPieSection
                categoryBudgetSection
                monthsSection
            }
            .listStyle(.plain)
            .navigationTitle(referenceDate.formatted(.dateTime.year().locale(locale)))
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                if yearOffset != 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Year.ThisYear") {
                            withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                                yearOffset = 0
                            }
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Year.Previous", systemImage: "chevron.left") { yearOffset -= 1 }
                    Button("Year.Next", systemImage: "chevron.right") { yearOffset += 1 }
                }
            }
            .onChange(of: yearOffset) { _, _ in
                selectedChartMonth = nil
            }
            .sensoryFeedback(.selection, trigger: chartSelectionHaptic)
            .navigationDestination(item: $selectedCategoryRoute) { route in
                CategoryDetailView(
                    categoryName: route.name,
                    categoryID: route.categoryID,
                    iconName: route.iconName,
                    interval: engine.yearInterval(containing: referenceDate),
                    periodTitle: referenceDate.formatted(.dateTime.year().locale(locale)),
                    budget: route.budget
                )
            }
        }
    }

    private var yearSummarySection: some View {
        let engine = self.engine
        let today = Calendar.current.startOfDay(for: .now)
        let started = months.filter { engine.monthInterval(containing: $0).start <= today }
        let budget = engine.yearBudgetToDate(containing: referenceDate, asOf: today)
        let used = started.reduce(Decimal(0)) { $0 + engine.spent(in: engine.monthInterval(containing: $1)) }
        let balance = budget - used
        return Section {
            VStack(spacing: 8) {
                Text(verbatim: balance >= 0 ? "+\(balance.currencyString)" : balance.currencyString)
                    .font(.system(size: balanceFontSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
                    .foregroundStyle(balance >= 0 ? Color.green : Color.red)
                    .contentTransition(.numericText())
                Text(balance >= 0
                     ? LocalizedStringKey("Year.Summary.Under")
                     : LocalizedStringKey("Year.Summary.Over"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                HStack {
                    StatBlock(title: "Stat.Budgeted", amount: budget)
                    StatBlock(title: "Stat.Spent", amount: used)
                }
                .padding(.top, 6)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
    }

    private func resolvedSelectedMonth(from target: Date?, in months: [Date]) -> Date? {
        guard let target else { return nil }
        let calendar = Calendar.current
        if let exact = months.first(where: { calendar.isDate($0, equalTo: target, toGranularity: .month) }) {
            return exact
        }
        return months.min { a, b in
            let midA = a.addingTimeInterval(15 * 86_400)
            let midB = b.addingTimeInterval(15 * 86_400)
            return abs(midA.timeIntervalSince(target)) < abs(midB.timeIntervalSince(target))
        }
    }

    private var chartSection: some View {
        let engine = self.engine
        let currentMonths = months
        let highlightedMonth = resolvedSelectedMonth(from: selectedChartMonth, in: currentMonths)
        return Section {
            VStack(spacing: 8) {
                if let selected = highlightedMonth {
                    let selectedBudget = engine.monthBudget(containing: selected)
                    let selectedUsed = engine.spent(in: engine.monthInterval(containing: selected))
                    HStack {
                        Text(selected.formatted(.dateTime.month(.wide).locale(locale)))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if selectedBudget > 0 {
                            Text(verbatim: "\(selectedUsed.currencyString) / \(selectedBudget.currencyString)")
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(selectedUsed > selectedBudget ? Color.red : .primary)
                                .contentTransition(.numericText())
                        } else {
                            Text(verbatim: selectedUsed.currencyString)
                                .font(.subheadline.weight(.medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                }
                Chart {
                    ForEach(currentMonths, id: \.self) { month in
                        let budget = engine.monthBudget(containing: month)
                        let used = engine.spent(in: engine.monthInterval(containing: month))
                        let barOpacity = highlightedMonth == nil || highlightedMonth == month ? 1.0 : 0.35
                        BarMark(
                            x: .value("Chart.Axis.Month", month, unit: .month),
                            yStart: .value("Chart.Series.Budget", 0),
                            yEnd: .value("Chart.Series.Budget", budget.doubleValue),
                            width: .ratio(0.72)
                        )
                        .foregroundStyle(Color.gray.opacity(0.18))
                        .opacity(barOpacity)
                        .cornerRadius(4)
                        BarMark(
                            x: .value("Chart.Axis.Month", month, unit: .month),
                            yStart: .value("Chart.Series.Spent", 0),
                            yEnd: .value("Chart.Series.Spent", used.doubleValue),
                            width: .ratio(0.45)
                        )
                        .foregroundStyle(budget > 0 && used > budget ? Color.red : Color.accentColor)
                        .opacity(barOpacity)
                        .cornerRadius(4)
                    }
                }
                .chartXSelection(value: $selectedChartMonth)
                .chartXAxis {
                    AxisMarks(values: currentMonths) { _ in
                        AxisValueLabel(format: .dateTime.month(.narrow).locale(locale), centered: true)
                    }
                }
                .frame(height: 200)
            }
            .padding(.vertical, 6)
            .onChange(of: selectedChartMonth) { oldValue, newValue in
                let prev = resolvedSelectedMonth(from: oldValue, in: currentMonths)
                let next = resolvedSelectedMonth(from: newValue, in: currentMonths)
                if let next, next != prev {
                    chartSelectionHaptic += 1
                }
            }
        }
    }

    private var monthsSection: some View {
        let engine = self.engine
        return Section {
            ForEach(months, id: \.self) { month in
                let budget = engine.monthBudget(containing: month)
                let used = engine.spent(in: engine.monthInterval(containing: month))
                HStack {
                    Text(month.formatted(.dateTime.month(.wide).locale(locale)))
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        if budget > 0 {
                            Text(verbatim: "\(used.currencyString) / \(budget.currencyString)")
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(used > budget ? .red : .secondary)
                            UsageBar(used: used, budget: budget)
                                .frame(minWidth: 72, maxWidth: 110)
                        } else {
                            Text(verbatim: used.currencyString)
                                .font(.caption.weight(.medium))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private var categoryPieSection: some View {
        let engine = self.engine
        let year = engine.yearInterval(containing: referenceDate)
        let breakdown = engine.spentByCategory(in: year)
        let totalSpent = engine.spent(in: year)
        return Section("Year.Section.CategoryPie") {
            CategoryPieChartView(
                items: breakdown,
                totalSpent: totalSpent,
                emptyText: "Year.Pie.Empty"
            ) { item in
                let rows = engine.categoryBudgetComparisons(in: year, months: 12)
                let normalized = item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                if let match = rows.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == normalized }) {
                    selectedCategoryRoute = CategoryDetailRoute(
                        id: match.id,
                        name: match.name,
                        categoryID: match.id.hasPrefix("unbudgeted:") ? nil : match.id,
                        iconName: match.iconName,
                        budget: match.budget
                    )
                } else {
                    selectedCategoryRoute = CategoryDetailRoute(
                        id: normalized,
                        name: item.name,
                        categoryID: nil,
                        iconName: item.iconName ?? "tag.fill",
                        budget: 0
                    )
                }
            }
        }
    }

    private var categoryBudgetSection: some View {
        let engine = self.engine
        let year = engine.yearInterval(containing: referenceDate)
        let rows = engine.categoryBudgetComparisons(in: year, months: 12)

        return Section("Year.Section.CategoryBudget") {
            if rows.isEmpty {
                Text("Year.Pie.Empty")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 12)
            } else {
                ForEach(rows) { row in
                    NavigationLink {
                        CategoryDetailView(
                            categoryName: row.name,
                            categoryID: row.id.hasPrefix("unbudgeted:") ? nil : row.id,
                            iconName: row.iconName,
                            interval: year,
                            periodTitle: referenceDate.formatted(.dateTime.year().locale(locale)),
                            budget: row.budget
                        )
                    } label: {
                        CategoryBudgetRow(item: row)
                    }
                }
            }
        }
    }
}
