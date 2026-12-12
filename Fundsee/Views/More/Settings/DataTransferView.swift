import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct DataTransferView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    @State private var isImportingCSV = false
    @State private var importMessage: String?
    @State private var shareURL: URL?

    @State private var isAutoExportEnabled = AutoExportService.isEnabled
    @State private var schedule = AutoExportService.schedule
    @State private var folderName = AutoExportService.folderName
    @State private var lastExportDate = AutoExportService.lastExportDate
    @State private var lastError = AutoExportService.lastError
    @State private var isPickingFolder = false
    @State private var exportStatusMessage: String?

    private static var importContentTypes: [UTType] {
        var types: [UTType] = [.commaSeparatedText, .plainText]
        if let sff = UTType("com.apple.iwork.numbers.sffnumbers") { types.append(sff) }
        if let pkg = UTType("com.apple.iwork.numbers.numbers") { types.append(pkg) }
        if let ext = UTType(filenameExtension: "numbers") { types.append(ext) }
        return types
    }

    var body: some View {
        List {
            Section {
                Button {
                    isImportingCSV = true
                } label: {
                    Label("DataTransfer.ImportFile", systemImage: "square.and.arrow.down")
                }
                .fileImporter(
                    isPresented: $isImportingCSV,
                    allowedContentTypes: Self.importContentTypes,
                    allowsMultipleSelection: true
                ) { result in
                    handleImport(result)
                }
            } header: {
                Text("DataTransfer.Section.Import")
            } footer: {
                Text("DataTransfer.Import.Footer")
            }

            Section {
                Button {
                    exportNumbers()
                } label: {
                    Label("DataTransfer.ExportNumbers", systemImage: "tablecells")
                }
                Button {
                    exportSpending()
                } label: {
                    Label("DataTransfer.ExportSpending", systemImage: "square.and.arrow.up")
                }
                Button {
                    exportBudgets()
                } label: {
                    Label("DataTransfer.ExportBudgets", systemImage: "chart.bar.doc.horizontal")
                }
            } header: {
                Text("DataTransfer.Section.ManualExport")
            } footer: {
                Text("DataTransfer.ManualExport.Footer")
            }

            Section {
                Toggle("AutoExport.Enabled", isOn: $isAutoExportEnabled)
                Picker("AutoExport.Schedule", selection: $schedule) {
                    ForEach(AutoExportSchedule.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
                LabeledContent(
                    "AutoExport.Folder.Current",
                    value: folderName ?? String(localized: "AutoExport.Folder.NotSet", defaultValue: "Not Selected")
                )
                Button("AutoExport.Folder.Choose") {
                    isPickingFolder = true
                }
                .fileImporter(
                    isPresented: $isPickingFolder,
                    allowedContentTypes: [.folder],
                    allowsMultipleSelection: false
                ) { result in
                    handleFolderSelection(result)
                }
                if folderName != nil {
                    Button("AutoExport.ExportNow") {
                        exportNow()
                    }
                    Button("AutoExport.Folder.Clear", role: .destructive) {
                        AutoExportService.clearFolderBookmark()
                        folderName = AutoExportService.folderName
                        lastError = AutoExportService.lastError
                        exportStatusMessage = nil
                    }
                }
                LabeledContent(
                    "AutoExport.LastExport",
                    value: lastExportDate?.formatted(date: .abbreviated, time: .shortened)
                        ?? String(localized: "AutoExport.Never", defaultValue: "Never")
                )
                if let exportStatusMessage {
                    Text(exportStatusMessage)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                if let lastError {
                    Text(lastError)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            } header: {
                Text("DataTransfer.Section.AutoExport")
            } footer: {
                Text("AutoExport.Footer")
            }
        }
        .navigationTitle("More.DataTransfer")
        .toolbarTitleDisplayMode(.inline)
        .onChange(of: isAutoExportEnabled) { _, newValue in
            AutoExportService.isEnabled = newValue
        }
        .onChange(of: schedule) { _, newValue in
            AutoExportService.schedule = newValue
        }
        .sheet(item: $shareURL) { url in
            ShareSheet(url: url)
        }
        .alert("More.ImportCSV.ResultTitle", isPresented: Binding(
            get: { importMessage != nil },
            set: { if !$0 { importMessage = nil } }
        )) {
            Button(role: .confirm) { importMessage = nil }
        } message: {
            Text(importMessage ?? "")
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
                    let summary = try CSVImporter.importFile(from: url, context: modelContext)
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

    private func exportNumbers() {
        do {
            shareURL = try NumbersExporter.exportWorkbook(
                entries: modelContext.fetch(FetchDescriptor<SpendEntry>()),
                categories: modelContext.fetch(FetchDescriptor<TemplateCategory>()),
                templates: modelContext.fetch(FetchDescriptor<BudgetTemplate>())
            )
        } catch {
            importMessage = error.localizedDescription
        }
    }

    private func exportSpending() {
        do {
            shareURL = try CSVExporter.exportEntries(
                modelContext.fetch(FetchDescriptor<SpendEntry>()),
                categories: modelContext.fetch(FetchDescriptor<TemplateCategory>())
            )
        } catch {
            importMessage = error.localizedDescription
        }
    }

    private func exportBudgets() {
        do {
            shareURL = try CSVExporter.exportMonthlyBudgets(
                modelContext.fetch(FetchDescriptor<BudgetTemplate>())
            )
        } catch {
            importMessage = error.localizedDescription
        }
    }

    private func handleFolderSelection(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            do {
                try AutoExportService.saveFolderBookmark(for: url)
                folderName = AutoExportService.folderName
                lastError = AutoExportService.lastError
                exportStatusMessage = nil
            } catch {
                lastError = error.localizedDescription
            }
        case .failure(let error):
            lastError = error.localizedDescription
        }
    }

    private func exportNow() {
        do {
            let result = try AutoExportService.exportNow(context: modelContext)
            lastExportDate = result.date
            lastError = nil
            exportStatusMessage = String(
                localized: "AutoExport.Status.Success",
                defaultValue: "Exported \(result.entryCount) entries to \(result.folderName)."
            )
        } catch {
            lastError = error.localizedDescription
            exportStatusMessage = nil
        }
    }
}
