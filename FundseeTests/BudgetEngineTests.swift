import Foundation
import Testing

@MainActor
struct DateHelperTests {
    @Test func weekFollowsCalendarFirstWeekday() throws {
        let monday = try BudgetFixture(firstWeekday: 2)
        let mondayWeek = try monday.engine().weekInterval(containing: monday.date(2026, 6, 3))
        #expect(mondayWeek.start == monday.date(2026, 6, 1))
        #expect(mondayWeek.end == monday.date(2026, 6, 8))

        let sunday = try BudgetFixture(firstWeekday: 1)
        let sundayWeek = try sunday.engine().weekInterval(containing: sunday.date(2026, 6, 3))
        #expect(sundayWeek.start == sunday.date(2026, 5, 31))
        #expect(sundayWeek.end == sunday.date(2026, 6, 7))
    }

    @Test func daysInWeekAreHalfOpen() throws {
        let fixture = try BudgetFixture()
        let engine = try fixture.engine()
        let days = engine.days(in: engine.weekInterval(containing: fixture.date(2026, 6, 3)))
        #expect(days.count == 7)
        #expect(days.first == fixture.date(2026, 6, 1))
        #expect(days.last == fixture.date(2026, 6, 7))
    }

    @Test func weeksInMonthCoverEveryDay() throws {
        let fixture = try BudgetFixture()
        let engine = try fixture.engine()
        let weeks = engine.weeks(inMonthContaining: fixture.date(2026, 6, 15))
        #expect(weeks.map(\.start) == [1, 8, 15, 22, 29].map { fixture.date(2026, 6, $0) })

        let month = engine.monthInterval(containing: fixture.date(2026, 6, 15))
        #expect(engine.weekStarts(in: month).count == 5)

        let july = engine.monthInterval(containing: fixture.date(2026, 7, 1))
        #expect(engine.weekStarts(in: july).map { fixture.calendar.component(.day, from: $0) } == [6, 13, 20, 27])
        #expect(engine.weeks(inMonthContaining: fixture.date(2026, 7, 1)).first?.start == fixture.date(2026, 6, 29))
    }
}

@MainActor
struct TemplateResolutionTests {
    @Test func weekdayPlanPicksTemplate() throws {
        let fixture = try BudgetFixture()
        let engine = try fixture.engine()
        #expect(engine.template(for: fixture.date(2026, 6, 1)) === fixture.office)
        #expect(engine.template(for: fixture.date(2026, 6, 6)) === fixture.off)
        #expect(engine.template(for: fixture.date(2026, 6, 7)) === fixture.off)
        #expect(engine.baseBudget(for: fixture.date(2026, 6, 1)) == 15)
        #expect(engine.baseBudget(for: fixture.date(2026, 6, 7)) == 20)
    }

    @Test func overrideWinsOverWeekdayPlan() throws {
        let fixture = try BudgetFixture()
        fixture.override(fixture.date(2026, 6, 2), with: fixture.home)
        let engine = try fixture.engine()
        #expect(engine.template(for: fixture.date(2026, 6, 2, hour: 15)) === fixture.home)
        #expect(engine.baseBudget(for: fixture.date(2026, 6, 2)) == 8)
        #expect(engine.template(for: fixture.date(2026, 6, 3)) === fixture.office)
    }

    @Test func unassignedWeekdayHasNoBudget() throws {
        let fixture = try BudgetFixture()
        fixture.settings.setTemplateUUID(nil, forWeekday: 4)
        let engine = try fixture.engine()
        #expect(engine.template(for: fixture.date(2026, 6, 3)) == nil)
        #expect(engine.baseBudget(for: fixture.date(2026, 6, 3)) == 0)
    }

    @Test func missingSettingsMeansNoBudget() throws {
        let fixture = try BudgetFixture()
        var engine = try fixture.engine()
        engine = BudgetEngine(templates: engine.templates, overrides: [], entries: [], settings: nil, calendar: fixture.calendar)
        #expect(engine.baseBudget(for: fixture.date(2026, 6, 1)) == 0)
        #expect(engine.carryover == .leaveAsIs)
        #expect(engine.weekBudget(containing: fixture.date(2026, 6, 1)) == 0)
    }
}

