import SwiftData
import SwiftUI

struct TemplatesEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \BudgetTemplate.createdAt) private var templates: [BudgetTemplate]

    @State private var newTemplate: BudgetTemplate?

    var body: some View {
        List {
            ForEach(templates) { template in
                PlanRow(template: template)
            }
            .onDelete { indexSet in
                for index in indexSet {
                    modelContext.delete(templates[index])
                }
                try? modelContext.save()
            }
        }
        .navigationTitle("Templates.Title")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Templates.Add", systemImage: "plus") {
                    let template = DefaultData.insertBlankTemplate(
                        named: String(localized: "Templates.NewTemplate", defaultValue: "New Plan"),
                        context: modelContext
                    )
                    try? modelContext.save()
                    newTemplate = template
                }
            }
        }
        .navigationDestination(item: $newTemplate) { template in
            TemplateDetailView(template: template)
        }
    }
}
