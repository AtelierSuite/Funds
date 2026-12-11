import AppIntents
import Foundation
import SwiftData
import UniformTypeIdentifiers

struct LogScreenshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Intent.LogScreenshot.Title"
    static let description = IntentDescription("Intent.LogScreenshot.Description")

    @Parameter(
        title: "Intent.Parameter.Image",
        description: "Intent.ParameterDescription.Image",
        supportedContentTypes: [.image],
        inputConnectionBehavior: .connectToPreviousIntentResult
    )
    var image: IntentFile

    @Parameter(title: "Intent.Parameter.ConfirmBeforeSaving", description: "Intent.ParameterDescription.ConfirmBeforeSaving", default: false)
    var confirmBeforeSaving: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Intent.LogScreenshot.Summary \(\.$image)") {
            \.$confirmBeforeSaving
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<SpendRecordEntity> & ProvidesDialog {
        let data = image.data
        let engine = IntentData.engine()
        let categories = engine.monthlyCategories
        let extracted = try await DeepSeekReceiptService.analyzeImageData(data, categories: categories.map(\.name))

        let target = extracted.categoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        let matched = categories.first {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(target) == .orderedSame
        } ?? categories.first
        let resolvedName = matched?.name ?? extracted.categoryName
        let resolvedID = matched?.uuid ?? ""

        let amountText = extracted.amount.currencyString
        if confirmBeforeSaving {
            try await requestConfirmation(dialog: IntentDialog(text: String(
                localized: "Intent.LogScreenshot.Confirm",
                defaultValue: "Log \(amountText) for \(resolvedName)?"
            )))
        }

        let entry = SpendEntry(
            dayKey: Calendar.current.startOfDay(for: extracted.date),
            categoryName: resolvedName,
            categoryID: resolvedID,
            amount: extracted.amount
        )
        entry.timestamp = extracted.date
        entry.note = extracted.note
        IntentData.context.insert(entry)
        try await IntentData.commit()

        let record = SpendRecordEntity(entry)
        let dialog: String
        if extracted.note.isEmpty {
            dialog = String(
                localized: "Intent.LogScreenshot.Dialog",
                defaultValue: "Logged \(amountText) for \(resolvedName)."
            )
        } else {
            let noteText = extracted.note
            dialog = String(
                localized: "Intent.LogScreenshot.Dialog.WithNote",
                defaultValue: "Logged \(amountText) for \(resolvedName) (\(noteText))."
            )
        }
        return .result(value: record, dialog: IntentDialog(text: dialog))
    }
}
