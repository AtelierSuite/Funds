import AppIntents
import SwiftData
import SwiftUI

struct SpendEntryEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    let entry: SpendEntry

    @State private var amount: Decimal?
    @State private var day: Date
    @State private var note: String
    @State private var saveCount = 0
    @FocusState private var amountFocused: Bool

    init(entry: SpendEntry) {
        self.entry = entry
        _amount = State(initialValue: entry.amount)
        _day = State(initialValue: entry.dayKey)
        _note = State(initialValue: entry.note)
    }

    var body: some View {
        Form {
            Section {
                TextField("Common.Amount", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .focused($amountFocused)
                    .font(.system(.title2, design: .rounded, weight: .bold))
                    .monospacedDigit()
                DatePicker("EntryEditor.Date", selection: $day, displayedComponents: .date)
                TextField("EntryEditor.Note", text: $note, axis: .vertical)
            }
            Section {
                Button("EntryEditor.Delete", role: .destructive) {
                    modelContext.delete(entry)
                    try? modelContext.save()
                    store.invalidate()
                    dismiss()
                }
            }
        }
        .navigationTitle("EntryEditor.Title")
        .toolbarTitleDisplayMode(.inline)
        .userActivity(SpendRecordEntity.activityType) { activity in
            activity.appEntityIdentifier = EntityIdentifier(for: SpendRecordEntity.self, identifier: SpendRecordEntity.id(for: entry))
        }
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button(role: .confirm) { save() }
                    .disabled((amount ?? 0) <= 0)
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Common.Done") {
                    amountFocused = false
                }
            }
        }
        .sensoryFeedback(.success, trigger: saveCount)
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        entry.amount = amount
        entry.dayKey = Calendar.current.startOfDay(for: day)
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        try? modelContext.save()
        store.invalidate()
        saveCount += 1
        dismiss()
    }
}
