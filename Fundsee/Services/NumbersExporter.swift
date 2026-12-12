import Foundation

@MainActor
enum NumbersExporter {
    static func exportWorkbook(
        entries: [SpendEntry],
        categories: [TemplateCategory],
        templates: [BudgetTemplate]
    ) throws -> URL {
        guard let templateURL = Bundle.main.url(forResource: "Template", withExtension: "numbers") else {
            throw NumbersArchiveError.missingTemplate
        }
        let templateData = try Data(contentsOf: templateURL)
        let workbook = try workbookData(
            entries: entries,
            categories: categories,
            templates: templates,
            templateData: templateData
        )
        let stamp = Date.now.formatted(.iso8601.year().month().day())
        let outputURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("Funds-Export-\(stamp).numbers")
        try workbook.write(to: outputURL, options: .atomic)
        return outputURL
    }

    static func workbookData(
        entries: [SpendEntry],
        categories: [TemplateCategory],
        templates: [BudgetTemplate],
        templateData: Data
    ) throws -> Data {
        var namesByID: [String: String] = [:]
        for category in categories where !category.uuid.isEmpty {
            namesByID[category.uuid] = category.name
        }

        var transactionRows: [[NumbersCellValue]] = [
            [.string("日期"), .string("类型"), .string("金额"), .string("分类"), .string("备注")],
        ]
        for entry in entries.sorted(by: { $0.timestamp > $1.timestamp }) {
            let categoryName = namesByID[entry.categoryID] ?? entry.categoryName
            transactionRows.append([
                .date(entry.timestamp),
                .string("支出"),
                .number(entry.amount),
                .string(categoryName),
                .string(entry.note),
            ])
        }

        let engine = BudgetEngine(templates: templates, overrides: [], entries: [], settings: nil)
        var budgetRows: [[NumbersCellValue]] = [
            [.string("分类"), .string("预算"), .string("备注")],
        ]
        for category in engine.monthlyCategories {
            let budget = engine.monthlyCategoryBudget(for: category)
            budgetRows.append([
                .string(category.name),
                .number(budget),
                .string(""),
            ])
        }

        return try NumbersArchive.write(
            tables: [
                "Transactions": transactionRows,
                "Budget": budgetRows,
            ],
            templateData: templateData
        )
    }
}
