import SwiftData
import SwiftUI

struct TemplatesEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.saveFailed) private var saveFailed
    @Query(sort: \BudgetTemplate.createdAt) private var templates: [BudgetTemplate]

    @State private var newTemplate: BudgetTemplate?

    var body: some View {
        List {
            ForEach(templates) { template in
                PlanRow(template: template)
            }
            .onDelete { indexSet in
                modelContext.commit(reportingTo: saveFailed) {
                    for index in indexSet {
                        modelContext.delete(templates[index])
                    }
                }
            }
        }
        .navigationTitle("Templates.Title")
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Templates.Add", systemImage: "plus") {
                    var template: BudgetTemplate?
                    let added = modelContext.commit(reportingTo: saveFailed) {
                        template = DefaultData.insertBlankTemplate(
                            named: String(localized: "Templates.NewTemplate", defaultValue: "New Plan"),
                            context: modelContext
                        )
                    }
                    if added { newTemplate = template }
                }
            }
        }
        .navigationDestination(item: $newTemplate) { template in
            TemplateDetailView(template: template)
        }
    }
}
