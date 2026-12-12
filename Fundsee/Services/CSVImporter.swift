import Foundation
import SwiftData

struct ImportSummary: Equatable {
    var importedTransactions = 0
    var skippedDuplicates = 0
    var skippedNonExpense = 0
    var importedBudgets = 0
    var createdCategories = 0

    mutating func merge(_ other: ImportSummary) {
        importedTransactions += other.importedTransactions
        skippedDuplicates += other.skippedDuplicates
        skippedNonExpense += other.skippedNonExpense
        importedBudgets += other.importedBudgets
        createdCategories += other.createdCategories
    }
}

enum CSVImporter {
    private static let categoryAliases: [String: String] = [
        "交通": "交通出行",
    ]

    private static let defaultCategoryIcons: [String: String] = [
        "住房相关": "house.fill",
        "交通出行": "car.fill",
        "餐饮美食": "fork.knife",
        "日常用品": "cart.fill",
        "关系社交": "gift.fill",
        "运动学习": "book.fill",
        "医疗健康": "cross.case.fill",
        "其他": "tag.fill",
    ]

    @MainActor
    static func importFile(from url: URL, context: ModelContext) throws -> ImportSummary {
        if url.pathExtension.lowercased() == "numbers" {
            return try importNumbers(from: url, context: context)
        }
        return try importCSV(from: url, context: context)
    }

