import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct MoreView: View {
    @AppStorage("iCloudSyncEnabled") private var iCloudSyncEnabled = true

    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    @State private var exportURL: URL?
    @State private var templatesExportURL: URL?
    @State private var openedPlan: BudgetTemplate?
    @State private var isImportingCSV = false
    @State private var importMessage: String?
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
                        TemplatesEditorView()
                    } label: {
                        SettingsLabel(title: "More.BudgetTemplates", systemImage: AppSymbol.budgetTemplate, color: .green)
                    }
                    NavigationLink {
                        WeekPlanEditorView()
                    } label: {
                        SettingsLabel(title: "More.WeekPlan", systemImage: "calendar", color: .blue)
                    }
                    NavigationLink {
                        OverallBudgetsView()
                    } label: {
                        SettingsLabel(title: "More.OverallBudgets", systemImage: "basket.fill", color: .teal)
                    }
                }

                Section("More.Section.Behavior") {
                    NavigationLink {
                        CarryoverSettingsView()
                    } label: {
                        SettingsLabel(title: "More.Leftovers", systemImage: "arrow.uturn.forward", color: .orange)
                    }
                    NavigationLink {
                        NotificationSettingsView()
                    } label: {
                        SettingsLabel(title: "More.Notifications", systemImage: "bell.badge.fill", color: .red)
                    }
                }

                Section {
                    Toggle(isOn: $iCloudSyncEnabled) {
                        SettingsLabel(title: "More.ICloudSync", systemImage: "icloud.fill", color: .cyan)
                    }
                } footer: {
                    Text("More.ICloudSync.Footer")
                }

                Section("More.Section.Export") {
                    Button("More.ImportCSV") {
                        isImportingCSV = true
                    }
                    Button("More.ExportSpending") {
                        exportURL = try? CSVExporter.exportEntries(
                            modelContext.fetch(FetchDescriptor<SpendEntry>()),
                            categories: modelContext.fetch(FetchDescriptor<TemplateCategory>())
                        )
                    }
                    Button("More.ExportTemplates") {
                        templatesExportURL = try? CSVExporter.exportTemplates(modelContext.fetch(FetchDescriptor<BudgetTemplate>()))
                    }
                }

                Section {
                    NavigationLink {
                        ManageDataView()
                    } label: {
                        SettingsLabel(title: "More.ManageData", systemImage: "externaldrive.fill", color: .gray)
                    }
                }

                Section {
                    Link(destination: URL(string: "https://github.com/AtelierSuite/Funds")!) {
                        HStack {
                            SettingsLabel(
                                title: "More.SourceCode",
                                systemImage: "chevron.left.forwardslash.chevron.right",
                                color: .gray
                            )
                            Spacer()
                            Text(verbatim: "AtelierSuite/Funds")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .tint(.primary)
                }
            }
            .navigationTitle("More.Title")
            .toolbarTitleDisplayMode(.inlineLarge)
            .sheet(item: $exportURL) { url in
                ShareSheet(url: url)
            }
            .sheet(item: $templatesExportURL) { url in
                ShareSheet(url: url)
            }
            .fileImporter(
                isPresented: $isImportingCSV,
                allowedContentTypes: [.commaSeparatedText, .plainText],
                allowsMultipleSelection: true
            ) { result in
                handleImport(result)
            }
            .alert("More.ImportCSV.ResultTitle", isPresented: Binding(
                get: { importMessage != nil },
                set: { if !$0 { importMessage = nil } }
            )) {
                Button(role: .confirm) { importMessage = nil }
            } message: {
                Text(importMessage ?? "")
            }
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

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var totalTx = 0
            var totalDup = 0
            var totalBudgets = 0
            var totalCats = 0
            do {
                for url in urls {
                    let summary = try CSVImporter.importCSV(from: url, context: modelContext)
                    totalTx += summary.importedTransactions
                    totalDup += summary.skippedDuplicates
                    totalBudgets += summary.importedBudgets
                    totalCats += summary.createdCategories
                }
                store.invalidate()
                importMessage = String(
                    localized: "More.ImportCSV.Summary",
                    defaultValue: "Imported \(totalTx) transactions (\(totalDup) duplicates skipped), \(totalBudgets) budgets, and \(totalCats) new categories."
                )
            } catch {
                importMessage = error.localizedDescription
            }
        case .failure(let error):
            importMessage = error.localizedDescription
        }
    }
}