@MainActor
struct SpendingTests {
    @Test func daySpendingOnlyCountsDayScope() throws {
        let fixture = try BudgetFixture()
        let day = fixture.date(2026, 6, 2)
        fixture.spend(4, on: day)
        fixture.spend(3.5, on: day, category: "Coffee")
        fixture.spend(30, on: day, category: "Weekly", scope: .week)
        fixture.spend(40, on: day, category: "Monthly", scope: .month)
        let engine = try fixture.engine()
        #expect(engine.spent(on: day) == 7.5)
        #expect(engine.spent(on: day, category: fixture.officeLunch) == 4)
        #expect(engine.spent(on: day, category: fixture.officeCoffee) == 3.5)
        #expect(engine.remaining(for: day) == 7.5)
    }

    @Test func intervalSpendingExcludesTheNextWeekStart() throws {
        let fixture = try BudgetFixture()
        fixture.spend(5, on: fixture.date(2026, 5, 31))
        fixture.spend(6, on: fixture.date(2026, 6, 1))
        fixture.spend(7, on: fixture.date(2026, 6, 7))
        fixture.spend(100, on: fixture.date(2026, 6, 8))
        let engine = try fixture.engine()
        let week = engine.weekInterval(containing: fixture.date(2026, 6, 3))
        #expect(engine.spent(in: week) == 13)
    }

    @Test func spendingByScopeAndCategory() throws {
        let fixture = try BudgetFixture()
        let day = fixture.date(2026, 6, 2)
        fixture.spend(4, on: day)
        fixture.spend(6, on: fixture.date(2026, 6, 3))
        fixture.spend(2, on: day, category: "Coffee")
        fixture.spend(30, on: day, category: "Weekly", scope: .week)
        let engine = try fixture.engine()
        let week = engine.weekInterval(containing: day)
        #expect(engine.spent(in: week, scope: .day) == 12)
        #expect(engine.spent(in: week, scope: .week) == 30)
        let breakdown = engine.spentByCategory(in: week, scope: .day)
        #expect(breakdown.map(\.name) == ["Lunch", "Coffee"])
        #expect(breakdown.map(\.amount) == [10, 2])
    }

    @Test func breakdownTiesSortByName() throws {
        let fixture = try BudgetFixture()
        let day = fixture.date(2026, 6, 2)
        fixture.spend(5, on: day, category: "Lunch")
        fixture.spend(5, on: day, category: "Coffee")
        let engine = try fixture.engine()
        #expect(engine.spentByCategory(on: day).map(\.name) == ["Coffee", "Lunch"])
    }

    @Test func breakdownMergesDuplicateNamesAcrossCategoryIDsAndWhitespace() throws {
        let fixture = try BudgetFixture()
        fixture.officeLunch.iconName = "fork.knife"
        let day = fixture.date(2026, 6, 2)
        fixture.spend(6, on: day, to: fixture.officeLunch)
        fixture.spend(4, on: day, to: fixture.homeLunch)
        fixture.spend(2.5, on: day, category: "Lunch ")
        let engine = try fixture.engine()
        let month = engine.monthInterval(containing: day)
        let breakdown = engine.spentByCategory(in: month, scope: .day)
        #expect(breakdown.count == 1)
        #expect(breakdown.first?.name == "Lunch")
        #expect(breakdown.first?.amount == 12.5)
        #expect(breakdown.first?.iconName == "fork.knife")
    }

