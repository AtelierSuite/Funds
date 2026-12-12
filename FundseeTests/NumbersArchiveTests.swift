import Foundation
import Testing

struct NumbersArchiveTests {
    private func templateURL() -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Fundsee/Template.numbers")
    }

    @Test func readsBundledTemplateWorkbook() throws {
        let document = try NumbersArchive.read(from: templateURL())
        #expect(document.tables.count == 2)

        let transactions = try #require(document.tables.first(where: { $0.sheetName == "Transactions" }))
        #expect(transactions.rows.first == [
            .string("日期"),
            .string("类型"),
            .string("金额"),
            .string("分类"),
            .string("备注"),
        ])

        let budget = try #require(document.tables.first(where: { $0.sheetName == "Budget" }))
        #expect(budget.rows.first == [
            .string("分类"),
            .string("预算"),
            .string("备注"),
        ])
    }

    @Test func roundTripsTransactionsAndBudgetWorkbook() throws {
        let templateData = try Data(contentsOf: templateURL())

        let txHeader: [NumbersCellValue] = [
            .string("日期"),
            .string("类型"),
            .string("金额"),
            .string("分类"),
            .string("备注"),
        ]
        let txRows: [[NumbersCellValue]] = [
            txHeader,
            [
                .date(Date(timeIntervalSinceReferenceDate: 757_382_400)),
                .string("支出"),
                .number(Decimal(string: "29.55", locale: Locale(identifier: "en_US_POSIX"))!),
                .string("餐饮美食"),
                .string("Ramen & Matcha"),
            ],
            [
                .date(Date(timeIntervalSinceReferenceDate: 757_468_800)),
                .string("支出"),
                .number(Decimal(6500)),
                .string("住房相关"),
                .string("月租"),
            ],
            [
                .date(Date(timeIntervalSinceReferenceDate: 757_555_200)),
                .string("支出"),
                .number(Decimal(string: "0.01", locale: Locale(identifier: "en_US_POSIX"))!),
                .string("其他"),
                .string(""),
            ],
            [
                .date(Date(timeIntervalSinceReferenceDate: 757_641_600)),
                .string("支出"),
                .number(Decimal(string: "-123456.78", locale: Locale(identifier: "en_US_POSIX"))!),
                .string("交通出行"),
                .string("Refund"),
            ],
        ]

        let budgetHeader: [NumbersCellValue] = [
            .string("分类"),
            .string("预算"),
            .string("备注"),
        ]
        let budgetRows: [[NumbersCellValue]] = [
            budgetHeader,
            [.string("餐饮美食"), .number(Decimal(2000)), .string("")],
            [.string("住房相关"), .number(Decimal(6500)), .string("Fixed")],
            [.string("交通出行"), .number(Decimal(string: "450.5", locale: Locale(identifier: "en_US_POSIX"))!), .string("")],
        ]

        let written = try NumbersArchive.write(
            tables: [
                "Transactions": txRows,
                "Budget": budgetRows,
            ],
            templateData: templateData
        )
        let decoded = try NumbersArchive.read(data: written)

        let decodedTx = try #require(decoded.tables.first(where: { $0.sheetName == "Transactions" }))
        #expect(decodedTx.rows == txRows)

        let decodedBudget = try #require(decoded.tables.first(where: { $0.sheetName == "Budget" }))
        #expect(decodedBudget.rows == budgetRows)
    }

    @Test func roundTripsMultiTileWorkbookOver300Rows() throws {
        let templateData = try Data(contentsOf: templateURL())

        var txRows: [[NumbersCellValue]] = [
            [.string("日期"), .string("类型"), .string("金额"), .string("分类"), .string("备注")],
        ]
        let baseDate = Date(timeIntervalSinceReferenceDate: 760_000_000)
        for idx in 1...320 {
            let amount = Decimal(idx) + Decimal(string: "0.25", locale: Locale(identifier: "en_US_POSIX"))!
            txRows.append([
                .date(baseDate.addingTimeInterval(Double(idx * 3600))),
                .string("支出"),
                .number(amount),
                .string(idx.isMultiple(of: 2) ? "餐饮美食" : "日常用品"),
                .string("Entry \(idx)"),
            ])
        }

        var budgetRows: [[NumbersCellValue]] = [
            [.string("分类"), .string("预算"), .string("备注")],
        ]
        for idx in 1...8 {
            budgetRows.append([
                .string("Category \(idx)"),
                .number(Decimal(idx * 100)),
                .string(""),
            ])
        }

        let written = try NumbersArchive.write(
            tables: [
                "Transactions": txRows,
                "Budget": budgetRows,
            ],
            templateData: templateData
        )
        let decoded = try NumbersArchive.read(data: written)

        let decodedTx = try #require(decoded.tables.first(where: { $0.sheetName == "Transactions" }))
        #expect(decodedTx.rows.count == 321)
        for checkIdx in [1, 255, 256, 257, 320] {
            #expect(decodedTx.rows[checkIdx] == txRows[checkIdx])
        }

        let decodedBudget = try #require(decoded.tables.first(where: { $0.sheetName == "Budget" }))
        #expect(decodedBudget.rows == budgetRows)
    }
}
