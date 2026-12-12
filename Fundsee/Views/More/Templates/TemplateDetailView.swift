import AppIntents
import SwiftData
import SwiftUI

struct TemplateDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store
    @Bindable var template: BudgetTemplate

    @State private var notificationsDenied = false

    var body: some View {
        List {
            Section("Template.Section.Name") {
                TextField("Template.Field.Name", text: $template.name)
            }
            Section("Template.Section.Icon") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                    ForEach(AppSymbol.planIcons, id: \.self) { icon in
                        Button {
                            template.iconName = icon
                        } label: {
                            Image(systemName: icon)
                                .font(.title3)
                                .frame(maxWidth: .infinity, minHeight: 44)
                                .background(
                                    template.iconName == icon ? Color.accentColor.opacity(0.2) : Color.clear,
                                    in: .rect(cornerRadius: 10)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(iconAccessibilityLabel(for: icon))
                        .accessibilityAddTraits(template.iconName == icon ? .isSelected : [])
                    }
                }
            }
            Section("Template.Section.Categories") {
                ForEach(template.sortedCategories) { category in
                    CategoryAmountRow(category: category)
                }
                .onDelete { indexSet in
                    let sorted = template.sortedCategories
                    for index in indexSet {
                        modelContext.delete(sorted[index])
                    }
                    try? modelContext.save()
                }
                Button("Template.AddCategory", systemImage: "plus") {
                    let category = TemplateCategory(
                        name: String(localized: "Template.NewCategory", defaultValue: "New Category"),
                        amount: 0,
                        sortOrder: (template.sortedCategories.last?.sortOrder ?? -1) + 1
                    )
                    category.template = template
                    modelContext.insert(category)
                    try? modelContext.save()
                }
            }
            Section {
                ForEach(template.sortedReminders) { reminder in
                    ReminderRow(reminder: reminder)
                }
                .onDelete { indexSet in
                    let sorted = template.sortedReminders
                    for index in indexSet {
                        modelContext.delete(sorted[index])
                    }
                    try? modelContext.save()
                }
                if template.sortedReminders.count < TemplateReminder.limitPerPlan {
                    Button("Template.AddReminder", systemImage: "plus", action: addReminder)
                }
            } header: {
                Text("Template.Section.Reminders")
            } footer: {
                Text(notificationsDenied ? "Template.Reminders.Footer.Denied" : "Template.Reminders.Footer")
            }
            Section {
                LabeledContent("Template.DailyTotal", value: template.total.currencyString)
                    .font(.headline)
            }
        }
        .navigationTitle(template.name)
        .toolbarTitleDisplayMode(.inline)
        .userActivity(PlanEntity.activityType) { activity in
            activity.title = template.name
            activity.appEntityIdentifier = EntityIdentifier(for: PlanEntity.self, identifier: template.uuid)
        }
        .onDisappear { try? modelContext.save() }
        .task { notificationsDenied = await NotificationService.isDenied() }
    }

    private func addReminder() {
        let reminder = TemplateReminder()
        reminder.template = template
        modelContext.insert(reminder)
        try? modelContext.save()
        Task {
            _ = await NotificationService.requestAuthorization()
            notificationsDenied = await NotificationService.isDenied()
            await NotificationService.reschedule(engine: store.engine())
        }
    }

    private func iconAccessibilityLabel(for icon: String) -> LocalizedStringKey {
        switch icon {
        case "building.2.fill": "Template.Icon.Office"
        case "house.fill": "Template.Icon.Home"
        case "sofa.fill": "Template.Icon.Relax"
        case "party.popper.fill": "Template.Icon.Celebration"
        case "airplane": "Template.Icon.Travel"
        case "figure.walk": "Template.Icon.Outdoors"
        case "cart.fill": "Template.Icon.Shopping"
        case "star.fill": "Template.Icon.Favorite"
        default: "Template.Section.Icon"
        }
    }
}