    @Test func recentAmountsAreDistinctAndNewestFirst() throws {
        let fixture = try BudgetFixture()
        let day = fixture.date(2026, 6, 2)
        fixture.spend(4, on: day, at: fixture.date(2026, 6, 2, hour: 8))
        fixture.spend(6, on: day, at: fixture.date(2026, 6, 2, hour: 9))
        fixture.spend(4, on: day, at: fixture.date(2026, 6, 2, hour: 10))
        fixture.spend(9, on: day, at: fixture.date(2026, 6, 2, hour: 11))
        fixture.spend(1, on: day, at: fixture.date(2026, 6, 2, hour: 7))
        fixture.spend(50, on: day, category: "Coffee", at: fixture.date(2026, 6, 2, hour: 12))
        let lunch = try fixture.engine().entries.filter { $0.categoryName == "Lunch" }
        #expect(BudgetEngine.recentAmounts(in: lunch) == [9, 4, 6])
        #expect(BudgetEngine.recentAmounts(in: lunch, limit: 0) == [])
    }
}

@MainActor
struct CarryoverTests {
    @Test func leaveAsIsKeepsEachDayAndMonthIndependent() throws {
        let fixture = try BudgetFixture()
        fixture.spend(1, on: fixture.date(2026, 6, 1))
        fixture.spend(10, on: fixture.date(2026, 5, 10))
        let engine = try fixture.engine()
        #expect(engine.effectiveBudget(for: fixture.date(2026, 6, 2)) == 15)
        #expect(engine.monthBudget(containing: fixture.date(2026, 6, 1)) == 35)
        #expect(engine.monthCarryover(for: fixture.date(2026, 6, 1)) == 0)
    }

    @Test func weekBudgetSumsDaysAndWeeklyExtra() throws {
        let fixture = try BudgetFixture()
        fixture.settings.weeklyOverallBudget = 30
        let engine = try fixture.engine()
        #expect(engine.weekBudget(containing: fixture.date(2026, 6, 3)) == 145)
    }

    @Test func weekSpentLeavesOutMonthScope() throws {
        let fixture = try BudgetFixture()
        let day = fixture.date(2026, 6, 2)
        fixture.spend(10, on: day)
        fixture.spend(20, on: day, category: "Weekly", scope: .week)
        fixture.spend(40, on: day, category: "Monthly", scope: .month)
        fixture.spend(80, on: fixture.date(2026, 6, 8))
        let engine = try fixture.engine()
        let week = engine.weekInterval(containing: day)
        #expect(engine.weekSpent(in: week) == 30)
        #expect(engine.spent(in: week) == 70)
    }

    @Test func nextMonthCarriesLastMonthsLeftover() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryover = .nextMonth
        fixture.settings.monthlyOverallBudget = 65
        fixture.spend(70, on: fixture.date(2026, 5, 10))
        let engine = try fixture.engine()
        let june = fixture.date(2026, 6, 15)
        #expect(engine.monthBaseBudget(containing: june) == 100)
        #expect(engine.monthBudget(containing: june) == 130)
        #expect(engine.monthBudget(containing: june, includeCarry: false) == 100)
        #expect(engine.monthCarryover(for: june) == 30)
    }

    @Test func nextMonthCarriesLastMonthsOverspend() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryover = .nextMonth
        fixture.settings.monthlyOverallBudget = 65
        fixture.spend(90, on: fixture.date(2026, 5, 10))
        fixture.spend(30, on: fixture.date(2026, 5, 15), category: "Monthly", scope: .month)
        let engine = try fixture.engine()
        let june = fixture.date(2026, 6, 15)
        #expect(engine.monthBudget(containing: june) == 80)
        #expect(engine.monthBudget(containing: june, includeCarry: false) == 100)
        #expect(engine.monthCarryover(for: june) == -20)
    }

    @Test func nextMonthReachesBackExactlyOneMonth() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryover = .nextMonth
        fixture.settings.monthlyOverallBudget = 65
        fixture.spend(10, on: fixture.date(2026, 4, 10))
        fixture.spend(100, on: fixture.date(2026, 5, 10))
        let engine = try fixture.engine()
        let june = fixture.date(2026, 6, 15)
        #expect(engine.monthBudget(containing: june) == 100)
        #expect(engine.monthCarryover(for: june) == 0)
    }

    @Test func legacyCarryoverRawValuesMapCleanly() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryoverRaw = "nextWeek"
        #expect(fixture.settings.carryover == .nextMonth)
        fixture.settings.carryoverRaw = "nextDay"
        #expect(fixture.settings.carryover == .leaveAsIs)
    }
}

