import SwiftUI

struct PlanRow: View {
    let template: BudgetTemplate

    var body: some View {
        NavigationLink {
            TemplateDetailView(template: template)
        } label: {
            HStack {
                Label {
                    Text(template.name)
                } icon: {
                    RoundRectIcon(systemImage: template.iconName)
                }
                Spacer()
                Text(template.total.currencyString)
                    .foregroundStyle(.secondary)
            }
        }
    }
}
