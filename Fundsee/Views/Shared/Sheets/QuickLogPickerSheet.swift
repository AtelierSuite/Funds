import SwiftUI

struct QuickLogPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(BudgetStore.self) private var store

    let onPick: (SpendTarget) -> Void

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    var body: some View {
        let engine = store.engine(around: today)
        let categories = engine.monthlyCategories
        let month = engine.monthInterval(containing: today)
        NavigationStack {
            ScrollView {
                if categories.isEmpty {
                    ContentUnavailableView(
                        "Today.NoCategories.Title",
                        systemImage: "square.dashed"
                    )
                } else {
                    LazyVGrid(columns: CategoryGridCell.columns, spacing: CategoryGridCell.spacing) {
                        ForEach(categories) { category in
                            let monthUsed = engine.entries(in: month, forCategoryNamed: category.name, categoryID: category.uuid)
                                .reduce(Decimal(0)) { $0 + $1.amount }
                            let monthlyBudget = engine.monthlyCategoryBudget(for: category)
                            Button {
                                onPick(SpendTarget(name: category.name, categoryID: category.uuid))
                            } label: {
                                CategoryGridCell(
                                    category: CategorySnapshot(
                                        category,
                                        used: monthUsed,
                                        budget: monthlyBudget
                                    ),
                                    showBudget: monthlyBudget > 0
                                )
                            }
                            .buttonStyle(TactileCardButtonStyle())
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("QuickLog.Title")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