@MainActor
struct MonthBudgetTests {
    @Test func monthBudgetAddsMonthlyExtra() throws {
        let fixture = try BudgetFixture()
        let engine = try fixture.engine()
        #expect(engine.monthBudget(containing: fixture.date(2026, 6, 15)) == 35)

        fixture.settings.weeklyOverallBudget = 10
        fixture.settings.monthlyOverallBudget = 50
        let withExtras = try fixture.engine()
        #expect(withExtras.monthBudget(containing: fixture.date(2026, 6, 15)) == 85)
    }

    @Test func monthBudgetToDateEqualsMonthBudget() throws {
        let fixture = try BudgetFixture()
        fixture.settings.monthlyOverallBudget = 50
        let engine = try fixture.engine()
        let budget = engine.monthBudgetToDate(containing: fixture.date(2026, 6, 1), asOf: fixture.date(2026, 6, 9, hour: 18))
        #expect(budget == 85)
    }

    @Test func monthlyCategoriesPreferHigherBudgetAcrossTemplates() throws {
        let fixture = try BudgetFixture()
        let imported = BudgetTemplate(name: "Imported", iconName: "wallet.bifold.fill")
        imported.createdAt = fixture.off.createdAt.addingTimeInterval(60)
        fixture.context.insert(imported)
        let lunch = fixture.addCategory("Lunch", amount: 0, to: imported)
        lunch.monthlyBudget = 300
        let engine = try fixture.engine()
        let resolvedLunch = try #require(engine.monthlyCategories.first { $0.name == "Lunch" })
        #expect(engine.monthlyCategoryBudget(for: resolvedLunch) == 300)
        #expect(engine.monthlyCategoriesBudgetTotal == 325)
    }

