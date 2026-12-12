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

    // MARK: - Endpoint URL

    @Test func normalizesEndpointURLsAcrossProviders() {
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://api.deepseek.com", format: .openAI)?.absoluteString
                == "https://api.deepseek.com/chat/completions"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "  https://api.deepseek.com///  ", format: .openAI)?.absoluteString
                == "https://api.deepseek.com/chat/completions"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://api.openai.com/v1", format: .openAI)?.absoluteString
                == "https://api.openai.com/v1/chat/completions"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://api.openai.com/v1/chat/completions/", format: .openAI)?.absoluteString
                == "https://api.openai.com/v1/chat/completions"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://api.anthropic.com", format: .anthropic)?.absoluteString
                == "https://api.anthropic.com/v1/messages"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://proxy.example.com/v1/", format: .anthropic)?.absoluteString
                == "https://proxy.example.com/v1/messages"
        )
        #expect(
            ReceiptAIProtocol.endpointURL(baseURL: "https://api.anthropic.com/v1/messages", format: .anthropic)?.absoluteString
                == "https://api.anthropic.com/v1/messages"
        )
        #expect(ReceiptAIProtocol.endpointURL(baseURL: "", format: .openAI) == nil)
        #expect(ReceiptAIProtocol.endpointURL(baseURL: "   ", format: .anthropic) == nil)
        #expect(ReceiptAIProtocol.endpointURL(baseURL: "api.openai.com/v1", format: .openAI) == nil)
        #expect(ReceiptAIProtocol.endpointURL(baseURL: "https://", format: .openAI) == nil)
        #expect(ReceiptAIProtocol.endpointURL(baseURL: "not a url", format: .anthropic) == nil)
    }

    // MARK: - Request Building

    @Test func buildsDeepSeekRequest() throws {
        let config = ReceiptAIConfig(provider: .deepseek)
        let request = try ReceiptAIProtocol.buildRequest(
            config: config,
            apiKey: "ds-secret",
            systemPrompt: "sys",
            userPrompt: "usr"
        )

        #expect(request.url?.absoluteString == "https://api.deepseek.com/chat/completions")
        #expect(request.httpMethod == "POST")
        #expect(request.timeoutInterval == 30)
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer ds-secret")

        let bodyData = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(json["model"] as? String == "deepseek-flash")
        let thinking = try #require(json["thinking"] as? [String: String])
        #expect(thinking["type"] == "disabled")
        let responseFormat = try #require(json["response_format"] as? [String: String])
        #expect(responseFormat["type"] == "json_object")
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages.count == 2)
        #expect(messages[0]["role"] == "system")
        #expect(messages[0]["content"] == "sys")
        #expect(messages[1]["role"] == "user")
        #expect(messages[1]["content"] == "usr")
    }

    @Test func buildsOpenAIAndCustomOpenAIRequests() throws {
        let openAIConfig = ReceiptAIConfig(provider: .openai)
        let openAIRequest = try ReceiptAIProtocol.buildRequest(
            config: openAIConfig,
            apiKey: "sk-openai",
            systemPrompt: "sys",
            userPrompt: "usr"
        )

        #expect(openAIRequest.url?.absoluteString == "https://api.openai.com/v1/chat/completions")
        #expect(openAIRequest.value(forHTTPHeaderField: "Authorization") == "Bearer sk-openai")
        let openAIBody = try #require(openAIRequest.httpBody)
        let openAIJSON = try #require(JSONSerialization.jsonObject(with: openAIBody) as? [String: Any])
        #expect(openAIJSON["model"] as? String == "gpt-4o-mini")
        #expect(openAIJSON["thinking"] == nil)
        let responseFormat = try #require(openAIJSON["response_format"] as? [String: String])
        #expect(responseFormat["type"] == "json_object")

        let customConfig = ReceiptAIConfig(
            provider: .customOpenAI,
            baseURL: "https://proxy.example.com/v1",
            model: "qwen-max"
        )
        let customRequest = try ReceiptAIProtocol.buildRequest(
            config: customConfig,
            apiKey: "sk-custom",
            systemPrompt: "sys",
            userPrompt: "usr"
        )
        #expect(customRequest.url?.absoluteString == "https://proxy.example.com/v1/chat/completions")
        let customBody = try #require(customRequest.httpBody)
        let customJSON = try #require(JSONSerialization.jsonObject(with: customBody) as? [String: Any])
        #expect(customJSON["model"] as? String == "qwen-max")
        #expect(customJSON["thinking"] == nil)
        #expect(customJSON["response_format"] == nil)
    }

    @Test func buildsAnthropicRequest() throws {
        let config = ReceiptAIConfig(provider: .anthropic)
        let request = try ReceiptAIProtocol.buildRequest(
            config: config,
            apiKey: "sk-ant",
            systemPrompt: "sys",
            userPrompt: "usr"
        )

        #expect(request.url?.absoluteString == "https://api.anthropic.com/v1/messages")
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "sk-ant")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)

        let bodyData = try #require(request.httpBody)
        let json = try #require(JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(json["model"] as? String == "claude-3-5-haiku-latest")
        #expect(json["system"] as? String == "sys")
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages.count == 1)
        #expect(messages[0]["role"] == "user")
        #expect(messages[0]["content"] == "usr")
    }

    @Test func buildRequestThrowsOnInvalidEndpoint() {
        let config = ReceiptAIConfig(provider: .customOpenAI, baseURL: "", model: "gpt-4o-mini")
        #expect(throws: ReceiptAIProtocolError.invalidEndpoint) {
            try ReceiptAIProtocol.buildRequest(
                config: config,
                apiKey: "sk-test",
                systemPrompt: "sys",
                userPrompt: "usr"
            )
        }
    }

    // MARK: - Response Content Extraction

    @Test func extractsOpenAIStringAndArrayContent() throws {
        let stringPayload = Data(#"{"choices":[{"message":{"content":"{\"amount\": 12}"}}]}"#.utf8)
        let extractedString = try ReceiptAIProtocol.extractTextContent(from: stringPayload, format: .openAI)
        #expect(extractedString == #"{"amount": 12}"#)

        let arrayPayload = Data(#"{"choices":[{"message":{"content":[{"type":"text","text":"{\"amount\": "},{"type":"text","text":"18.5}"}]}}]}"#.utf8)
        let extractedArray = try ReceiptAIProtocol.extractTextContent(from: arrayPayload, format: .openAI)
        #expect(extractedArray == #"{"amount": 18.5}"#)

        let emptyPayload = Data(#"{"choices":[{"message":{"content":"   "}}]}"#.utf8)
        #expect(throws: ReceiptAIProtocolError.invalidResponse) {
            try ReceiptAIProtocol.extractTextContent(from: emptyPayload, format: .openAI)
        }
    }

    @Test func extractsAnthropicContentBlocks() throws {
        let payload = Data(#"{"content":[{"type":"thinking","text":"ignored"},{"type":"text","text":"{\"amount\": 25,"},{"type":"text","text":"\"note\":\"Tea\"}"}]}"#.utf8)
        let extracted = try ReceiptAIProtocol.extractTextContent(from: payload, format: .anthropic)
        #expect(extracted == #"{"amount": 25,"note":"Tea"}"#)

        let missingPayload = Data(#"{"content":[]}"#.utf8)
        #expect(throws: ReceiptAIProtocolError.invalidResponse) {
            try ReceiptAIProtocol.extractTextContent(from: missingPayload, format: .anthropic)
        }
    }

    // MARK: - Config Persistence

    @Test func persistsPerProviderConfigInUserDefaults() throws {
        let suiteName = "ReceiptAIConfigTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let initial = ReceiptAIConfig.load(defaults: defaults)
        #expect(initial.provider == .deepseek)
        #expect(initial.effectiveBaseURL == "https://api.deepseek.com")
        #expect(initial.effectiveModel == "deepseek-flash")

        let customOpenAI = ReceiptAIConfig(
            provider: .customOpenAI,
            baseURL: "https://llm.local/v1",
            model: "local-model"
        )
        ReceiptAIConfig.save(customOpenAI, defaults: defaults)

        let anthropic = ReceiptAIConfig(
            provider: .anthropic,
            baseURL: "",
            model: "claude-sonnet-4-0"
        )
        ReceiptAIConfig.save(anthropic, defaults: defaults)

        let loadedCurrent = ReceiptAIConfig.load(defaults: defaults)
        #expect(loadedCurrent.provider == .anthropic)
        #expect(loadedCurrent.effectiveBaseURL == "https://api.anthropic.com")
        #expect(loadedCurrent.effectiveModel == "claude-sonnet-4-0")

        let rememberedCustom = ReceiptAIConfig.loadConfig(for: .customOpenAI, defaults: defaults)
        #expect(rememberedCustom.baseURL == "https://llm.local/v1")
        #expect(rememberedCustom.model == "local-model")
    }
}
