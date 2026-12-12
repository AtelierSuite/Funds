import Foundation

enum ReceiptAIError: Error, LocalizedError, CustomLocalizedStringResourceConvertible, Equatable {
    case missingAPIKey
    case invalidEndpoint
    case unreadableImage
    case noTextDetected
    case networkError(String)
    case httpError(Int)
    case invalidResponse
    case noExpenseFound

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .missingAPIKey:
            LocalizedStringResource("AIScan.Error.MissingAPIKey", defaultValue: "AI API key is missing. Configure it in Settings.")
        case .invalidEndpoint:
            LocalizedStringResource("AIScan.Error.InvalidEndpoint", defaultValue: "The AI API endpoint URL is invalid.")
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
    static func analyzeImageData(
        _ data: Data,
        categories: [String],
        referenceDate: Date = .now,
        config: ReceiptAIConfig = .current
    ) async throws -> ExtractedExpense {
        guard let key = KeychainStore.loadAPIKey(for: config.provider), !key.isEmpty else {
            throw ReceiptAIError.missingAPIKey
        }
        let text = try await ScreenshotOCRService.recognizeText(from: data)
        return try await extractExpense(
            ocrText: text,
            categories: categories,
            referenceDate: referenceDate,
            apiKey: key,
            config: config
        )
    }

    static func extractExpense(
        ocrText: String,
        categories: [String],
        referenceDate: Date = .now,
        apiKey: String? = nil,
        config: ReceiptAIConfig = .current,
        session: URLSession = .shared
    ) async throws -> ExtractedExpense {
        let resolvedKey = (apiKey ?? KeychainStore.loadAPIKey(for: config.provider))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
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

        let request: URLRequest
        do {
            request = try ReceiptAIProtocol.buildRequest(
                config: config,
                apiKey: resolvedKey,
                systemPrompt: systemPrompt,
                userPrompt: userPrompt
            )
        } catch ReceiptAIProtocolError.invalidEndpoint {
            throw ReceiptAIError.invalidEndpoint
        } catch {
            throw ReceiptAIError.invalidResponse
        }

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

        let content: String
        do {
            content = try ReceiptAIProtocol.extractTextContent(from: data, format: config.apiFormat)
        } catch {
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
