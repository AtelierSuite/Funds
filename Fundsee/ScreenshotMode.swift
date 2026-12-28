import Foundation
import SwiftData

extension Date {
    static var budgetDate: Date {
        #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
        Calendar.current.date(from: DateComponents(year: 2026, month: 10, day: 23, hour: 9, minute: 41))!
        #else
        .now
        #endif
    }
}

#if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
@MainActor
enum ScreenshotMode {
    static func makeContainer() throws -> ModelContainer {
        let schema = AppGroup.schema
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = container.mainContext
        let japanese = Locale.preferredLanguages.first?.hasPrefix("ja") == true
        let names = japanese ? ["セミナーの活動日", "企画会議", "お祭りの準備"] : ["Seminar day", "Planning day", "Festival prep"]
        let categories = japanese ? ["朝ごはん", "学食", "部活用品", "お茶会", "交通費"] : ["Breakfast", "Café", "Club supplies", "Tea party", "Transit"]
        let notes = japanese ? ["駅前のパン屋", "給食部のお弁当", "ゲーム開発部の画材", "トリニティの紅茶", "アビドス行きの切符"] :
            ["Station bakery", "Lunch club bento", "Game club art kit", "Trinity tea", "Train to Abydos"]
        let symbols = ["sunrise.fill", "fork.knife", "pencil.and.ruler.fill", "cup.and.saucer.fill", "tram.fill"]
        let amounts = [5, 10, 14, 6, 5]
        let multiplier = japanese ? 100 : 1
        let plans = DefaultData.insertSeedTemplates(context: context)
        let settings = DefaultData.insertDefaultSettings(context: context, seeded: true)
        settings.weeklyOverallBudget = Decimal(35 * multiplier)
        settings.monthlyOverallBudget = Decimal(120 * multiplier)
        settings.createdAt = .budgetDate
        for (index, plan) in plans.enumerated() {
            plan.name = names[index]
            plan.createdAt = Date.budgetDate.addingTimeInterval(Double(index))
            for (number, category) in plan.sortedCategories.enumerated() {
                category.name = categories[number]
                category.iconName = symbols[number]
                category.amount = Decimal(amounts[number] * multiplier)
            }
        }
        settings.setTemplateUUID(plans[1].uuid, forWeekday: 4)
        settings.setTemplateUUID(plans[2].uuid, forWeekday: 7)
        let calendar = Calendar.current
        for offset in 0..<296 {
            let day = calendar.date(byAdding: .day, value: -offset, to: Date.budgetDate)!
            let weekday = calendar.component(.weekday, from: day)
            guard let plan = plans.first(where: { $0.uuid == settings.templateUUID(forWeekday: weekday) }) else { continue }
            for (index, category) in plan.sortedCategories.enumerated() {
                let today = [4, 8, 6, 0, 3]
                let cost = offset == 0 ? today[index] : (offset * 17 + offset / 7 * 5 + index * 11) % (amounts[index] + 6)
                guard cost > 0 else { continue }
                let entry = SpendEntry(dayKey: day, categoryName: category.name, categoryID: category.uuid, amount: Decimal(cost * multiplier))
                entry.timestamp = day.addingTimeInterval(Double(index - 4) * 1200)
                entry.note = notes[index]
                context.insert(entry)
            }
        }
        try context.save()
        return container
    }
}
#endif