    @Test func yearBudgetSumsTwelveMonthsBaseBudget() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryover = .nextMonth
        fixture.settings.monthlyOverallBudget = 65
        fixture.spend(70, on: fixture.date(2025, 12, 10))
        let engine = try fixture.engine()
        #expect(engine.yearBudget(containing: fixture.date(2026, 6, 1)) == 1200)
    }

    @Test func monthSpendingIncludesEveryScope() throws {
        let fixture = try BudgetFixture()
        fixture.spend(5, on: fixture.date(2026, 5, 31))
        fixture.spend(10, on: fixture.date(2026, 6, 1))
        fixture.spend(20, on: fixture.date(2026, 6, 15), category: "Weekly", scope: .week)
        fixture.spend(30, on: fixture.date(2026, 6, 30), category: "Monthly", scope: .month)
        fixture.spend(40, on: fixture.date(2026, 7, 1))
        let engine = try fixture.engine()
        let month = engine.monthInterval(containing: fixture.date(2026, 6, 1))
        #expect(engine.spent(in: month) == 60)
        #expect(engine.spent(in: month, scope: .month) == 30)
    }

    @Test func weeklyExtraSpentOnlyCountsWeeksStartingInMonth() throws {
        let fixture = try BudgetFixture()
        fixture.spend(7, on: fixture.date(2026, 6, 30), category: "Weekly", scope: .week)
        fixture.spend(9, on: fixture.date(2026, 7, 2), category: "Weekly", scope: .week)
        fixture.spend(3, on: fixture.date(2026, 7, 7), category: "Weekly", scope: .week)
        let engine = try fixture.engine()
        #expect(engine.weeklyExtraSpent(in: engine.monthInterval(containing: fixture.date(2026, 6, 1))) == 16)
        #expect(engine.weeklyExtraSpent(in: engine.monthInterval(containing: fixture.date(2026, 7, 1))) == 3)
    }

    @Test func categoryBudgetComparisonsComputeMonthlyAnnualAndUnbudgetedRows() throws {
        let fixture = try BudgetFixture()
        fixture.officeLunch.iconName = "fork.knife"
        let day = fixture.date(2026, 6, 2)
        fixture.spend(6, on: day, to: fixture.officeLunch)
        fixture.spend(4, on: day, to: fixture.homeLunch)
        fixture.spend(7, on: day, category: "Snacks")
        fixture.spend(50, on: day, category: "Monthly", scope: .month)
        let engine = try fixture.engine()

        let monthlyRows = engine.categoryBudgetComparisons(in: engine.monthInterval(containing: day), months: 1)
        #expect(monthlyRows.map(\.name) == ["Lunch", "Coffee", "Fun", "Snacks"])
        let lunch = try #require(monthlyRows.first { $0.name == "Lunch" })
        #expect(lunch.budget == 10)
        #expect(lunch.spent == 10)
        #expect(lunch.iconName == "fork.knife")
        let snacks = try #require(monthlyRows.first { $0.name == "Snacks" })
        #expect(snacks.id == "unbudgeted:Snacks")
        #expect(snacks.budget == 0)
        #expect(snacks.spent == 7)
        #expect(snacks.iconName == "tag.fill")
        #expect(!monthlyRows.contains { $0.name == "Monthly" })

        let annualRows = engine.categoryBudgetComparisons(in: engine.yearInterval(containing: day), months: 12)
        let annualLunch = try #require(annualRows.first { $0.name == "Lunch" })
        #expect(annualLunch.budget == 120)
        #expect(annualLunch.spent == 10)
        let annualFun = try #require(annualRows.first { $0.name == "Fun" })
        #expect(annualFun.budget == 240)
        #expect(annualFun.spent == 0)
    }

    @Test func categoryBudgetComparisonsFilterZeroBudgetZeroSpendWhenActiveRowsExist() throws {
        let fixture = try BudgetFixture()
        fixture.officeLunch.amount = 0
        fixture.officeCoffee.amount = 0
        fixture.homeLunch.amount = 0
        fixture.offFun.amount = 0
        let emptyEngine = try fixture.engine()
        let month = emptyEngine.monthInterval(containing: fixture.date(2026, 6, 1))
        #expect(emptyEngine.categoryBudgetComparisons(in: month, months: 1).count == 3)

        let imported = BudgetTemplate(name: "Imported", iconName: "wallet.bifold.fill")
        fixture.context.insert(imported)
        let groceries = fixture.addCategory("Groceries", amount: 0, to: imported)
        groceries.monthlyBudget = 300
        fixture.spend(25, on: fixture.date(2026, 6, 5), category: "Dining")
        let activeEngine = try fixture.engine()

        let rows = activeEngine.categoryBudgetComparisons(in: month, months: 1)
        #expect(rows.map(\.name) == ["Groceries", "Dining"])
        #expect(rows.first { $0.name == "Groceries" }?.budget == 300)
        #expect(rows.first { $0.name == "Dining" }?.spent == 25)
    }

    @Test func entriesForCategoryMatchesBudgetedAndUnbudgetedRows() throws {
        let fixture = try BudgetFixture()
        let june1 = fixture.date(2026, 6, 1)
        let june2 = fixture.date(2026, 6, 2)
        let june3 = fixture.date(2026, 6, 3)
        let may31 = fixture.date(2026, 5, 31)

        let olderLunch = fixture.spend(4, on: june1, to: fixture.officeLunch)
        olderLunch.timestamp = fixture.date(2026, 6, 1, hour: 12)
        let middleLunch = fixture.spend(6, on: june2, to: fixture.homeLunch)
        middleLunch.timestamp = fixture.date(2026, 6, 2, hour: 13)
        let newestLunch = fixture.spend(3, on: june3, category: "Lunch ", at: fixture.date(2026, 6, 3, hour: 14))
        fixture.spend(20, on: june2, category: "Lunch", scope: .week)
        fixture.spend(50, on: june2, category: "Lunch", scope: .month)
        fixture.spend(9, on: may31, to: fixture.officeLunch)

        let olderSnack = fixture.spend(5, on: june1, category: "Snacks", at: fixture.date(2026, 6, 1, hour: 15))
        let newerSnack = fixture.spend(7, on: june3, category: "Snacks ", at: fixture.date(2026, 6, 3, hour: 16))
        fixture.spend(12, on: june2, category: "Coffee")

        let engine = try fixture.engine()
        let month = engine.monthInterval(containing: june2)

        let lunchEntries = engine.entries(in: month, forCategoryNamed: "Lunch", categoryID: fixture.officeLunch.uuid)
        #expect(lunchEntries.map(\.amount) == [3, 6, 4])
        #expect(lunchEntries.map(\.timestamp) == [newestLunch.timestamp, middleLunch.timestamp, olderLunch.timestamp])

        let snackEntries = engine.entries(in: month, forCategoryNamed: "Snacks", categoryID: "unbudgeted:Snacks")
        #expect(snackEntries.map(\.amount) == [7, 5])
        #expect(snackEntries.map(\.timestamp) == [newerSnack.timestamp, olderSnack.timestamp])
    }

    @Test func yearBudgetToDateSumsStartedMonthsWithoutCarryover() throws {
        let fixture = try BudgetFixture()
        fixture.settings.carryover = .nextMonth
        fixture.settings.monthlyOverallBudget = 65
        fixture.spend(70, on: fixture.date(2025, 12, 10))
        let engine = try fixture.engine()
        let yearDate = fixture.date(2026, 1, 1)

        #expect(engine.yearBudgetToDate(containing: yearDate, asOf: fixture.date(2025, 12, 31)) == 0)
        #expect(engine.yearBudgetToDate(containing: yearDate, asOf: fixture.date(2026, 1, 1)) == 100)
        #expect(engine.yearBudgetToDate(containing: yearDate, asOf: fixture.date(2026, 6, 15)) == 600)
        #expect(engine.yearBudgetToDate(containing: yearDate, asOf: fixture.date(2026, 12, 31)) == engine.yearBudget(containing: yearDate))
        #expect(engine.yearBudget(containing: yearDate) == 1200)
    }
}

