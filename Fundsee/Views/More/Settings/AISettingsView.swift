import SwiftUI

struct AISettingsView: View {
    var isEmbedded = false
    var onSaved: (() -> Void)? = nil

    @State private var provider: AIProviderPreset
    @State private var baseURL: String
    @State private var model: String
    @State private var apiKeyInput = ""
    @State private var hasSavedKey: Bool
    @State private var statusMessage: String?
    @State private var saveFeedback = 0

    init(isEmbedded: Bool = false, onSaved: (() -> Void)? = nil) {
        self.isEmbedded = isEmbedded
        self.onSaved = onSaved
        let config = ReceiptAIConfig.current
        _provider = State(initialValue: config.provider)
        _baseURL = State(initialValue: config.baseURL)
        _model = State(initialValue: config.model)
        _hasSavedKey = State(initialValue: KeychainStore.hasAPIKey(for: config.provider))
    }

    var body: some View {
        if isEmbedded {
            listContent
                .contentMargins(.bottom, 24, for: .scrollContent)
        } else {
            listContent
                .navigationTitle("More.AIScan")
                .toolbarTitleDisplayMode(.inline)
        }
    }

    private var listContent: some View {
        List {
            Section("AISettings.Section.Provider") {
                Picker("AISettings.Field.Provider", selection: $provider) {
                    ForEach(AIProviderPreset.allCases) { preset in
                        Text(LocalizedStringKey(preset.displayNameKey)).tag(preset)
                    }
                }

                LabeledContent(
                    "AISettings.Field.APIFormat",
                    value: provider.apiFormat == .openAI ? "OpenAI" : "Anthropic"
                )

                VStack(alignment: .leading, spacing: 4) {
                    Text("AISettings.Field.BaseURL")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(
                        provider.defaultBaseURL.isEmpty ? "https://api.example.com/v1" : provider.defaultBaseURL,
                        text: $baseURL
                    )
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onSubmit {
                        if hasSavedKey {
                            saveProviderConfig()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("AISettings.Field.Model")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextField(provider.defaultModel, text: $model)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .onSubmit {
                            if hasSavedKey {
                                saveProviderConfig()
                            }
                        }
                }
            }

            Section {
                SecureField(
                    hasSavedKey ? "AISettings.APIKey.ConfiguredPlaceholder" : "AISettings.APIKey.Placeholder",
                    text: $apiKeyInput
                )
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

                Button("AISettings.APIKey.Save") {
                    save()
                }
                .disabled(apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !hasSavedKey)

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

            if !isEmbedded {
                Section("AISettings.Section.HowToUse") {
                    Label("AISettings.HowTo.InApp", systemImage: "doc.text.viewfinder")
                    Label("AISettings.HowTo.Shortcuts", systemImage: "square.and.arrow.up")
                }
            }
        }
        .onChange(of: provider) { oldProvider, newProvider in
            if KeychainStore.hasAPIKey(for: oldProvider) {
                let previous = ReceiptAIConfig(
                    provider: oldProvider,
                    baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
                    model: model.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                ReceiptAIConfig.save(previous)
            }
            let loaded = ReceiptAIConfig.loadConfig(for: newProvider)
            baseURL = loaded.baseURL
            model = loaded.model
            hasSavedKey = KeychainStore.hasAPIKey(for: newProvider)
            if hasSavedKey {
                ReceiptAIConfig.save(loaded)
            }
            statusMessage = nil
        }
        .onDisappear {
            if hasSavedKey {
                saveProviderConfig()
            }
        }
        .sensoryFeedback(.success, trigger: saveFeedback)
    }

    private func saveProviderConfig() {
        let config = ReceiptAIConfig(
            provider: provider,
            baseURL: baseURL.trimmingCharacters(in: .whitespacesAndNewlines),
            model: model.trimmingCharacters(in: .whitespacesAndNewlines)
        )
        ReceiptAIConfig.save(config)
    }

    private func save() {
        let trimmed = apiKeyInput.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            if !trimmed.isEmpty {
                try KeychainStore.saveAPIKey(trimmed, for: provider)
                apiKeyInput = ""
                hasSavedKey = KeychainStore.hasAPIKey(for: provider)
                saveProviderConfig()
                saveFeedback += 1
                statusMessage = String(localized: "AISettings.Status.Saved", defaultValue: "API key saved securely in Keychain.")
            } else if hasSavedKey {
                saveProviderConfig()
                saveFeedback += 1
                statusMessage = String(localized: "AISettings.Status.ConfigSaved", defaultValue: "Provider settings saved.")
            }
            if hasSavedKey {
                onSaved?()
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    private func deleteAPIKey() {
        do {
            try KeychainStore.deleteAPIKey(for: provider)
            hasSavedKey = KeychainStore.hasAPIKey(for: provider)
            statusMessage = String(localized: "AISettings.Status.Deleted", defaultValue: "API key removed.")
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
