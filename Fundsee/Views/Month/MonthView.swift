import Charts
import SwiftData
import SwiftUI

struct MonthView: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme

    @State private var monthOffset = 0
    @State private var selectedDay: Date?
    @State private var spendTarget: SpendTarget?
    @State private var showingQuickLog = false
    @State private var pickedTarget: SpendTarget?
    @Namespace private var daySelection
    @Namespace private var cardZoom

    private static let selectionID = "MonthView.daySelection"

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
            .navigationTitle(referenceDate.formatted(.dateTime.month(.wide).year()))
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button("Month.Previous", systemImage: "chevron.left") { monthOffset -= 1 }
                    Button("Month.Next", systemImage: "chevron.right") { monthOffset += 1 }
                }
            }
            .onChange(of: monthOffset) { _, _ in
                selectedDay = nil
            }
            .sheet(item: $spendTarget) { target in
                SpendInputSheet(
                    date: shownDay,
                    categoryName: target.name,
                    categoryID: target.categoryID,
                    scope: target.scope,
                    period: target.period
                )
            }
            .sheet(isPresented: $showingQuickLog, onDismiss: presentPickedTarget) {
                QuickLogPickerSheet(date: shownDay) { target in
                    pickedTarget = target
                    showingQuickLog = false
                }
            }
        }
    }

    private func presentPickedTarget() {
        guard let pickedTarget else { return }
        self.pickedTarget = nil
        spendTarget = pickedTarget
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
                caption: String(localized: "Ring.Caption.OfThisMonth", defaultValue: "of \(budget.currencyString) this month"),
                carryover: carryover,
                spendPalette: engine.spendPalette(in: month),
                extraArcs: monthExtraArcs(engine: engine, month: month)
            ) {
                if carryover != 0 {
                    let signed = carryover > 0 ? "+\(carryover.currencyString)" : carryover.currencyString
                    Text(String(localized: "Month.Summary.Carryover", defaultValue: "Carryover \(signed)"))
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
                                Button {
                                    withAnimation(.standard) { selectedDay = day }
                                } label: {
                                    VStack(spacing: 6) {
                                        Text(calendar.component(.day, from: day), format: .number.grouping(.never))
                                            .font(.callout.weight(day == today || isSelected ? .bold : .regular))
                                            .foregroundStyle(isSelected ? WeekDayPill.selectedForeground(colorScheme) : (day == today ? Color.accentColor : .primary))
                                            .frame(width: 36, height: 36)
                                            .background {
                                                if isSelected {
                                                    Circle()
                                                        .fill(Color.accentColor)
                                                        .matchedGeometryEffect(id: Self.selectionID, in: daySelection)
                                                }
                                            }
                                        Circle()
                                            .fill(dayColor(spent: engine.spent(on: day), dailyPace: dailyPace, day: day, today: today))
                                            .frame(width: 5, height: 5)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4)
                                    .contentShape(.rect)
                                }
                                .buttonStyle(.borderless)
                                .tint(.primary)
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
                Text(day.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated)))
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text(dayTotal.currencyString)
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                Button("Month.Day.Log", systemImage: "plus") {
                    showingQuickLog = true
                }
                .font(.subheadline.weight(.medium))
                .buttonStyle(.borderless)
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
                                    Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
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
                                .contentTransition(.numericText())
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Common.Delete", systemImage: "trash", role: .destructive) {
                            modelContext.delete(entry)
                            try? modelContext.save()
                            store.invalidate()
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
            .chartXAxis {
                AxisMarks(values: axisDays) { _ in
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .frame(height: 160)
            .padding(.vertical, 6)
            .listRowSeparator(.hidden)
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
            )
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
                    CategoryBudgetRow(item: row)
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
        let symbols = calendar.veryShortWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }
}
