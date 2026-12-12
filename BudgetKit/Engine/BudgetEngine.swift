import Foundation

struct CategorySpend {
    let name: String
    let iconName: String?
    let amount: Decimal
}

struct CategoryBudgetProgress: Identifiable, Equatable {
    let id: String
    let name: String
    let iconName: String
    let spent: Decimal
    let budget: Decimal
}

struct BudgetEngine {
    var templates: [BudgetTemplate]
    var overrides: [DayOverride]
    var entries: [SpendEntry]
    var settings: PlanSettings?
    var calendar: Calendar = .current
    private var entriesByDay: [Date: [SpendEntry]]
    private var totalsByDay: [Date: ScopeTotals]
    private var overridesByDay: [Date: DayOverride]
    private var templatesByUUID: [String: BudgetTemplate]
    private var templateTotals: [ObjectIdentifier: Decimal]
    private var iconsByCategoryName: [String: String]
    private var categoriesByUUID: [String: TemplateCategory]
    private var categoryIDsByTemplate: [ObjectIdentifier: Set<String>]

    private struct ScopeTotals {
        var day: Decimal = 0
        var week: Decimal = 0
        var month: Decimal = 0

        var all: Decimal { day + week + month }

        subscript(scope: SpendScope) -> Decimal {
            switch scope {
            case .day: day
            case .week: week
            case .month: month
            }
        }

        mutating func add(_ amount: Decimal, scope: SpendScope) {
            switch scope {
            case .day: day += amount
            case .week: week += amount
            case .month: month += amount
            }
        }
    }

    init(templates: [BudgetTemplate], overrides: [DayOverride], entries: [SpendEntry], settings: PlanSettings?, calendar: Calendar = .current) {
        self.templates = templates
        self.overrides = overrides
        self.entries = entries
        self.settings = settings
        self.calendar = calendar

        var entriesByDay: [Date: [SpendEntry]] = [:]
        var totalsByDay: [Date: ScopeTotals] = [:]
        for entry in entries {
            let day = calendar.startOfDay(for: entry.dayKey)
            entriesByDay[day, default: []].append(entry)
            totalsByDay[day, default: ScopeTotals()].add(entry.amount, scope: entry.scope)
        }
        self.entriesByDay = entriesByDay
        self.totalsByDay = totalsByDay

        var overridesByDay: [Date: DayOverride] = [:]
        for override in overrides {
            overridesByDay[calendar.startOfDay(for: override.dayKey)] = override
        }
        self.overridesByDay = overridesByDay

        var templatesByUUID: [String: BudgetTemplate] = [:]
        var templateTotals: [ObjectIdentifier: Decimal] = [:]
        var iconsByCategoryName: [String: String] = [:]
        var categoriesByUUID: [String: TemplateCategory] = [:]
        var categoryIDsByTemplate: [ObjectIdentifier: Set<String>] = [:]
        for template in templates {
            if templatesByUUID[template.uuid].map({ BudgetTemplate.precedes(template, $0) }) ?? true {
                templatesByUUID[template.uuid] = template
            }
            let categories = template.sortedCategories
            templateTotals[ObjectIdentifier(template)] = categories.reduce(0) { $0 + $1.amount }
            categoryIDsByTemplate[ObjectIdentifier(template)] = Set(categories.map(\.uuid).filter { !$0.isEmpty })
            for category in categories {
                let normalized = Self.normalizedCategoryName(category.name)
                if !normalized.isEmpty,
                   iconsByCategoryName[normalized] == nil || (iconsByCategoryName[normalized] == "tag.fill" && category.iconName != "tag.fill") {
                    iconsByCategoryName[normalized] = category.iconName
                }
                if !category.uuid.isEmpty, categoriesByUUID[category.uuid] == nil {
                    categoriesByUUID[category.uuid] = category
                }
            }
        }
        self.templatesByUUID = templatesByUUID
        self.templateTotals = templateTotals
        self.iconsByCategoryName = iconsByCategoryName
        self.categoriesByUUID = categoriesByUUID
        self.categoryIDsByTemplate = categoryIDsByTemplate
    }

