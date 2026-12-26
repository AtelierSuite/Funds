import AppIntents
import SwiftData
import SwiftUI

struct SpendEntryEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let entry: SpendEntry

    @State private var amount: Decimal?
    @State private var day: Date
    @State private var note: String
    @State private var saveFailed = false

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
                    .font(.system(.title2, design: .rounded, weight: .bold))
                DatePicker("EntryEditor.Date", selection: $day, displayedComponents: .date)
                TextField("EntryEditor.Note", text: $note, axis: .vertical)
            }
            Section {
                Button("EntryEditor.Delete", role: .destructive) {
                    commit { modelContext.delete(entry) }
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
        }
        .saveFailedAlert(isPresented: $saveFailed)
    }

    private func save() {
        guard let amount, amount > 0 else { return }
        commit {
            entry.amount = amount
            entry.dayKey = Calendar.current.startOfDay(for: day)
            entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func commit(_ changes: () -> Void) {
        do {
            try modelContext.commit(changes)
            dismiss()
        } catch {
            saveFailed = true
        }
    }
}
