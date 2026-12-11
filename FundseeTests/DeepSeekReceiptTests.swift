import Foundation
import Testing

struct DeepSeekReceiptTests {
    private let categories = ["餐饮美食", "交通出行", "日常用品", "其他"]

    private func makeDate(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0, minute: Int = 0) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    @Test func parsesCleanJSONWithDateAndNote() throws {
        let reference = makeDate(2026, 12, 11, hour: 9, minute: 0)
        let payload = """
        {
          "amount": 28.5,
          "category": "餐饮美食",
          "date": "2026-12-10 18:45",
          "note": "Manner Coffee"
        }
        """

        let result = try ReceiptResponseParser.parse(
            payload,
            categories: categories,
            referenceDate: reference,
            rawOCRText: "Manner Coffee 28.50"
        )

        #expect(result.amount == Decimal(string: "28.5")!)
        #expect(result.categoryName == "餐饮美食")
        #expect(result.date == makeDate(2026, 12, 10, hour: 18, minute: 45))
        #expect(result.note == "Manner Coffee")
        #expect(result.rawOCRText == "Manner Coffee 28.50")
    }

    @Test func stripsMarkdownFenceAndParsesCurrencyStringAmount() throws {
        let reference = makeDate(2026, 12, 11, hour: 10, minute: 0)
        let payload = """
        ```json
        {
          "amount": "¥42.50",
          "category": "交通出行",
          "date": "2026-12-11",
          "note": "DiDi"
        }
        ```
        """

        let result = try ReceiptResponseParser.parse(
            payload,
            categories: categories,
            referenceDate: reference
        )

        #expect(result.amount == Decimal(string: "42.50")!)
        #expect(result.categoryName == "交通出行")
        #expect(result.date == makeDate(2026, 12, 11, hour: 0, minute: 0))
        #expect(result.note == "DiDi")
    }

    @Test func fallsBackToOtherWhenCategoryIsUnknown() throws {
        let reference = makeDate(2026, 12, 11)
        let payload = """
        {
          "amount": 15,
          "category": "宇宙飞船",
          "date": "2026-12-11 12:00",
          "note": "Mystery"
        }
        """

        let result = try ReceiptResponseParser.parse(
            payload,
            categories: categories,
            referenceDate: reference
        )

        #expect(result.categoryName == "其他")
    }

    @Test func fallsBackToReferenceDateWhenMissingOrInvalid() throws {
        let reference = makeDate(2026, 12, 11, hour: 14, minute: 30)
        let missingDatePayload = """
        {
          "amount": 12,
          "category": "日常用品",
          "note": "Soap"
        }
        """
        let invalidDatePayload = """
        {
          "amount": 12,
          "category": "日常用品",
          "date": "not-a-date",
          "note": "Soap"
        }
        """

        let missingResult = try ReceiptResponseParser.parse(
            missingDatePayload,
            categories: categories,
            referenceDate: reference
        )
        let invalidResult = try ReceiptResponseParser.parse(
            invalidDatePayload,
            categories: categories,
            referenceDate: reference
        )

        #expect(missingResult.date == reference)
        #expect(invalidResult.date == reference)
    }

    @Test func throwsNoExpenseFoundOrInvalidResponse() {
        let reference = makeDate(2026, 12, 11)

        #expect(throws: ReceiptParseError.noExpenseFound) {
            try ReceiptResponseParser.parse(
                #"{"amount": 0, "category": "其他"}"#,
                categories: categories,
                referenceDate: reference
            )
        }
        #expect(throws: ReceiptParseError.noExpenseFound) {
            try ReceiptResponseParser.parse(
                #"{"category": "其他"}"#,
                categories: categories,
                referenceDate: reference
            )
        }
        #expect(throws: ReceiptParseError.invalidResponse) {
            try ReceiptResponseParser.parse(
                "not valid json at all",
                categories: categories,
                referenceDate: reference
            )
        }
    }
}
