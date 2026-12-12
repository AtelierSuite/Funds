import Foundation
import Security

enum KeychainStoreError: Error {
    case unhandledStatus(OSStatus)
}

enum KeychainStore {
    private static let service = "com.charles.Funds.secrets"

    static var hasAPIKey: Bool {
        hasAPIKey(for: ReceiptAIConfig.current.provider)
    }

    static var hasAnyConfiguredAPIKey: Bool {
        AIProviderPreset.allCases.contains { hasAPIKey(for: $0) }
    }

    static func hasAPIKey(for provider: AIProviderPreset) -> Bool {
        !(loadAPIKey(for: provider) ?? "").isEmpty
    }

    static func loadAPIKey() -> String? {
        loadAPIKey(for: ReceiptAIConfig.current.provider)
    }

    static func loadAPIKey(for provider: AIProviderPreset) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess,
              let data = item as? Data,
              let raw = String(data: data, encoding: .utf8) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func saveAPIKey(_ key: String) throws {
        try saveAPIKey(key, for: ReceiptAIConfig.current.provider)
    }

    static func saveAPIKey(_ key: String, for provider: AIProviderPreset) throws {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            try deleteAPIKey(for: provider)
            return
        }
        try deleteAPIKey(for: provider)
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.keychainAccount,
            kSecValueData as String: Data(trimmed.utf8),
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        guard status == errSecSuccess else {
            throw KeychainStoreError.unhandledStatus(status)
        }
    }

    static func deleteAPIKey() throws {
        try deleteAPIKey(for: ReceiptAIConfig.current.provider)
    }

    static func deleteAPIKey(for provider: AIProviderPreset) throws {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: provider.keychainAccount,
        ]
        let status = SecItemDelete(query as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw KeychainStoreError.unhandledStatus(status)
        }
    }
}
