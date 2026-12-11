import Foundation

enum AutoExportSchedule: String, CaseIterable, Identifiable {
    case weekly
    case monthly

    var id: String { rawValue }

    func isDue(
        enabled: Bool,
        lastExportDate: Date?,
        now: Date = .now,
        calendar: Calendar = .current
    ) -> Bool {
        guard enabled else { return false }
        guard let lastExportDate else { return true }
        let nextDue: Date
        switch self {
        case .weekly:
            nextDue = calendar.date(byAdding: .day, value: 7, to: lastExportDate) ?? lastExportDate
        case .monthly:
            nextDue = calendar.date(byAdding: .month, value: 1, to: lastExportDate) ?? lastExportDate
        }
        return now >= nextDue
    }
}

enum BudgetCSVFormatter {
    static func entriesCSV(_ entries: [SpendEntry], categories: [TemplateCategory]) -> String {
        var namesByID: [String: String] = [:]
        for category in categories where !category.uuid.isEmpty {
            namesByID[category.uuid] = category.name
        }
        var csv = "Date,Time,Category,Amount,Currency,Note\n"
        let currency = Locale.current.currency?.identifier ?? "USD"
        let dateFormat = Date.FormatStyle(date: .numeric, time: .omitted).locale(Locale(identifier: "en_US_POSIX"))
        let timeFormat = Date.FormatStyle(date: .omitted, time: .standard).locale(Locale(identifier: "en_US_POSIX"))
        for entry in entries.sorted(by: { $0.timestamp < $1.timestamp }) {
            let fields = [
                entry.dayKey.formatted(dateFormat),
                entry.timestamp.formatted(timeFormat),
                escape(namesByID[entry.categoryID] ?? entry.categoryName),
                "\(entry.amount)",
                currency,
                escape(entry.note),
            ]
            csv += fields.joined(separator: ",") + "\n"
        }
        return csv
    }

    static func monthlyBudgetsCSV(templates: [BudgetTemplate]) -> String {
        let engine = BudgetEngine(templates: templates, overrides: [], entries: [], settings: nil)
        var csv = "Category,Budget,Currency\n"
        let currency = Locale.current.currency?.identifier ?? "USD"
        for category in engine.monthlyCategories {
            let budget = engine.monthlyCategoryBudget(for: category)
            csv += [escape(category.name), "\(budget)", currency]
                .joined(separator: ",") + "\n"
        }
        return csv
    }

    static func escape(_ field: String) -> String {
        if field.contains(",") || field.contains("\"") || field.contains("\n") {
            return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return field
    }
}
