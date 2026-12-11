import SwiftUI

struct AISettingsView: View {
    @State private var apiKeyInput = ""
    @State private var hasSavedKey = KeychainStore.hasAPIKey
    @State private var statusMessage: String?

    var body: some View {
        List {
            Section {
                SecureField(
                    hasSavedKey ? "AISettings.APIKey.ConfiguredPlaceholder" : "AISettings.APIKey.Placeholder",
                    text: $apiKeyInput
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Button("AISettings.APIKey.Save") {
                    saveAPIKey()
                }
                .disabled(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                if hasSavedKey {
                    Button("AISettings.APIKey.Delete", role: .destructive) {
                        deleteAPIKey()
                    }
                }

                if let statusMessage {
                    Text(statusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("AISettings.Section.APIKey")
            } footer: {
                Text("AISettings.APIKey.Footer")
            }

            Section("AISettings.Section.HowToUse") {
                Label("AISettings.HowTo.InApp", systemImage: "doc.text.viewfinder")
                Label("AISettings.HowTo.Shortcuts", systemImage: "square.and.arrow.up")
            }
        }
        .navigationTitle("More.AIScan")
        .toolbarTitleDisplayMode(.inline)
    }

    private func saveAPIKey() {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        do {
            try KeychainStore.saveAPIKey(trimmed)
            apiKeyInput = ""
            hasSavedKey = KeychainStore.hasAPIKey
            statusMessage = String(localized: "AISettings.Status.Saved", defaultValue: "API key saved securely in Keychain.")
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func deleteAPIKey() {
        do {
            try KeychainStore.deleteAPIKey()
            hasSavedKey = KeychainStore.hasAPIKey
            statusMessage = String(localized: "AISettings.Status.Deleted", defaultValue: "API key removed.")
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
