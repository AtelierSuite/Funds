import Foundation

enum AIAPIFormat: String, CaseIterable, Identifiable, Codable, Sendable {
    case openAI = "openai"
    case anthropic = "anthropic"

    var id: String { rawValue }
}

enum AIProviderPreset: String, CaseIterable, Identifiable, Codable, Sendable {
    case deepseek
    case openai
    case anthropic
    case customOpenAI
    case customAnthropic

    var id: String { rawValue }

    var apiFormat: AIAPIFormat {
        switch self {
        case .deepseek, .openai, .customOpenAI:
            .openAI
        case .anthropic, .customAnthropic:
            .anthropic
        }
    }

    var defaultBaseURL: String {
        switch self {
        case .deepseek:
            "https://api.deepseek.com"
        case .openai:
            "https://api.openai.com/v1"
        case .anthropic:
            "https://api.anthropic.com"
        case .customOpenAI, .customAnthropic:
            ""
        }
    }

    var defaultModel: String {
        switch self {
        case .deepseek:
            "deepseek-flash"
        case .openai, .customOpenAI:
            "gpt-4o-mini"
        case .anthropic, .customAnthropic:
            "claude-3-5-haiku-latest"
        }
    }

    var displayNameKey: String {
        switch self {
        case .deepseek:
            "AIProvider.DeepSeek"
        case .openai:
            "AIProvider.OpenAI"
        case .anthropic:
            "AIProvider.Anthropic"
        case .customOpenAI:
            "AIProvider.CustomOpenAI"
        case .customAnthropic:
            "AIProvider.CustomAnthropic"
        }
    }

    var keychainAccount: String {
        switch self {
        case .deepseek:
            "deepseek.apiKey"
        case .openai, .anthropic, .customOpenAI, .customAnthropic:
            "ai.\(rawValue).apiKey"
        }
    }
}

struct ReceiptAIConfig: Equatable, Sendable {
    var provider: AIProviderPreset
    var baseURL: String
    var model: String

    init(provider: AIProviderPreset, baseURL: String? = nil, model: String? = nil) {
        self.provider = provider
        self.baseURL = baseURL ?? provider.defaultBaseURL
        self.model = model ?? provider.defaultModel
    }

    var effectiveBaseURL: String {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? provider.defaultBaseURL : trimmed
    }

    var effectiveModel: String {
        let trimmed = model.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? provider.defaultModel : trimmed
    }

    var apiFormat: AIAPIFormat {
        provider.apiFormat
    }

    // MARK: - Persistence

    private static let providerKey = "receiptAI.provider"

    private static func baseURLKey(for provider: AIProviderPreset) -> String {
        "receiptAI.\(provider.rawValue).baseURL"
    }

    private static func modelKey(for provider: AIProviderPreset) -> String {
        "receiptAI.\(provider.rawValue).model"
    }

    static var current: ReceiptAIConfig {
        load()
    }

    static func load(defaults: UserDefaults = .standard) -> ReceiptAIConfig {
        let rawProvider = defaults.string(forKey: providerKey)
        let provider = rawProvider.flatMap(AIProviderPreset.init(rawValue:)) ?? .deepseek
        return loadConfig(for: provider, defaults: defaults)
    }

    static func loadConfig(for provider: AIProviderPreset, defaults: UserDefaults = .standard) -> ReceiptAIConfig {
        let baseURL = defaults.string(forKey: baseURLKey(for: provider)) ?? provider.defaultBaseURL
        let model = defaults.string(forKey: modelKey(for: provider)) ?? provider.defaultModel
        return ReceiptAIConfig(provider: provider, baseURL: baseURL, model: model)
    }

    static func save(_ config: ReceiptAIConfig, defaults: UserDefaults = .standard) {
        defaults.set(config.provider.rawValue, forKey: providerKey)
        defaults.set(
            config.baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            forKey: baseURLKey(for: config.provider)
        )
        defaults.set(
            config.model.trimmingCharacters(in: .whitespacesAndNewlines),
            forKey: modelKey(for: config.provider)
        )
    }
}

enum ReceiptAIProtocolError: Error, Equatable, Sendable {
    case invalidEndpoint
    case invalidResponse
}

enum ReceiptAIProtocol {
    static func endpointURL(baseURL: String, format: AIAPIFormat) -> URL? {
        var trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasSuffix("/") {
            trimmed.removeLast()
        }
        guard !trimmed.isEmpty,
              var components = URLComponents(string: trimmed),
              let scheme = components.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = components.host,
              !host.isEmpty else {
            return nil
        }

        var path = components.path
        while path.hasSuffix("/") {
            path.removeLast()
        }

        switch format {
        case .openAI:
            if !path.hasSuffix("/chat/completions") {
                path += "/chat/completions"
            }
        case .anthropic:
            if path.hasSuffix("/messages") {
                break
            } else if path.hasSuffix("/v1") {
                path += "/messages"
            } else {
                path += "/v1/messages"
            }
        }

        components.path = path
        return components.url
    }

    static func buildRequest(
        config: ReceiptAIConfig,
        apiKey: String,
        systemPrompt: String,
        userPrompt: String
    ) throws -> URLRequest {
        guard let url = endpointURL(baseURL: config.effectiveBaseURL, format: config.apiFormat) else {
            throw ReceiptAIProtocolError.invalidEndpoint
        }

        let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        switch config.apiFormat {
        case .openAI:
            request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
            var body: [String: Any] = [
                "model": config.effectiveModel,
                "temperature": 0.1,
                "max_tokens": 512,
                "messages": [
                    ["role": "system", "content": systemPrompt],
                    ["role": "user", "content": userPrompt],
                ],
            ]
            switch config.provider {
            case .deepseek:
                body["thinking"] = ["type": "disabled"]
                body["response_format"] = ["type": "json_object"]
            case .openai:
                body["response_format"] = ["type": "json_object"]
            case .customOpenAI, .anthropic, .customAnthropic:
                break
            }
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

        case .anthropic:
            request.setValue(trimmedKey, forHTTPHeaderField: "x-api-key")
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let body: [String: Any] = [
                "model": config.effectiveModel,
                "max_tokens": 512,
                "temperature": 0.1,
                "system": systemPrompt,
                "messages": [
                    ["role": "user", "content": userPrompt],
                ],
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        return request
    }

    static func extractTextContent(from data: Data, format: AIAPIFormat) throws -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw ReceiptAIProtocolError.invalidResponse
        }

        switch format {
        case .openAI:
            guard let choices = root["choices"] as? [[String: Any]],
                  let message = choices.first?["message"] as? [String: Any] else {
                throw ReceiptAIProtocolError.invalidResponse
            }
            if let text = message["content"] as? String {
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ReceiptAIProtocolError.invalidResponse
                }
                return text
            }
            if let blocks = message["content"] as? [[String: Any]] {
                let combined = blocks.compactMap { block -> String? in
                    if let type = block["type"] as? String, type != "text" {
                        return nil
                    }
                    return block["text"] as? String
                }.joined()
                guard !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                    throw ReceiptAIProtocolError.invalidResponse
                }
                return combined
            }
            throw ReceiptAIProtocolError.invalidResponse

        case .anthropic:
            guard let blocks = root["content"] as? [[String: Any]] else {
                throw ReceiptAIProtocolError.invalidResponse
            }
            let combined = blocks.compactMap { block -> String? in
                if let type = block["type"] as? String, type != "text" {
                    return nil
                }
                return block["text"] as? String
            }.joined()
            guard !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw ReceiptAIProtocolError.invalidResponse
            }
            return combined
        }
    }
}
