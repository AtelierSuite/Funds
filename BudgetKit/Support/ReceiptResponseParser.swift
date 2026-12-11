import Foundation

struct ExtractedExpense: Equatable, Sendable {
    var amount: Decimal
    var categoryName: String
    var date: Date
    var note: String
    var rawOCRText: String
}

enum ReceiptParseError: Error, Equatable {
    case invalidResponse
    case noExpenseFound
}

enum ReceiptResponseParser {
    static func parse(
        _ content: String,
        categories: [String],
        referenceDate: Date = .now,
        rawOCRText: String = ""
    ) throws -> ExtractedExpense {
        var cleaned = content.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let newline = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: newline)...])
            } else {
                cleaned = String(cleaned.dropFirst(3))
            }
            if cleaned.hasSuffix("```") {
                cleaned = String(cleaned.dropLast(3))
            }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start <= end {
            cleaned = String(cleaned[start...end])
        }

        guard let jsonData = cleaned.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] else {
            throw ReceiptParseError.invalidResponse
        }

        guard let amount = parseAmount(object["amount"]) else {
            throw ReceiptParseError.noExpenseFound
        }

        let categoryName = matchCategory(object["category"] as? String, in: categories)
        let date = parseDate(object["date"] as? String, fallback: referenceDate)
        let note = (object["note"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        return ExtractedExpense(
            amount: amount,
            categoryName: categoryName,
            date: date,
            note: note,
            rawOCRText: rawOCRText
        )
    }

    // MARK: - Helpers

    private static func parseAmount(_ raw: Any?) -> Decimal? {
        guard let raw, !(raw is NSNull), !(raw is Bool) else { return nil }
        let decimal: Decimal?
        if let value = raw as? Decimal {
            decimal = value
        } else if let number = raw as? NSNumber {
            decimal = Decimal(string: number.stringValue, locale: Locale(identifier: "en_US_POSIX")) ?? number.decimalValue
        } else if let intValue = raw as? Int {
            decimal = Decimal(intValue)
        } else if let doubleValue = raw as? Double {
            decimal = doubleValue.isFinite ? Decimal(string: String(doubleValue), locale: Locale(identifier: "en_US_POSIX")) : nil
        } else if let stringValue = raw as? String {
            var sanitized = stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            for token in ["¥", "$", "￥", ","] {
                sanitized = sanitized.replacingOccurrences(of: token, with: "")
            }
            sanitized = sanitized.trimmingCharacters(in: .whitespacesAndNewlines)
            decimal = Decimal(string: sanitized, locale: Locale(identifier: "en_US_POSIX"))
        } else {
            decimal = nil
        }
        guard let decimal, !decimal.isNaN, decimal > 0 else { return nil }
        return decimal
    }

    private static func matchCategory(_ raw: String?, in categories: [String]) -> String {
        let trimmedRaw = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pairs = categories.compactMap { original -> (original: String, trimmed: String)? in
            let trimmed = original.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : (original, trimmed)
        }

        if !trimmedRaw.isEmpty {
            if let exact = pairs.first(where: { $0.trimmed == trimmedRaw }) {
                return exact.original
            }
            if let caseInsensitive = pairs.first(where: { $0.trimmed.caseInsensitiveCompare(trimmedRaw) == .orderedSame }) {
                return caseInsensitive.original
            }
            if let contained = pairs.first(where: {
                $0.trimmed.localizedCaseInsensitiveContains(trimmedRaw) || trimmedRaw.localizedCaseInsensitiveContains($0.trimmed)
            }) {
                return contained.original
            }
        }

        if let other = pairs.first(where: { $0.trimmed == "其他" || $0.trimmed.caseInsensitiveCompare("Other") == .orderedSame }) {
            return other.original
        }
        if let first = pairs.first {
            return first.original
        }
        return trimmedRaw.isEmpty ? "其他" : trimmedRaw
    }

    private static func parseDate(_ raw: String?, fallback: Date) -> Date {
        guard let raw else { return fallback }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return fallback }

        let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy-MM-dd"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.isLenient = false
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) {
                return date
            }
        }

        let isoWithFractional = ISO8601DateFormatter()
        isoWithFractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = isoWithFractional.date(from: trimmed) {
            return date
        }

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: trimmed) {
            return date
        }

        return fallback
    }
}