    @MainActor
    static func importCSV(from url: URL, context: ModelContext) throws -> ImportSummary {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        let raw = try String(contentsOf: url, encoding: .utf8)
        let rows = parseCSV(raw)
        guard let header = rows.first?.map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }),
              !header.isEmpty else {
            return ImportSummary()
        }

        let cellRows = rows.dropFirst().map { $0.map(NumbersCellValue.string) }
        if header.contains("预算") || header.contains("Budget") {
            return try importBudgetCells(cellRows, header: header, context: context)
        }
        return try importTransactionCells(cellRows, header: header, context: context)
    }

    @MainActor
    static func importNumbers(from url: URL, context: ModelContext) throws -> ImportSummary {
        let accessed = url.startAccessingSecurityScopedResource()
        defer {
            if accessed { url.stopAccessingSecurityScopedResource() }
        }
        let document = try NumbersArchive.read(from: url)
        var summary = ImportSummary()
        var handledBudgetIndices: Set<Int> = []

        for (idx, table) in document.tables.enumerated() {
            guard let firstRow = table.rows.first else { continue }
            let header = firstRow.map { cellString($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            let isBudgetSheet = table.sheetName.caseInsensitiveCompare("Budget") == .orderedSame
                || header.contains(where: { $0 == "预算" || $0.caseInsensitiveCompare("Budget") == .orderedSame })
            if isBudgetSheet {
                handledBudgetIndices.insert(idx)
                let part = try importBudgetCells(Array(table.rows.dropFirst()), header: header, context: context)
                summary.merge(part)
            }
        }

        for (idx, table) in document.tables.enumerated() where !handledBudgetIndices.contains(idx) {
            guard let firstRow = table.rows.first else { continue }
            let header = firstRow.map { cellString($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            let isTransactionSheet = table.sheetName.caseInsensitiveCompare("Transactions") == .orderedSame
                || table.sheetName.caseInsensitiveCompare("Backup") == .orderedSame
                || header.contains(where: { $0 == "金额" || $0.caseInsensitiveCompare("Amount") == .orderedSame })
            if isTransactionSheet {
                let part = try importTransactionCells(Array(table.rows.dropFirst()), header: header, context: context)
                summary.merge(part)
            }
        }

        return summary
    }

    // MARK: - Budget Import

    @MainActor
    private static func importBudgetCells(_ rows: [[NumbersCellValue]], header: [String], context: ModelContext) throws -> ImportSummary {
        var summary = ImportSummary()
        let nameIdx = header.firstIndex(where: { $0 == "分类" || $0.lowercased() == "category" }) ?? 0
        let budgetIdx = header.firstIndex(where: { $0 == "预算" || $0.lowercased() == "budget" }) ?? 1

        var templates = try context.fetch(
            FetchDescriptor<BudgetTemplate>(sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.uuid)])
        )
        let template: BudgetTemplate
        if let first = templates.first {
            template = first
        } else {
            let created = BudgetTemplate(name: "Monthly Budget", iconName: "wallet.bifold.fill")
            context.insert(created)
            template = created
            templates = [created]
        }
        var existingByName: [String: [TemplateCategory]] = [:]
        for t in templates {
            for cat in t.sortedCategories {
                let normalized = cat.name.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !normalized.isEmpty else { continue }
                existingByName[normalized, default: []].append(cat)
            }
        }

        var nextOrder = (template.sortedCategories.last?.sortOrder ?? -1) + 1
        for row in rows {
            guard nameIdx < row.count, budgetIdx < row.count else { continue }
            let rawName = cellString(row[nameIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !rawName.isEmpty, rawName.lowercased() != "total" else { continue }
            let name = (categoryAliases[rawName] ?? rawName).trimmingCharacters(in: .whitespacesAndNewlines)
            guard let amount = cellDecimal(row[budgetIdx]) else { continue }

            if let matches = existingByName[name], !matches.isEmpty {
                for existing in matches {
                    existing.monthlyBudget = amount
                }
            } else {
                let category = TemplateCategory(
                    name: name,
                    amount: 0,
                    sortOrder: nextOrder,
                    iconName: defaultCategoryIcons[name] ?? "tag.fill"
                )
                category.monthlyBudget = amount
                category.template = template
                context.insert(category)
                existingByName[name] = [category]
                nextOrder += 1
                summary.createdCategories += 1
            }
            summary.importedBudgets += 1
        }

        let settings = ((try? context.fetch(FetchDescriptor<PlanSettings>())) ?? []).primary
            ?? DefaultData.insertDefaultSettings(context: context, seeded: false)
        settings.monthlyBudgetMode = true

        try context.save()
        return summary
    }

    // MARK: - Transaction Import

    @MainActor
    private static func importTransactionCells(_ rows: [[NumbersCellValue]], header: [String], context: ModelContext) throws -> ImportSummary {
        var summary = ImportSummary()
        let lower = header.map { $0.lowercased() }

        let dateIdx = lower.firstIndex(where: { $0 == "日期" || $0 == "date" }) ?? 0
        let typeIdx = lower.firstIndex(where: { $0 == "类型" || $0 == "type" })
        let amountIdx = lower.firstIndex(where: { $0 == "金额" || $0 == "amount" }) ?? 2
        let catIdx = lower.firstIndex(where: { $0 == "分类" || $0 == "category" }) ?? 3
        let noteIdx = lower.firstIndex(where: { $0 == "备注" || $0 == "note" })
        let timeIdx = lower.firstIndex(where: { $0 == "time" || $0 == "时间" })

        let template = try primaryTemplate(context: context)
        let allTemplates = (try? context.fetch(FetchDescriptor<BudgetTemplate>())) ?? [template]
        var categoriesByName: [String: TemplateCategory] = [:]
        for t in allTemplates {
            for cat in t.sortedCategories where categoriesByName[cat.name] == nil {
                categoriesByName[cat.name] = cat
            }
        }
        var nextOrder = (template.sortedCategories.last?.sortOrder ?? -1) + 1

        let existingEntries = (try? context.fetch(FetchDescriptor<SpendEntry>())) ?? []
        var existingKeys: Set<String> = Set(existingEntries.map {
            dedupKey(dayKey: $0.dayKey, category: $0.categoryName, amount: $0.amount, note: $0.note)
        })

        let calendar = Calendar.current
        for row in rows {
            guard dateIdx < row.count, amountIdx < row.count, catIdx < row.count else { continue }
            if let typeIdx, typeIdx < row.count {
                let kind = cellString(row[typeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !kind.isEmpty && kind != "支出" && kind != "支付" && kind.lowercased() != "expense" {
                    summary.skippedNonExpense += 1
                    continue
                }
            }

            let timeCell = timeIdx.flatMap { $0 < row.count ? row[$0] : nil }
            guard let timestamp = cellDateTime(row[dateIdx], timeCell: timeCell) else { continue }
            guard let amount = cellDecimal(row[amountIdx]), amount > 0 else { continue }

            let rawCat = cellString(row[catIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let catName = categoryAliases[rawCat] ?? (rawCat.isEmpty ? "其他" : rawCat)
            let note = noteIdx.flatMap { $0 < row.count ? cellString(row[$0]).trimmingCharacters(in: .whitespacesAndNewlines) : nil } ?? ""

            let category: TemplateCategory
            if let found = categoriesByName[catName] {
                category = found
            } else {
                let created = TemplateCategory(
                    name: catName,
                    amount: 0,
                    sortOrder: nextOrder,
                    iconName: defaultCategoryIcons[catName] ?? "tag.fill"
                )
                created.template = template
                context.insert(created)
                categoriesByName[catName] = created
                nextOrder += 1
                summary.createdCategories += 1
                category = created
            }

            let dayKey = calendar.startOfDay(for: timestamp)
            let key = dedupKey(dayKey: dayKey, category: catName, amount: amount, note: note)
            if existingKeys.contains(key) {
                summary.skippedDuplicates += 1
                continue
            }
            existingKeys.insert(key)

            let entry = SpendEntry(
                dayKey: dayKey,
                categoryName: category.name,
                categoryID: category.uuid,
                amount: amount,
                scope: .day
            )
            entry.timestamp = timestamp
            entry.note = note
            context.insert(entry)
            summary.importedTransactions += 1
        }

        try context.save()
        return summary
    }

    // MARK: - Helpers

    private static func cellString(_ cell: NumbersCellValue) -> String {
        switch cell {
        case .empty:
            return ""
        case .string(let s):
            return s
        case .number(let d):
            return "\(d)"
        case .date(let dt):
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = .current
            formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
            return formatter.string(from: dt)
        case .bool(let b):
            return b ? "true" : "false"
        }
    }

    private static func cellDecimal(_ cell: NumbersCellValue) -> Decimal? {
        switch cell {
        case .number(let d):
            return d
        case .string(let s):
            return parseDecimal(s)
        case .empty, .date, .bool:
            return nil
        }
    }

    private static func cellDateTime(_ cell: NumbersCellValue, timeCell: NumbersCellValue?) -> Date? {
        switch cell {
        case .date(let dt):
            if let timeCell {
                let timeStr = cellString(timeCell).trimmingCharacters(in: .whitespacesAndNewlines)
                if !timeStr.isEmpty {
                    let formatter = DateFormatter()
                    formatter.locale = Locale(identifier: "en_US_POSIX")
                    formatter.timeZone = .current
                    formatter.dateFormat = "yyyy-MM-dd"
                    if let combined = parseDateTime(formatter.string(from: dt), timeString: timeStr) {
                        return combined
                    }
                }
            }
            return dt
        case .string(let s):
            let timeStr = timeCell.map { cellString($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            return parseDateTime(s.trimmingCharacters(in: .whitespacesAndNewlines), timeString: timeStr)
        case .empty, .number, .bool:
            return nil
        }
    }

    @MainActor
    private static func primaryTemplate(context: ModelContext) throws -> BudgetTemplate {
        let templates = try context.fetch(FetchDescriptor<BudgetTemplate>(sortBy: [SortDescriptor(\.createdAt), SortDescriptor(\.uuid)]))
        if let first = templates.first {
            return first
        }
        let created = BudgetTemplate(name: "Monthly Budget", iconName: "wallet.bifold.fill")
        context.insert(created)
        return created
    }

    private static func dedupKey(dayKey: Date, category: String, amount: Decimal, note: String) -> String {
        let day = Int(dayKey.timeIntervalSince1970)
        return "\(day)|\(category)|\(amount)|\(note)"
    }

    private static func parseDecimal(_ raw: String) -> Decimal? {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "$", with: "")
        return Decimal(string: cleaned, locale: Locale(identifier: "en_US_POSIX"))
    }

    private static func parseDateTime(_ raw: String, timeString: String?) -> Date? {
        let combined = timeString.map { $0.isEmpty ? raw : "\(raw) \($0)" } ?? raw
        let normalized = combined
            .replacingOccurrences(of: "年", with: "-")
            .replacingOccurrences(of: "月", with: "-")
            .replacingOccurrences(of: "日", with: " ")
            .replacingOccurrences(of: "/", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        let formats = [
            "yyyy-MM-dd HH:mm:ss",
            "yyyy-MM-dd H:mm:ss",
            "yyyy-MM-dd HH:mm",
            "yyyy-MM-dd H:mm",
            "yyyy-MM-dd",
            "yyyy-M-d HH:mm:ss",
            "yyyy-M-d H:mm:ss",
            "yyyy-M-d HH:mm",
            "yyyy-M-d H:mm",
            "yyyy-M-d",
        ]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        for fmt in formats {
            formatter.dateFormat = fmt
            if let date = formatter.date(from: normalized) {
                return date
            }
        }
        if normalized.contains("-9-31") || normalized.contains("-09-31") {
            let fixed = normalized.replacingOccurrences(of: "-9-31", with: "-9-30")
                .replacingOccurrences(of: "-09-31", with: "-09-30")
            for fmt in formats {
                formatter.dateFormat = fmt
                if let date = formatter.date(from: fixed) {
                    return date
                }
            }
        }
        return nil
    }

    private static func parseCSV(_ content: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(content.replacingOccurrences(of: "\r\n", with: "\n"))
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" {
                    if i + 1 < chars.count && chars[i + 1] == "\"" {
                        field.append("\"")
                        i += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(ch)
                }
            } else {
                if ch == "\"" {
                    inQuotes = true
                } else if ch == "," {
                    row.append(field)
                    field = ""
                } else if ch == "\n" {
                    row.append(field)
                    if row.contains(where: { !$0.isEmpty }) {
                        rows.append(row)
                    }
                    row = []
                    field = ""
                } else {
                    field.append(ch)
                }
            }
            i += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            if row.contains(where: { !$0.isEmpty }) {
                rows.append(row)
            }
        }
        return rows
    }
}
