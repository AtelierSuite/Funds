import Charts
import SwiftData
import SwiftUI

struct MonthView: View {
    private struct CategoryDetailRoute: Identifiable, Hashable {
        let id: String
        let name: String
        let categoryID: String?
        let iconName: String
        let budget: Decimal
    }

    @Environment(BudgetStore.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var monthOffset: Int
    @State private var selectedDay: Date?
    @State private var spendTarget: SpendTarget?
    @State private var selectedCategoryRoute: CategoryDetailRoute?
    @State private var selectedChartDay: Int?
    @State private var deletedSnapshot: DeletedSpendSnapshot?
    @State private var daySelectionHaptic = 0
    @State private var didApplyInitialDebugRoute = false
    @Namespace private var daySelection
    @Namespace private var cardZoom

    private static let selectionID = "MonthView.daySelection"

    init() {
        #if DEBUG
        _monthOffset = State(initialValue: UserDefaults.standard.integer(forKey: "initialMonthOffset"))
        #else
        _monthOffset = State(initialValue: 0)
        #endif
    }

    private var engine: BudgetEngine { store.engine(around: referenceDate) }

    private var referenceDate: Date {
        Calendar.current.date(byAdding: .month, value: monthOffset, to: .now) ?? .now
    }

    private var shownDay: Date {
        let month = engine.monthInterval(containing: referenceDate)
        if let selectedDay, Self.interval(month, contains: selectedDay) {
            return selectedDay
        }
        let today = Calendar.current.startOfDay(for: .now)
        return Self.interval(month, contains: today) ? today : month.start
    }

    private func monthExtraArcs(engine: BudgetEngine, month: DateInterval) -> [ExtraArc] {
        guard engine.monthlyExtra > 0 else { return [] }
        return [ExtraArc(used: engine.spent(in: month, scope: .month), budget: engine.monthlyExtra)]
    }

    var body: some View {
        NavigationStack {
            List {
                summarySection
                calendarSection
                selectedDaySection
                extraBudgetsSection
                dailyChartSection
                categoryPieSection
                categoryBudgetSection
            }
            .listStyle(.plain)
            .navigationTitle(referenceDate.formatted(.dateTime.month(.wide).year().locale(locale)))
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                if monthOffset != 0 {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Month.ThisMonth") {
                            withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                                monthOffset = 0
                            }
                        }
                    }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Month.Previous", systemImage: "chevron.left") { monthOffset -= 1 }
                    Button("Month.Next", systemImage: "chevron.right") { monthOffset += 1 }
                }
            }
            .onChange(of: monthOffset) { _, _ in
                selectedDay = nil
                selectedChartDay = nil
            }
            .sensoryFeedback(.selection, trigger: daySelectionHaptic)
            .undoDeleteBanner(snapshot: $deletedSnapshot) { snapshot in
                snapshot.restore(into: modelContext)
                store.invalidate()
            }
            .navigationDestination(item: $selectedCategoryRoute) { route in
                CategoryDetailView(
                    categoryName: route.name,
                    categoryID: route.categoryID,
                    iconName: route.iconName,
                    interval: engine.monthInterval(containing: referenceDate),
                    periodTitle: referenceDate.formatted(.dateTime.month(.wide).year().locale(locale)),
                    budget: route.budget
                )
            }
            .sheet(item: $spendTarget) { target in
                SpendInputSheet(
                    date: shownDay,
                    categoryName: target.name,
                    categoryID: target.categoryID,
                    scope: target.scope,
                    period: target.period
                )
                .navigationTransition(.zoom(sourceID: target.name, in: cardZoom))
            }
            #if DEBUG
            .task {
                guard !didApplyInitialDebugRoute else { return }
                didApplyInitialDebugRoute = true
                guard let target = UserDefaults.standard.string(forKey: "openCategoryDetail"), !target.isEmpty else { return }
                let month = engine.monthInterval(containing: referenceDate)
                let rows = engine.categoryBudgetComparisons(in: month, months: 1)
                let match: CategoryBudgetProgress?
                if target == "first" {
                    match = rows.first(where: { $0.budget > 0 && $0.spent > $0.budget }) ?? rows.first
                } else {
                    let normalized = target.trimmingCharacters(in: .whitespacesAndNewlines)
                    match = rows.first(where: { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == normalized })
                }
                if let match {
                    selectedCategoryRoute = CategoryDetailRoute(
                        id: match.id,
                        name: match.name,
                        categoryID: match.id.hasPrefix("unbudgeted:") ? nil : match.id,
                        iconName: match.iconName,
                        budget: match.budget
                    )
                }
            }
            #endif
        }
    }

    private var summarySection: some View {
        let engine = self.engine
        let month = engine.monthInterval(containing: referenceDate)
        let budget = engine.monthBudget(containing: referenceDate)
        let used = engine.spent(in: month)
        let carryover = engine.monthCarryover(for: referenceDate)
        return Section {
            BudgetSummaryHeader(
                used: used,
                budget: budget,
                caption: String(localized: LocalizedStringResource("Ring.Caption.OfThisMonth", defaultValue: "of \(budget.currencyString) this month", locale: locale)),
                carryover: carryover,
                spendPalette: engine.spendPalette(in: month),
                extraArcs: monthExtraArcs(engine: engine, month: month)
            ) {
                if carryover != 0 {
                    let signed = carryover > 0 ? "+\(carryover.currencyString)" : carryover.currencyString
                    Text(String(localized: LocalizedStringResource("Month.Summary.Carryover", defaultValue: "Carryover \(signed)", locale: locale)))
                        .font(.caption)
                        .foregroundStyle(carryover > 0 ? Color.green : Color.red)
                }
            }
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var calendarSection: some View {
        let engine = self.engine
        let calendar = Calendar.current
        let month = engine.monthInterval(containing: referenceDate)
        let weeks = engine.weeks(inMonthContaining: referenceDate)
        let symbols = orderedWeekdaySymbols(calendar)
        let today = calendar.startOfDay(for: .now)
        let shown = shownDay
        let daysInMonth = engine.days(in: month)
        let budget = engine.monthBudget(containing: referenceDate)
        let dailyPace = budget > 0 && !daysInMonth.isEmpty ? budget / Decimal(daysInMonth.count) : 0

        return Section {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(Array(symbols.enumerated()), id: \.offset) { _, symbol in
                        Text(symbol)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 2)

                ForEach(weeks, id: \.start) { week in
                    let days = engine.days(in: week)
                    HStack(spacing: 4) {
                        ForEach(days, id: \.self) { day in
                            let inMonth = Self.interval(month, contains: day)
                            if inMonth {
                                let isSelected = day == shown
                                let daySpent = engine.spent(on: day)
                                let formattedDay = day.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(locale))
                                let accessibilityLabel = daySpent > 0
                                    ? String(
                                        localized: LocalizedStringResource(
                                            "Month.Day.AccessibilitySpent",
                                            defaultValue: "\(formattedDay), \(daySpent.currencyString) spent",
                                            locale: locale
                                        )
                                    )
                                    : String(
                                        localized: LocalizedStringResource(
                                            "Month.Day.AccessibilityNoSpend",
                                            defaultValue: "\(formattedDay), no spending",
                                            locale: locale
                                        )
                                    )
                                Button {
                                    withAnimation(Animation.adaptive(.snappy, reduceMotion: reduceMotion)) {
                                        selectedDay = day
                                    }
                                    daySelectionHaptic += 1
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(calendar.component(.day, from: day), format: .number.grouping(.never))
                                            .font(.callout.weight(day == today || isSelected ? .bold : .regular))
                                            .foregroundStyle(isSelected ? WeekDayPill.selectedForeground(colorScheme) : (day == today ? Color.accentColor : .primary))
                                            .frame(width: 36, height: 36)
                                            .background {
                                                if isSelected {
                                                    if reduceMotion {
                                                        Circle()
                                                            .fill(Color.accentColor)
                                                    } else {
                                                        Circle()
                                                            .fill(Color.accentColor)
                                                            .matchedGeometryEffect(id: Self.selectionID, in: daySelection)
                                                    }
                                                }
                                            }
                                        Circle()
                                            .fill(dayColor(spent: daySpent, dailyPace: dailyPace, day: day, today: today))
                                            .frame(width: 5, height: 5)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.borderless)
                                .tint(.primary)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(accessibilityLabel)
                                .accessibilityAddTraits(isSelected ? .isSelected : [])
                            } else {
                                VStack(spacing: 6) {
                                    Color.clear.frame(width: 36, height: 36)
                                    Color.clear.frame(width: 5, height: 5)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .padding(.vertical, 6)
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets())
        }
    }

    private var selectedDaySection: some View {
        let engine = self.engine
        let day = shownDay
        let dayTotal = engine.spent(on: day)
        let dayEntries = engine.entries(on: day).sorted { $0.timestamp > $1.timestamp }

        return Section {
            HStack(spacing: 12) {
                Text(day.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).locale(locale)))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(dayTotal.currencyString)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }

            if dayEntries.isEmpty {
                Text("Month.Day.NoSpend")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(dayEntries) { entry in
                    NavigationLink {
                        SpendEntryEditorView(entry: entry)
                    } label: {
                        HStack(spacing: 12) {
                            let iconName = engine.categoryIconName(for: entry)
                            RoundRectIcon(systemImage: iconName, color: CategoryIconPalette.color(for: iconName))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(engine.categoryName(for: entry))
                                    .font(.subheadline.weight(.medium))
                                HStack(spacing: 6) {
                                    Text(entry.timestamp.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
                                    if !entry.note.isEmpty {
                                        Text(entry.note)
                                            .lineLimit(1)
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 12)
                            Text(entry.amount.currencyString)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .monospacedDigit()
                                .contentTransition(.numericText())
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Common.Delete", systemImage: "trash", role: .destructive) {
                            withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                                deletedSnapshot = DeletedSpendSnapshot(entry: entry)
                                modelContext.delete(entry)
                                try? modelContext.save()
                                store.invalidate()
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var extraBudgetsSection: some View {
        if engine.monthlyExtra > 0 {
            Section {
                ExtraBudgetCards(
                    engine: engine,
                    date: shownDay,
                    namespace: cardZoom,
                    spendTarget: $spendTarget,
                    kinds: [.monthly]
                )
                .padding(.horizontal, 16)
                .padding(.top, 10)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        }
    }

    private var dailyChartSection: some View {
        let engine = self.engine
        let calendar = Calendar.current
        let month = engine.monthInterval(containing: referenceDate)
        let days = engine.days(in: month)
        let shown = shownDay
        let budget = engine.monthBudget(containing: referenceDate)
        let dailyPace = budget > 0 && !days.isEmpty ? budget / Decimal(days.count) : 0
        let axisDays = Array(Set([1, 5, 10, 15, 20, 25, days.count].filter { $0 <= days.count })).sorted()

        return Section("Month.Section.DailyChart") {
            Chart {
                ForEach(days, id: \.self) { day in
                    let dayNumber = calendar.component(.day, from: day)
                    let spent = engine.spent(on: day)
                    BarMark(
                        x: .value("Chart.Axis.Day", dayNumber),
                        yStart: .value("Chart.Series.Spent", 0),
                        yEnd: .value("Chart.Series.Spent", spent.doubleValue)
                    )
                    .foregroundStyle(day == shown ? Color.accentColor : Color.accentColor.opacity(0.45))
                    .cornerRadius(3)
                }
                if dailyPace > 0 {
                    RuleMark(y: .value("Chart.Series.DailyPace", dailyPace.doubleValue))
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                        .foregroundStyle(.secondary.opacity(0.6))
                }
            }
            .chartXScale(domain: 1...max(days.count, 1))
            .chartXSelection(value: $selectedChartDay)
            .chartXAxis {
                AxisMarks(values: axisDays) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 160)
            .padding(.vertical, 6)
            .listRowSeparator(.hidden)
            .onChange(of: selectedChartDay) { _, dayNumber in
                guard let dayNumber,
                      let matched = days.first(where: { calendar.component(.day, from: $0) == dayNumber }),
                      matched != selectedDay else {
                    return
                }
                withAnimation(Animation.adaptive(.snappy, reduceMotion: reduceMotion)) {
                    selectedDay = matched
                }
                daySelectionHaptic += 1
            }
        }
    }

    private var categoryPieSection: some View {
        let engine = self.engine
        let month = engine.monthInterval(containing: referenceDate)
        let breakdown = engine.spentByCategory(in: month)
        let totalSpent = engine.spent(in: month)
        return Section("Month.Section.CategoryPie") {
            CategoryPieChartView(
                items: breakdown,
                totalSpent: totalSpent,
                emptyText: "Month.Pie.Empty"
            ) { item in
                let rows = engine.categoryBudgetComparisons(in: month, months: 1)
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
        let month = engine.monthInterval(containing: referenceDate)
        let rows = engine.categoryBudgetComparisons(in: month, months: 1)

        return Section("Month.Section.CategoryBudget") {
            if rows.isEmpty {
                Text("Month.Pie.Empty")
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
                            interval: month,
                            periodTitle: referenceDate.formatted(.dateTime.month(.wide).year().locale(locale)),
                            budget: row.budget
                        )
                    } label: {
                        CategoryBudgetRow(item: row)
                    }
                }
            }
        }
    }

    private static func interval(_ interval: DateInterval, contains day: Date) -> Bool {
        day >= interval.start && day < interval.end
    }

    private func dayColor(spent: Decimal, dailyPace: Decimal, day: Date, today: Date) -> Color {
        if day > today { return .gray.opacity(0.15) }
        if spent <= 0 { return .gray.opacity(0.25) }
        if dailyPace > 0 && spent > dailyPace * 2 { return .red }
        if dailyPace > 0 && spent > dailyPace { return .orange }
        return Color.accentColor
    }

    private func orderedWeekdaySymbols(_ calendar: Calendar) -> [String] {
        var localizedCalendar = calendar
        localizedCalendar.locale = locale
        let symbols = localizedCalendar.veryShortWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
