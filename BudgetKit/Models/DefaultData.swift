import Foundation
import SwiftData

enum DefaultData {
    static var categoryNames: [String] {
        [
            String(localized: "Seed.Category.Housing", defaultValue: "Housing"),
            String(localized: "Seed.Category.Transport", defaultValue: "Transport"),
            String(localized: "Seed.Category.Dining", defaultValue: "Food & Dining"),
            String(localized: "Seed.Category.Essentials", defaultValue: "Daily Essentials"),
            String(localized: "Seed.Category.Social", defaultValue: "Social & Gifts"),
            String(localized: "Seed.Category.FitnessLearning", defaultValue: "Fitness & Learning"),
            String(localized: "Seed.Category.Health", defaultValue: "Health"),
            String(localized: "Seed.Category.Other", defaultValue: "Other"),
        ]
    }

    static let categoryIcons = [
        "house.fill",
        "car.fill",
        "fork.knife",
        "cart.fill",
        "gift.fill",
        "book.fill",
        "cross.case.fill",
        "tag.fill",
    ]

    static let categoryMonthlyBudgets: [Decimal] = [6500, 2000, 1500, 1000, 2000, 300, 300, 1400]

    static let legacyDefaultIcons: [String: String] = [
        "Breakfast": "sunrise.fill",
        "Lunch": "takeoutbag.and.cup.and.straw.fill",
        "Dinner": "fork.knife",
        "Beverages": "cup.and.saucer.fill",
        "Entertainment": "gamecontroller.fill",
        "Housing": "house.fill",
        "Transport": "car.fill",
        "Food & Dining": "fork.knife",
        "Daily Essentials": "cart.fill",
        "Social & Gifts": "gift.fill",
        "Fitness & Learning": "book.fill",
        "Health": "cross.case.fill",
        "Other": "tag.fill",
        "住房相关": "house.fill",
        "交通出行": "car.fill",
        "餐饮美食": "fork.knife",
        "日常用品": "cart.fill",
        "关系社交": "gift.fill",
        "运动学习": "book.fill",
        "医疗健康": "cross.case.fill",
        "其他": "tag.fill",
    ]

    struct TemplateSeed {
        let id: String
        let name: String
        let iconName: String
    }

    static let officeSeedID = "seed.office"
    static let homeSeedID = "seed.home"
    static let notWorkingSeedID = "seed.notWorking"

    static var templates: [TemplateSeed] {
        [
            TemplateSeed(id: officeSeedID, name: String(localized: "Seed.Template.Office", defaultValue: "Working from Office"), iconName: "building.2.fill"),
            TemplateSeed(id: homeSeedID, name: String(localized: "Seed.Template.Home", defaultValue: "Working from Home"), iconName: "house.fill"),
            TemplateSeed(id: notWorkingSeedID, name: String(localized: "Seed.Template.NotWorking", defaultValue: "Not Working"), iconName: "sofa.fill"),
        ]
    }

    static func seedCategoryID(templateID: String, index: Int) -> String {
        "\(templateID)/\(index)"
    }

    @MainActor
    @discardableResult
    static func insertSeedTemplates(context: ModelContext) -> [BudgetTemplate] {
        let names = categoryNames
        return templates.map { seed in
            let template = BudgetTemplate(name: seed.name, iconName: seed.iconName)
            template.uuid = seed.id
            context.insert(template)
            for (index, name) in names.enumerated() {
                let category = TemplateCategory(name: name, amount: 0, sortOrder: index, iconName: categoryIcons[index])
                category.monthlyBudget = categoryMonthlyBudgets[index]
                category.uuid = seedCategoryID(templateID: seed.id, index: index)
                category.template = template
                context.insert(category)
            }
            return template
        }
    }

    @MainActor
    @discardableResult
    static func insertDefaultSettings(context: ModelContext, seeded: Bool) -> PlanSettings {
        let settings = PlanSettings()
        settings.monthlyBudgetMode = true
        if seeded {
            settings.setTemplateUUID(notWorkingSeedID, forWeekday: 1)
            for weekday in 2...6 {
                settings.setTemplateUUID(officeSeedID, forWeekday: weekday)
            }
            settings.setTemplateUUID(notWorkingSeedID, forWeekday: 7)
        }
        context.insert(settings)
        return settings
    }