struct CurrencyFormattingTests {
    @Test func formatsLargeAmountsWithKSuffix() {
        let zhCN = Locale(identifier: "zh_CN")
        let enUS = Locale(identifier: "en_US")
        #expect(Decimal(180000).currencyString(code: "CNY", locale: zhCN) == "¥180k")
        #expect(Decimal(180000).currencyString(code: "USD", locale: enUS) == "$180k")
        #expect(Decimal(string: "137442.36")!.currencyString(code: "CNY", locale: zhCN) == "¥137.44k")
        #expect(Decimal(1500).currencyString(code: "CNY", locale: zhCN) == "¥1.5k")
        #expect(Decimal(1000).currencyString(code: "CNY", locale: zhCN) == "¥1k")
        #expect(Decimal(49955).currencyString(code: "USD", locale: enUS) == "$49.96k")
        #expect(Decimal(6500).currencyString(code: "USD", locale: enUS) == "$6.5k")
        #expect(Decimal(-4884).currencyString(code: "CNY", locale: zhCN) == "-¥4.88k")
    }

    @Test func formatsAmountsBelowOneThousandWithoutTrailingZeros() {
        let zhCN = Locale(identifier: "zh_CN")
        #expect(Decimal(30).currencyString(code: "CNY", locale: zhCN) == "¥30")
        #expect(Decimal(0).currencyString(code: "CNY", locale: zhCN) == "¥0")
        #expect(Decimal(string: "29.55")!.currencyString(code: "CNY", locale: zhCN) == "¥29.55")
        #expect(Decimal(string: "19.90")!.currencyString(code: "CNY", locale: zhCN) == "¥19.9")
        #expect(Decimal(string: "999.999")!.currencyString(code: "CNY", locale: zhCN) == "¥1k")
    }
}
