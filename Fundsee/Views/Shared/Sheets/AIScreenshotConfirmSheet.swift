import SwiftData
import SwiftUI
import UIKit

struct IdentifiableImageData: Identifiable {
    let id = UUID()
    let data: Data
}

struct AIScreenshotConfirmSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    let imageData: Data

    private enum Phase: Equatable {
        case loading
        case ready
        case failed(String)
    }

    @State private var phase: Phase = .loading
    @State private var amount: Decimal?
    @State private var selectedCategoryName = ""
    @State private var date: Date = .now
    @State private var note = ""
    @State private var rawOCRText = ""
    @State private var showingOCRText = false
    @State private var attempt = 0
    @State private var showingAISettings = false
    @State private var isMissingKeyError = false
    @State private var saveCount = 0

    private var canSave: Bool {
        phase == .ready
            && (amount ?? 0) > 0
            && !selectedCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var availableCategoryNames: [String] {
        var names = store.engine(around: date).monthlyCategories.map(\.name)
        if !selectedCategoryName.isEmpty, !names.contains(selectedCategoryName) {
            names.append(selectedCategoryName)
        }
        return names
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .loading:
                    VStack(spacing: 16) {
                        if let image = UIImage(data: imageData) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxHeight: 180)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        ProgressView()
                        Text("AIScan.Analyzing")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding()
                case .failed(let message):
                    ContentUnavailableView {
                        Label("AIScan.Error.Title", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(message)
                    } actions: {
                        if isMissingKeyError {
                            Button("AIScan.ConfigureAPIKey") {
                                showingAISettings = true
                            }
                            .buttonStyle(.borderedProminent)
                            Button("AIScan.Retry") {
                                attempt += 1
                            }
                            .buttonStyle(.bordered)
                        } else {
                            Button("AIScan.Retry") {
                                attempt += 1
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                case .ready:
                    Form {
                        if let image = UIImage(data: imageData) {
                            Section {
                                HStack {
                                    Spacer()
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFit()
                                        .frame(maxHeight: 140)
                                        .clipShape(RoundedRectangle(cornerRadius: 12))
                                    Spacer()
                                }
                            }
                        }
                        Section {
                            TextField("Common.Amount", value: $amount, format: .number)
                                .keyboardType(.decimalPad)
                                .font(.system(.title2, design: .rounded, weight: .bold))
                                .monospacedDigit()
                            Picker("AIScan.Field.Category", selection: $selectedCategoryName) {
                                ForEach(availableCategoryNames, id: \.self) { name in
                                    Text(name).tag(name)
                                }
                            }
                            DatePicker("EntryEditor.Date", selection: $date, displayedComponents: [.date, .hourAndMinute])
                            TextField("EntryEditor.Note", text: $note, axis: .vertical)
                        }
                        if !rawOCRText.isEmpty {
                            Section {
                                DisclosureGroup("AIScan.OCRText", isExpanded: $showingOCRText) {
                                    Text(rawOCRText)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("AIScan.Confirm.Title")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(!canSave)
                }
            }
            .task(id: attempt) {
                await analyze()
            }
            .sheet(isPresented: $showingAISettings) {
                NavigationStack {
                    AISettingsView(onSaved: {
                        showingAISettings = false
                        attempt += 1
                    })
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { showingAISettings = false }
                        }
                    }
                }
            }
            .sensoryFeedback(.success, trigger: saveCount)
        }
    }

    private func analyze() async {
        phase = .loading
        isMissingKeyError = false
        let categories = store.engine(around: .now).monthlyCategories
        do {
            let extracted = try await DeepSeekReceiptService.analyzeImageData(
                imageData,
                categories: categories.map(\.name)
            )
            amount = extracted.amount
            let trimmedCategory = extracted.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
            if let matched = categories.first(where: {
                $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    .localizedCaseInsensitiveCompare(trimmedCategory) == .orderedSame
            }) {
                selectedCategoryName = matched.name
            } else if !trimmedCategory.isEmpty {
                selectedCategoryName = trimmedCategory
            } else {
                selectedCategoryName = categories.first?.name ?? ""
            }
            date = extracted.date
            note = extracted.note
            rawOCRText = extracted.rawOCRText
            phase = .ready
        } catch is CancellationError {
            return
        } catch {
            isMissingKeyError = (error as? ReceiptAIError) == .missingAPIKey
            phase = .failed(error.localizedDescription)
        }
    }

    private func save() {
        guard phase == .ready, let amount, amount > 0 else { return }
        let trimmedSelection = selectedCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSelection.isEmpty else { return }
        let categories = store.engine(around: date).monthlyCategories
        let matched = categories.first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines) == trimmedSelection
        }
        let resolvedName = matched?.name ?? trimmedSelection
        let resolvedID = matched?.uuid ?? ""
        let entry = SpendEntry(
            dayKey: Calendar.current.startOfDay(for: date),
            categoryName: resolvedName,
            categoryID: resolvedID,
            amount: amount
        )
        entry.timestamp = date
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        modelContext.insert(entry)
        try? modelContext.save()
        store.invalidate()
        saveCount += 1
        dismiss()
    }
}
