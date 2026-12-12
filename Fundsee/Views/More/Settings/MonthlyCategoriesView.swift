import SwiftData
import SwiftUI

struct MonthlyCategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store
    @Query(sort: [SortDescriptor(\BudgetTemplate.createdAt), SortDescriptor(\BudgetTemplate.uuid)]) private var templates: [BudgetTemplate]

    var isEmbedded = false

    @State private var newCategoryName = ""
    @State private var newCategoryBudget: Decimal = 0
    @State private var isAddingCategory = false
    @FocusState private var focusedCategoryID: PersistentIdentifier?

    private var primaryTemplate: BudgetTemplate? {
        templates.first
    }

    private var displayedCategories: [TemplateCategory] {
        store.engine().monthlyCategories
    }

    var body: some View {
        if isEmbedded {
            listContent
        } else {
            listContent
                .navigationTitle("More.MonthlyCategories")
                .toolbarTitleDisplayMode(.inline)
        }
    }

    private var listContent: some View {
        let categories = displayedCategories
        let engine = store.engine()
        return List {
            Section("Template.Section.Categories") {
                ForEach(categories) { category in
                    MonthlyCategoryRow(category: category, focusedID: $focusedCategoryID) {
                        saveAndInvalidate()
                    }
                }
                .onDelete { indexSet in
                    deleteCategories(at: indexSet, from: categories)
                }
                Button("Template.AddCategory", systemImage: "plus") {
                    newCategoryName = ""
                    newCategoryBudget = 0
                    isAddingCategory = true
                }
            }

            let total = categories.reduce(Decimal(0)) {
                $0 + engine.monthlyCategoryBudget(for: $1)
            }
            Section {
                LabeledContent("MonthlyCategories.MonthlyTotal", value: total.currencyString)
                    .font(.headline)
                    .monospacedDigit()
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Common.Done") {
                    focusedCategoryID = nil
                }
            }
        }
        .onDisappear {
            saveAndInvalidate()
        }
        .alert("Template.AddCategory", isPresented: $isAddingCategory) {
            TextField("Template.Field.Category", text: $newCategoryName)
            TextField("Common.Amount", value: $newCategoryBudget, format: .number)
                .keyboardType(.decimalPad)
            Button(role: .cancel) {}
            Button(role: .confirm) {
                addCategory()
            }
        }
    }

    private func saveAndInvalidate() {
        try? modelContext.save()
        store.invalidate()
    }

    private func deleteCategories(at indexSet: IndexSet, from categories: [TemplateCategory]) {
        for index in indexSet {
            let target = categories[index]
            let key = target.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if key.isEmpty {
                modelContext.delete(target)
            } else {
                for template in templates {
                    for candidate in template.sortedCategories where candidate.name.trimmingCharacters(in: .whitespacesAndNewlines) == key {
                        modelContext.delete(candidate)
                    }
                }
            }
        }
        saveAndInvalidate()
    }

    private func ensurePrimaryTemplate() -> BudgetTemplate {
        if let existing = primaryTemplate {
            return existing
        }
        let created = BudgetTemplate(name: "Monthly Budget", iconName: "wallet.bifold.fill")
        modelContext.insert(created)
        return created
    }

    private func addCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let matches = templates.flatMap(\.sortedCategories).filter {
            $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
        if !matches.isEmpty {
            for match in matches {
                match.monthlyBudget = newCategoryBudget
            }
            saveAndInvalidate()
            return
        }
        let template = ensurePrimaryTemplate()
        let nextOrder = (displayedCategories.last?.sortOrder ?? -1) + 1
        let category = TemplateCategory(
            name: trimmed,
            amount: 0,
            sortOrder: nextOrder
        )
        category.monthlyBudget = newCategoryBudget
        category.template = template
        modelContext.insert(category)
        saveAndInvalidate()
    }
}

private struct MonthlyCategoryRow: View {
    @Bindable var category: TemplateCategory
    var focusedID: FocusState<PersistentIdentifier?>.Binding
    var onCommit: () -> Void

    private static let iconRows: [[String]] = stride(from: 0, to: AppSymbol.categoryIcons.count, by: 5).map {
        Array(AppSymbol.categoryIcons[$0..<min($0 + 5, AppSymbol.categoryIcons.count)])
    }

    var body: some View {
        HStack(spacing: 12) {
            Menu {
                ForEach(Array(Self.iconRows.enumerated()), id: \.offset) { index, row in
                    Picker(selection: $category.iconName) {
                        ForEach(row, id: \.self) { icon in
                            Image(systemName: icon)
                                .tag(icon)
                        }
                    } label: {
                        if index == 0 {
                            Text("Template.Section.Icon")
                        }
                    }
                    .pickerStyle(.palette)
                }
            } label: {
                RoundRectIcon(systemImage: category.iconName, color: category.iconColor)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(.rect)
            }
            TextField("Template.Field.Category", text: $category.name)
            Spacer()
            TextField("Common.Amount", value: $category.monthlyBudget, format: .number)
                .keyboardType(.decimalPad)
                .focused(focusedID, equals: category.id)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .frame(minWidth: 72, maxWidth: 120)
                .foregroundStyle(.secondary)
        }
        .onChange(of: category.iconName) { _, _ in
            onCommit()
        }
    }
}
