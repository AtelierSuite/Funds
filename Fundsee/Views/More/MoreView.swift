import SwiftData
import SwiftUI

struct MoreView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var openedPlan: BudgetTemplate?
    @State private var navigation = AppNavigation.shared

    var body: some View {
        NavigationStack {
            List {
                Section("More.Section.BudgetSetup") {
                    NavigationLink {
                        MonthlyCategoriesView()
                    } label: {
                        SettingsLabel(title: "More.MonthlyCategories", systemImage: "list.bullet.rectangle.portrait.fill", color: .indigo)
                    }
                    NavigationLink {
                        CarryoverSettingsView()
                    } label: {
                        SettingsLabel(title: "More.Leftovers", systemImage: "arrow.uturn.forward", color: .orange)
                    }
                }

                Section("More.Section.Behavior") {
                    NavigationLink {
                        AISettingsView()
                    } label: {
                        SettingsLabel(title: "More.AIScan", systemImage: "sparkles", color: .purple)
                    }
                    NavigationLink {
                        NotificationSettingsView()
                    } label: {
                        SettingsLabel(title: "More.Notifications", systemImage: "bell.badge.fill", color: .red)
                    }
                }

                Section("More.Section.Data") {
                    NavigationLink {
                        DataTransferView()
                    } label: {
                        SettingsLabel(title: "More.DataTransfer", systemImage: "arrow.up.arrow.down.circle.fill", color: .cyan)
                    }
                    NavigationLink {
                        ManageDataView()
                    } label: {
                        SettingsLabel(title: "More.ManageData", systemImage: "externaldrive.fill", color: .gray)
                    }
                }

                Section {
                    Link(destination: URL(string: "https://github.com/cuilh/Funds")!) {
                        HStack {
                            SettingsLabel(
                                title: "More.SourceCode",
                                systemImage: "chevron.left.forwardslash.chevron.right",
                                color: .gray
                            )
                            Spacer()
                            Text(verbatim: "cuilh/Funds")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                }
            }
            .navigationTitle("More.Title")
            .toolbarTitleDisplayMode(.inlineLarge)
            .navigationDestination(item: $openedPlan) { template in
                TemplateDetailView(template: template)
            }
            .onChange(of: navigation.planID, initial: true) { _, id in
                guard let id else { return }
                navigation.planID = nil
                let descriptor = FetchDescriptor<BudgetTemplate>(predicate: #Predicate { $0.uuid == id })
                openedPlan = (try? modelContext.fetch(descriptor))?.first
            }
        }
    }
}
