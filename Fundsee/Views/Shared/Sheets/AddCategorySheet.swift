import SwiftData
import SwiftUI

struct AddCategorySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    @Query(sort: [SortDescriptor(\BudgetTemplate.createdAt), SortDescriptor(\BudgetTemplate.uuid)]) private var templates: [BudgetTemplate]

    @State private var name = ""
    @State private var monthlyBudget: Decimal?
    @State private var iconName = AppSymbol.categoryIcons.first ?? "tag.fill"
    @State private var saveCount = 0
    @FocusState private var focusedField: Field?

    private enum Field {
        case name, budget
    }

    private let iconColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 6)

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Template.Field.Category", text: $name)
                        .focused($focusedField, equals: .name)
                        .submitLabel(.next)
                        .onSubmit { focusedField = .budget }

                    HStack {
                        Text(locale.currencySymbol ?? Locale.current.currencySymbol ?? "")
                            .foregroundStyle(.secondary)
                        TextField("Common.Amount", value: $monthlyBudget, format: .number)
                            .keyboardType(.decimalPad)
                            .monospacedDigit()
                            .focused($focusedField, equals: .budget)
                    }
                }

                Section("Template.Section.Icon") {
                    LazyVGrid(columns: iconColumns, spacing: 10) {
                        ForEach(AppSymbol.categoryIcons, id: \.self) { icon in
                            let isSelected = iconName == icon
                            let tint = CategoryIconPalette.color(for: icon)
                            Button {
                                iconName = icon
                            } label: {
                                RoundRectIcon(systemImage: icon, color: tint)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        isSelected ? tint.opacity(0.14) : Color.clear,
                                        in: .rect(cornerRadius: 11)
                                    )
                                    .overlay {
                                        if isSelected {
                                            RoundedRectangle(cornerRadius: 11)
                                                .strokeBorder(tint, lineWidth: 2)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("Today.Action.AddCategory")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(trimmedName.isEmpty)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Common.Done") {
                        focusedField = nil
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: iconName)
            .sensoryFeedback(.success, trigger: saveCount)
            .onAppear {
                focusedField = .name
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func ensurePrimaryTemplate() -> BudgetTemplate {
        if let existing = templates.first {
            return existing
        }
        let created = BudgetTemplate(name: "Monthly Budget", iconName: "wallet.bifold.fill")
        modelContext.insert(created)
        return created
    }

    private func save() {
        let trimmed = trimmedName
        guard !trimmed.isEmpty else { return }

        let resolvedBudget = max(0, monthlyBudget ?? 0)
        let existingCategories = store.engine().monthlyCategories
        let hasExisting = existingCategories.contains {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }

        if hasExisting {
            for template in templates {
                for candidate in template.sortedCategories where
                    candidate.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        .localizedCaseInsensitiveCompare(trimmed) == .orderedSame {
                    candidate.iconName = iconName
                    candidate.monthlyBudget = resolvedBudget
                }
            }
        } else {
            let template = ensurePrimaryTemplate()
            let nextOrder = (existingCategories.last?.sortOrder ?? -1) + 1
            let category = TemplateCategory(
                name: trimmed,
                amount: 0,
                sortOrder: nextOrder,
                iconName: iconName
            )
            category.monthlyBudget = resolvedBudget
            category.template = template
            modelContext.insert(category)
        }

        try? modelContext.save()
        store.invalidate()
        saveCount += 1
        dismiss()
    }
}
