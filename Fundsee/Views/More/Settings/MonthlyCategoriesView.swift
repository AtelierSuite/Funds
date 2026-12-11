import SwiftData
import SwiftUI

struct MonthlyCategoriesView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store
    @Query(sort: [SortDescriptor(\BudgetTemplate.createdAt), SortDescriptor(\BudgetTemplate.uuid)]) private var templates: [BudgetTemplate]
    @Query private var allSettings: [PlanSettings]

    @State private var newCategoryName = ""
    @State private var newCategoryBudget: Decimal = 0
    @State private var isAddingCategory = false

    private static let iconRows: [[String]] = stride(from: 0, to: AppSymbol.categoryIcons.count, by: 5).map {
        Array(AppSymbol.categoryIcons[$0..<min($0 + 5, AppSymbol.categoryIcons.count)])
    }

    private var primaryTemplate: BudgetTemplate? {
        templates.first
    }

    var body: some View {
        List {
            if let settings = allSettings.primary {
                @Bindable var settings = settings
                Section {
                    Toggle("MonthlyCategories.ModeToggle", isOn: $settings.monthlyBudgetMode)
                } footer: {
                    Text("MonthlyCategories.ModeFooter")
                }
            }

            if let template = primaryTemplate {
                Section("Template.Section.Categories") {
                    ForEach(template.sortedCategories) { category in
                        MonthlyCategoryRow(category: category)
                    }
                    .onDelete { indexSet in
                        let sorted = template.sortedCategories
                        for index in indexSet {
                            modelContext.delete(sorted[index])
                        }
                        try? modelContext.save()
                    }
                    Button("Template.AddCategory", systemImage: "plus") {
                        newCategoryName = ""
                        newCategoryBudget = 0
                        isAddingCategory = true
                    }
                }

                let total = template.sortedCategories.reduce(Decimal(0)) {
                    $0 + ($1.monthlyBudget > 0 ? $1.monthlyBudget : $1.amount)
                }
                Section {
                    LabeledContent("MonthlyCategories.MonthlyTotal", value: total.currencyString)
                        .font(.headline)
                }
            }
        }
        .navigationTitle("More.MonthlyCategories")
        .toolbarTitleDisplayMode(.inline)
        .onDisappear { try? modelContext.save() }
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

    private func addCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let template = primaryTemplate else { return }
        let category = TemplateCategory(
            name: trimmed,
            amount: 0,
            sortOrder: (template.sortedCategories.last?.sortOrder ?? -1) + 1
        )
        category.monthlyBudget = newCategoryBudget
        category.template = template
        modelContext.insert(category)
        try? modelContext.save()
        store.invalidate()
    }
}

private struct MonthlyCategoryRow: View {
    @Bindable var category: TemplateCategory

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
            }
            TextField("Template.Field.Category", text: $category.name)
            Spacer()
            TextField("Common.Amount", value: $category.monthlyBudget, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
                .foregroundStyle(.secondary)
        }
    }
}
