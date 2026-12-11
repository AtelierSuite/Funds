import Foundation
import Testing

struct AutoExportScheduleTests {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 9) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    @Test func disabledNeverDue() {
        let now = date(2026, 6, 15)
        #expect(!AutoExportSchedule.weekly.isDue(
            enabled: false,
            lastExportDate: nil,
            now: now,
            calendar: calendar
        ))
        #expect(!AutoExportSchedule.monthly.isDue(
            enabled: false,
            lastExportDate: date(2026, 1, 1),
            now: now,
            calendar: calendar
        ))
    }

    @Test func nilLastExportDateIsDueWhenEnabled() {
        let now = date(2026, 6, 15)
        #expect(AutoExportSchedule.weekly.isDue(
            enabled: true,
            lastExportDate: nil,
            now: now,
            calendar: calendar
        ))
        #expect(AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: nil,
            now: now,
            calendar: calendar
        ))
    }

    @Test func weeklyScheduleBoundary() {
        let last = date(2026, 6, 1, hour: 10)
        #expect(!AutoExportSchedule.weekly.isDue(
            enabled: true,
            lastExportDate: last,
            now: date(2026, 6, 8, hour: 9),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.weekly.isDue(
            enabled: true,
            lastExportDate: last,
            now: date(2026, 6, 8, hour: 10),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.weekly.isDue(
            enabled: true,
            lastExportDate: last,
            now: date(2026, 6, 10, hour: 10),
            calendar: calendar
        ))
    }

    @Test func monthlyScheduleAndMonthEndBoundary() {
        let juneStart = date(2026, 6, 10, hour: 12)
        #expect(!AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: juneStart,
            now: date(2026, 7, 9, hour: 12),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: juneStart,
            now: date(2026, 7, 10, hour: 12),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: juneStart,
            now: date(2026, 7, 20, hour: 12),
            calendar: calendar
        ))

        let janEnd = date(2026, 1, 31, hour: 8)
        #expect(!AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: janEnd,
            now: date(2026, 2, 27, hour: 8),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: janEnd,
            now: date(2026, 2, 28, hour: 8),
            calendar: calendar
        ))
        #expect(AutoExportSchedule.monthly.isDue(
            enabled: true,
            lastExportDate: janEnd,
            now: date(2026, 3, 1, hour: 8),
            calendar: calendar
        ))
    }
}

@MainActor
struct CSVExporterTests {
    @Test func entriesCSVFormatsAndEscapesFields() throws {
        let fixture = try BudgetFixture()
        let specialCategory = fixture.addCategory("Food, \"Dining\"", amount: 25, to: fixture.office)
        let day = fixture.date(2026, 6, 15)

        let second = fixture.spend(18.5, on: day, to: specialCategory)
        second.timestamp = fixture.date(2026, 6, 15, hour: 19)
        second.note = "Dinner, \"Special\""

        let first = fixture.spend(4, on: day, to: fixture.officeCoffee)
        first.timestamp = fixture.date(2026, 6, 15, hour: 9)
        first.note = "Morning espresso"

        let csv = BudgetCSVFormatter.entriesCSV(
            [second, first],
            categories: [specialCategory, fixture.officeCoffee]
        )
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let currency = Locale.current.currency?.identifier ?? "USD"

        #expect(lines.count == 3)
        #expect(lines[0] == "Date,Time,Category,Amount,Currency,Note")
        #expect(lines[1].contains(",Coffee,4,\(currency),Morning espresso"))
        #expect(lines[2].contains(",\"Food, \"\"Dining\"\"\",18.5,\(currency),\"Dinner, \"\"Special\"\"\""))
    }

    @Test func monthlyBudgetsCSVPrefersMonthlyBudgetAndEscapes() throws {
        let fixture = try BudgetFixture()
        fixture.officeLunch.monthlyBudget = 320
        let special = fixture.addCategory("Snacks, \"Treats\"", amount: 12, to: fixture.office)
        special.monthlyBudget = 90
        fixture.addCategory("Transit", amount: 45, to: fixture.home)

        let template = BudgetTemplate(name: "Extra", iconName: "star.fill")
        template.createdAt = fixture.off.createdAt.addingTimeInterval(60)
        fixture.context.insert(template)
        let higherLunch = fixture.addCategory("Lunch", amount: 0, to: template)
        higherLunch.monthlyBudget = 400
        try fixture.context.save()

        let csv = BudgetCSVFormatter.monthlyBudgetsCSV(templates: [fixture.office, fixture.home, fixture.off, template])
        let lines = csv.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        let currency = Locale.current.currency?.identifier ?? "USD"

        #expect(lines.first == "Category,Budget,Currency")
        #expect(lines.contains("Lunch,400,\(currency)"))
        #expect(lines.contains("\"Snacks, \"\"Treats\"\"\",90,\(currency)"))
        #expect(lines.contains("Transit,45,\(currency)"))
        #expect(!lines.contains("Lunch,320,\(currency)"))
        #expect(!lines.contains("Lunch,10,\(currency)"))
    }
}
