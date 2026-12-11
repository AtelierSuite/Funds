import Foundation

enum CSVExporter {
    static func entriesCSVString(_ entries: [SpendEntry], categories: [TemplateCategory]) -> String {
        BudgetCSVFormatter.entriesCSV(entries, categories: categories)
    }

    static func monthlyBudgetsCSVString(templates: [BudgetTemplate]) -> String {
        BudgetCSVFormatter.monthlyBudgetsCSV(templates: templates)
    }

    static func exportEntries(_ entries: [SpendEntry], categories: [TemplateCategory]) throws -> URL {
        let csv = entriesCSVString(entries, categories: categories)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Funds-Export-\(Date.now.formatted(.iso8601.year().month().day())).csv")
        try csv.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    static func exportMonthlyBudgets(_ templates: [BudgetTemplate]) throws -> URL {
        let csv = monthlyBudgetsCSVString(templates: templates)
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Funds-Budgets-\(Date.now.formatted(.iso8601.year().month().day())).csv")
        try csv.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    static func exportTemplates(_ templates: [BudgetTemplate]) throws -> URL {
        var csv = "Template,Category,Amount,Currency\n"
        let currency = Locale.current.currency?.identifier ?? "USD"
        for template in templates.sorted(by: { $0.createdAt < $1.createdAt }) {
            for category in template.sortedCategories {
                csv += [BudgetCSVFormatter.escape(template.name), BudgetCSVFormatter.escape(category.name), "\(category.amount)", currency]
                    .joined(separator: ",") + "\n"
            }
        }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("Funds-Templates.csv")
        try csv.data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }
}