    @MainActor
    static func seedIfNeeded(context: ModelContext) {
        let templateCount = (try? context.fetchCount(FetchDescriptor<BudgetTemplate>())) ?? 0
        let seeded = templateCount == 0 && !insertSeedTemplates(context: context).isEmpty

        let allCategories = (try? context.fetch(FetchDescriptor<TemplateCategory>())) ?? []
        for category in allCategories where category.iconName == "tag.fill" {
            if let icon = legacyDefaultIcons[category.name] {
                category.iconName = icon
            }
        }

        backfillCategoryIDs(context: context)

        let settingsCount = (try? context.fetchCount(FetchDescriptor<PlanSettings>())) ?? 0
        if settingsCount == 0 {
            insertDefaultSettings(context: context, seeded: seeded)
        }
        try? context.save()
        SyncDeduplication.mergeDuplicates(context: context)
    }

    static func legacyCategoryID(templateUUID: String, sortOrder: Int, name: String) -> String {
        "\(templateUUID)/\(sortOrder)/\(name)"
    }

    @MainActor
    static func backfillCategoryIDs(context: ModelContext) {
        let unidentified = (try? context.fetch(FetchDescriptor<TemplateCategory>(predicate: #Predicate { $0.uuid == "" }))) ?? []
        for category in unidentified {
            category.uuid = legacyCategoryID(
                templateUUID: category.template?.uuid ?? "",
                sortOrder: category.sortOrder,
                name: category.name
            )
        }

        let dayScope = SpendScope.day.rawValue
        let unlinked = FetchDescriptor<SpendEntry>(predicate: #Predicate { $0.categoryID == "" && $0.scopeRaw == dayScope })
        let entries = (try? context.fetch(unlinked)) ?? []
        guard !entries.isEmpty else { return }

        let templates = (try? context.fetch(FetchDescriptor<BudgetTemplate>(sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.uuid)]))) ?? []
        let engine = BudgetEngine(
            templates: templates,
            overrides: (try? context.fetch(FetchDescriptor<DayOverride>())) ?? [],
            entries: [],
            settings: ((try? context.fetch(FetchDescriptor<PlanSettings>())) ?? []).primary
        )
        for entry in entries {
            let candidates = (engine.template(for: entry.dayKey).map { [$0] } ?? []) + templates
            let match = candidates.lazy
                .flatMap(\.sortedCategories)
                .first { $0.name == entry.categoryName }
            if let match {
                entry.categoryID = match.uuid
            }
        }
    }

    private static let sampleAmounts: [String: [Decimal]] = [
        "building.2.fill": [8, 15, 20, 6, 5],
        "house.fill": [6, 8, 18, 4, 5],
        "sofa.fill": [7, 12, 22, 5, 15],
    ]

    @MainActor
    static func seedSampleDataIfRequested(context: ModelContext) {
        guard UserDefaults.standard.bool(forKey: "seedSampleData") else { return }
        let existingEntries = (try? context.fetch(FetchDescriptor<SpendEntry>())) ?? []

        let templates = (try? context.fetch(FetchDescriptor<BudgetTemplate>())) ?? []

        for template in templates {
            guard let amounts = sampleAmounts[template.iconName] else { continue }
            for category in template.sortedCategories where category.amount == 0 && category.monthlyBudget == 0 {
                guard category.sortOrder < amounts.count else { continue }
                category.amount = amounts[category.sortOrder]
            }
        }

        let settings = ((try? context.fetch(FetchDescriptor<PlanSettings>())) ?? []).primary
        let engine = BudgetEngine(templates: templates, overrides: [], entries: [], settings: settings)

        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)
        let daysWithData = Set(existingEntries.map { calendar.startOfDay(for: $0.dayKey) })
        guard let start = calendar.date(byAdding: .month, value: -4, to: today) else { return }

        var day = start
        while day < today {
            if daysWithData.contains(day) {
                guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
                day = next
                continue
            }
            if let template = engine.template(for: day) {
                for category in template.sortedCategories {
                    if Int.random(in: 0..<10) == 0 { continue }
                    let factor = Double.random(in: 0.55...1.3)
                    let monthlyBase = engine.monthlyCategoryBudget(for: category)
                    let base = category.monthlyBudget > 0
                        ? monthlyBase.doubleValue / 30
                        : (category.amount > 0 ? category.amount.doubleValue : 10)
                    let total = (base * factor).rounded()
                    guard total > 0 else { continue }
                    let entry = SpendEntry(dayKey: day, categoryName: category.name, categoryID: category.uuid, amount: Decimal(total))
                    let hour = 8 + category.sortOrder * 3
                    entry.timestamp = calendar.date(bySettingHour: min(hour, 21), minute: Int.random(in: 0..<60), second: 0, of: day) ?? day
                    context.insert(entry)
                }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        try? context.save()
    }
}
