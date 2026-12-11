import Foundation

enum ReceiptAIError: Error, LocalizedError, CustomLocalizedStringResourceConvertible, Equatable {
    case missingAPIKey
    case unreadableImage
    case noTextDetected
    case networkError(String)
    case httpError(Int)
    case invalidResponse
    case noExpenseFound

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .missingAPIKey:
            LocalizedStringResource("AIScan.Error.MissingAPIKey", defaultValue: "DeepSeek API key is missing. Add it in Settings.")
        case .unreadableImage:
            LocalizedStringResource("AIScan.Error.UnreadableImage", defaultValue: "Could not read the image.")
        case .noTextDetected:
            LocalizedStringResource("AIScan.Error.NoTextDetected", defaultValue: "No text was detected in the image.")
        case .networkError(let message):
            LocalizedStringResource("AIScan.Error.Network", defaultValue: "Network error: \(message)")
        case .httpError(let statusCode):
            LocalizedStringResource("AIScan.Error.HTTP", defaultValue: "Request failed with status \(String(statusCode)).")
        case .invalidResponse:
            LocalizedStringResource("AIScan.Error.InvalidResponse", defaultValue: "Could not parse the AI response.")
        case .noExpenseFound:
            LocalizedStringResource("AIScan.Error.NoExpenseFound", defaultValue: "No expense amount was found in the text.")
        }
    }

    var errorDescription: String? {
        String(localized: localizedStringResource)
    }
}

enum DeepSeekReceiptService {
    private static let endpoint = URL(string: "https://api.deepseek.com/chat/completions")!
    private static let model = "deepseek-flash"

    static func analyzeImageData(_ data: Data, categories: [String], referenceDate: Date = .now) async throws -> ExtractedExpense {
        guard let key = KeychainStore.loadAPIKey(), !key.isEmpty else {
            throw ReceiptAIError.missingAPIKey
        }
        let text = try await ScreenshotOCRService.recognizeText(from: data)
        return try await extractExpense(ocrText: text, categories: categories, referenceDate: referenceDate, apiKey: key)
    }

    static func extractExpense(
        ocrText: String,
        categories: [String],
        referenceDate: Date = .now,
        apiKey: String? = nil,
        session: URLSession = .shared
    ) async throws -> ExtractedExpense {
        let resolvedKey = (apiKey ?? KeychainStore.loadAPIKey())?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !resolvedKey.isEmpty else {
            throw ReceiptAIError.missingAPIKey
        }

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        let referenceText = formatter.string(from: referenceDate)
        let categoriesText = categories.isEmpty ? "其他" : categories.joined(separator: ", ")

        let systemPrompt = """
        You extract a single expense transaction from OCR text of a payment screenshot or receipt.
        Respond with a JSON object containing exactly these keys:
        - "amount": positive number representing the actual paid amount (0 if no expense is present)
        - "category": the single best matching category name from the provided list
        - "date": transaction timestamp in "yyyy-MM-dd HH:mm" or "yyyy-MM-dd" format (omit or use empty string if not visible)
        - "note": short merchant or item description (empty string if unclear)

        EXAMPLE JSON OUTPUT:
        {
          "amount": 35.5,
          "category": "餐饮美食",
          "date": "2026-12-11 12:30",
          "note": "麦当劳午餐"
        }
        """
        let userPrompt = """
        Reference date: \(referenceText)
        Available categories: \(categoriesText)
        OCR text:
        \(ocrText)
        """

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.1,
            "max_tokens": 512,
            "thinking": ["type": "disabled"],
            "response_format": ["type": "json_object"],
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": userPrompt],
            ],
        ]

        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("Bearer \(resolvedKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw ReceiptAIError.networkError(error.localizedDescription)
        } catch {
            throw ReceiptAIError.networkError(error.localizedDescription)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw ReceiptAIError.invalidResponse
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw ReceiptAIError.httpError(httpResponse.statusCode)
        }

        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw ReceiptAIError.invalidResponse
        }

        return try parseResponse(content, categories: categories, referenceDate: referenceDate, rawOCRText: ocrText)
    }

    static func parseResponse(
        _ content: String,
        categories: [String],
        referenceDate: Date = .now,
        rawOCRText: String = ""
    ) throws -> ExtractedExpense {
        do {
            return try ReceiptResponseParser.parse(
                content,
                categories: categories,
                referenceDate: referenceDate,
                rawOCRText: rawOCRText
            )
        } catch ReceiptParseError.noExpenseFound {
            throw ReceiptAIError.noExpenseFound
        } catch {
            throw ReceiptAIError.invalidResponse
        }
    }
}