    var carryover: CarryoverBehavior { settings?.carryover ?? .leaveAsIs }
    var weeklyExtra: Decimal { settings?.weeklyOverallBudget ?? 0 }
    var monthlyExtra: Decimal { settings?.monthlyOverallBudget ?? 0 }
    var isMonthlyBudgetMode: Bool { true }

    private static func normalizedCategoryName(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var monthlyCategories: [TemplateCategory] {
        var byName: [String: (category: TemplateCategory, order: Int)] = [:]
        var nextOrder = 0
        let orderedTemplates = templates.sorted { ($0.createdAt, $0.uuid) < ($1.createdAt, $1.uuid) }
        for template in orderedTemplates {
            for category in template.sortedCategories where !category.name.isEmpty {
                let key = Self.normalizedCategoryName(category.name)
                guard !key.isEmpty else { continue }
                if let existing = byName[key] {
                    if monthlyCategoryBudget(for: category) > monthlyCategoryBudget(for: existing.category) {
                        byName[key] = (category, existing.order)
                    }
                } else {
                    byName[key] = (category, nextOrder)
                    nextOrder += 1
                }
            }
        }
        return byName.values
            .sorted { ($0.order, $0.category.sortOrder, $0.category.name) < ($1.order, $1.category.sortOrder, $1.category.name) }
            .map(\.category)
    }

    func monthlyCategoryBudget(for category: TemplateCategory) -> Decimal {
        category.monthlyBudget > 0 ? category.monthlyBudget : category.amount
    }

    var monthlyCategoriesBudgetTotal: Decimal {
        monthlyCategories.reduce(0) { $0 + monthlyCategoryBudget(for: $1) }
    }

    // MARK: - Date helpers

    func day(_ date: Date) -> Date { calendar.startOfDay(for: date) }

    func weekInterval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date)
            ?? DateInterval(start: day(date), duration: 7 * 86_400)
    }

    func monthInterval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .month, for: date)
            ?? DateInterval(start: day(date), duration: 30 * 86_400)
    }

    func days(in interval: DateInterval) -> [Date] {
        var result: [Date] = []
        var current = calendar.startOfDay(for: interval.start)
        while current < interval.end {
            result.append(current)
            guard let next = calendar.date(byAdding: .day, value: 1, to: current) else { break }
            current = next
        }
        return result
    }

    // MARK: - Template resolution

    func override(for date: Date) -> DayOverride? {
        overridesByDay[day(date)]
    }

    func template(for date: Date) -> BudgetTemplate? {
        if let override = override(for: date), let template = override.template {
            return template
        }
        let weekday = calendar.component(.weekday, from: date)
        guard let uuid = settings?.templateUUID(forWeekday: weekday) else { return nil }
        return templatesByUUID[uuid]
    }

    // MARK: - Spending

    func entries(on date: Date) -> [SpendEntry] {
        (entriesByDay[day(date)] ?? []).filter { $0.scope == .day }
    }

    func entries(in interval: DateInterval) -> [SpendEntry] {
        days(within: interval).flatMap { entriesByDay[$0] ?? [] }
    }

    func entries(in interval: DateInterval, forCategoryNamed name: String, categoryID: String? = nil) -> [SpendEntry] {
        let normalizedTarget = Self.normalizedCategoryName(name)
        let targetID = categoryID.flatMap { !$0.isEmpty && !$0.hasPrefix("unbudgeted:") ? $0 : nil }
        return entries(in: interval)
            .filter { entry in
                guard entry.scope == .day else { return false }
                if let targetID, entry.categoryID == targetID {
                    return true
                }
                return Self.normalizedCategoryName(categoryName(for: entry)) == normalizedTarget
            }
            .sorted { $0.timestamp > $1.timestamp }
    }

    private func days(within interval: DateInterval) -> [Date] {
        days(in: interval).filter { $0 >= interval.start }
    }

    private func total(in interval: DateInterval, _ amount: (ScopeTotals) -> Decimal) -> Decimal {
        days(within: interval).reduce(0) { sum, day in
            guard let totals = totalsByDay[day] else { return sum }
            return sum + amount(totals)
        }
    }

    func spent(on date: Date) -> Decimal {
        totalsByDay[day(date)]?.day ?? 0
    }

    func entry(_ entry: SpendEntry, belongsTo categoryID: String, named name: String) -> Bool {
        if !categoryID.isEmpty, entry.categoryID == categoryID { return true }
        guard entry.categoryName == name else { return false }
        guard !entry.categoryID.isEmpty, let template = template(for: entry.dayKey) else { return true }
        return !(categoryIDsByTemplate[ObjectIdentifier(template)] ?? []).contains(entry.categoryID)
    }

    func spent(on date: Date, category: TemplateCategory) -> Decimal {
        entries(on: date)
            .filter { entry($0, belongsTo: category.uuid, named: category.name) }
            .reduce(0) { $0 + $1.amount }
    }

    func categoryName(for entry: SpendEntry) -> String {
        categoriesByUUID[entry.categoryID]?.name ?? entry.categoryName
    }

    func categoryIconName(for entry: SpendEntry) -> String {
        categoriesByUUID[entry.categoryID]?.iconName
            ?? iconsByCategoryName[Self.normalizedCategoryName(entry.categoryName)]
            ?? "tag.fill"
    }

    func spent(in interval: DateInterval) -> Decimal {
        total(in: interval) { $0.all }
    }

    func spent(in interval: DateInterval, scope: SpendScope) -> Decimal {
        total(in: interval) { $0[scope] }
    }

    func weekSpent(in week: DateInterval) -> Decimal {
        total(in: week) { $0.day + $0.week }
    }

    func spentByCategory(in interval: DateInterval, scope: SpendScope) -> [CategorySpend] {
        breakdown(of: entries(in: interval).filter { $0.scope == scope })
    }

    func spentByCategory(in interval: DateInterval) -> [CategorySpend] {
        breakdown(of: entries(in: interval))
    }

    func spentByCategory(on date: Date) -> [CategorySpend] {
        breakdown(of: entries(on: date))
    }

    func categoryBudgetComparisons(in interval: DateInterval, months: Int) -> [CategoryBudgetProgress] {
        let multiplier = Decimal(max(1, months))
        let categorySpends = spentByCategory(in: interval, scope: .day)
        var spentByName: [String: CategorySpend] = [:]
        for item in categorySpends {
            let key = Self.normalizedCategoryName(item.name)
            if let existing = spentByName[key] {
                spentByName[key] = CategorySpend(
                    name: existing.name,
                    iconName: existing.iconName ?? item.iconName,
                    amount: existing.amount + item.amount
                )
            } else {
                spentByName[key] = item
            }
        }

        var rows: [CategoryBudgetProgress] = []
        var matchedKeys: Set<String> = []
        for category in monthlyCategories {
            let key = Self.normalizedCategoryName(category.name)
            let budget = monthlyCategoryBudget(for: category) * multiplier
            let spent = spentByName[key]?.amount ?? 0
            rows.append(CategoryBudgetProgress(
                id: category.uuid.isEmpty ? key : category.uuid,
                name: key,
                iconName: category.iconName,
                spent: spent,
                budget: budget
            ))
            matchedKeys.insert(key)
        }

        for item in categorySpends where item.amount > 0 {
            let key = Self.normalizedCategoryName(item.name)
            guard !matchedKeys.contains(key) else { continue }
            rows.append(CategoryBudgetProgress(
                id: "unbudgeted:" + key,
                name: item.name,
                iconName: item.iconName ?? "tag.fill",
                spent: item.amount,
                budget: 0
            ))
        }

        let active = rows.filter { $0.budget > 0 || $0.spent > 0 }
        return active.isEmpty ? rows : active
    }

    private func breakdown(of entries: [SpendEntry]) -> [CategorySpend] {
        var totals: [String: CategorySpend] = [:]
        for entry in entries {
            let category = categoriesByUUID[entry.categoryID]
            let rawName = category?.name ?? entry.categoryName
            let trimmed = Self.normalizedCategoryName(rawName)
            let resolvedName = trimmed.isEmpty ? rawName : trimmed
            let key = trimmed.isEmpty ? (category?.uuid ?? entry.categoryID) : trimmed
            let previous = totals[key]
            let candidateIcon = category?.iconName ?? iconsByCategoryName[resolvedName]
            let icon: String?
            if let existing = previous?.iconName, existing != "tag.fill" {
                icon = existing
            } else if let candidateIcon, candidateIcon != "tag.fill" {
                icon = candidateIcon
            } else {
                icon = previous?.iconName ?? candidateIcon
            }
            totals[key] = CategorySpend(
                name: resolvedName,
                iconName: icon,
                amount: (previous?.amount ?? 0) + entry.amount
            )
        }
        return totals.values.sorted { ($0.amount, $1.name) > ($1.amount, $0.name) }
    }

    static func recentAmounts(in entries: [SpendEntry], limit: Int = 3) -> [Decimal] {
        guard limit > 0 else { return [] }
        var seen: [Decimal] = []
        for entry in entries.sorted(by: { $0.timestamp > $1.timestamp }) where !seen.contains(entry.amount) {
            seen.append(entry.amount)
            if seen.count == limit { break }
        }
        return seen
    }

    // MARK: - Budgets

    func baseBudget(for date: Date) -> Decimal {
        guard let template = template(for: date) else { return 0 }
        return templateTotals[ObjectIdentifier(template)] ?? template.total
    }

    func effectiveBudget(for date: Date) -> Decimal {
        baseBudget(for: day(date))
    }

    func remaining(for date: Date) -> Decimal {
        effectiveBudget(for: date) - spent(on: date)
    }

    func weekBudget(containing date: Date, includeCarry: Bool = true) -> Decimal {
        let week = weekInterval(containing: date)
        return days(in: week).reduce(Decimal(0)) { $0 + baseBudget(for: $1) } + weeklyExtra
    }

    func monthBaseBudget(containing date: Date) -> Decimal {
        monthlyCategoriesBudgetTotal + monthlyExtra
    }

    func monthBudget(containing date: Date, includeCarry: Bool = true) -> Decimal {
        let base = monthBaseBudget(containing: date)
        let month = monthInterval(containing: date)
        guard includeCarry, carryover == .nextMonth,
              let previous = calendar.date(byAdding: .month, value: -1, to: month.start) else {
            return base
        }
        let previousMonth = monthInterval(containing: previous)
        let prevBase = monthBaseBudget(containing: previous)
        return base + (prevBase - spent(in: previousMonth))
    }

    func monthCarryover(for date: Date) -> Decimal {
        monthBudget(containing: date, includeCarry: true) - monthBaseBudget(containing: date)
    }

    func weekStarts(in month: DateInterval) -> [Date] {
        days(in: month).filter { weekInterval(containing: $0).start == $0 }
    }

    func weeklyExtraSpent(in month: DateInterval) -> Decimal {
        weekStarts(in: month).reduce(Decimal(0)) { $0 + spent(in: weekInterval(containing: $1), scope: .week) }
    }

    func monthBudgetToDate(containing date: Date, asOf reference: Date) -> Decimal {
        monthBudget(containing: date)
    }

    func yearInterval(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .year, for: date)
            ?? DateInterval(start: day(date), duration: 365 * 86_400)
    }

    func yearBudget(containing date: Date) -> Decimal {
        let year = yearInterval(containing: date)
        return (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: year.start) }
            .reduce(Decimal(0)) { $0 + monthBaseBudget(containing: $1) }
    }

    func yearBudgetToDate(containing date: Date, asOf reference: Date) -> Decimal {
        let year = yearInterval(containing: date)
        let cutoff = day(reference)
        return (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: year.start) }
            .filter { monthInterval(containing: $0).start <= cutoff }
            .reduce(Decimal(0)) { $0 + monthBaseBudget(containing: $1) }
    }

    func weeks(inMonthContaining date: Date) -> [DateInterval] {
        let month = monthInterval(containing: date)
        var result: [DateInterval] = []
        var cursor = weekInterval(containing: month.start)
        while cursor.start < month.end {
            result.append(cursor)
            guard let next = calendar.date(byAdding: .weekOfYear, value: 1, to: cursor.start) else { break }
            cursor = weekInterval(containing: next)
        }
        return result
    }
}
