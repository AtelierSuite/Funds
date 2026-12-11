import SwiftData
import SwiftUI
import UniformTypeIdentifiers

struct AutoExportSettingsView: View {
    @Environment(\.modelContext) private var modelContext

    @State private var isEnabled = AutoExportService.isEnabled
    @State private var schedule = AutoExportService.schedule
    @State private var folderName = AutoExportService.folderName
    @State private var lastExportDate = AutoExportService.lastExportDate
    @State private var lastError = AutoExportService.lastError
    @State private var isPickingFolder = false
    @State private var exportStatusMessage: String?

    var body: some View {
        List {
            Section {
                Toggle("AutoExport.Enabled", isOn: $isEnabled)
                Picker("AutoExport.Schedule", selection: $schedule) {
                    ForEach(AutoExportSchedule.allCases) { option in
                        Text(option.title).tag(option)
                    }
                }
            } footer: {
                Text("AutoExport.Footer")
            }

            Section("AutoExport.Section.Folder") {
                LabeledContent(
                    "AutoExport.Folder.Current",
                    value: folderName ?? String(localized: "AutoExport.Folder.NotSet", defaultValue: "Not Selected")
                )
                Button("AutoExport.Folder.Choose") {
                    isPickingFolder = true
                }
                if folderName != nil {
                    Button("AutoExport.Folder.Clear", role: .destructive) {
                        AutoExportService.clearFolderBookmark()
                        folderName = AutoExportService.folderName
                        lastError = AutoExportService.lastError
                        exportStatusMessage = nil
                    }
                }
            }

            Section("AutoExport.Section.Status") {
                LabeledContent(
                    "AutoExport.LastExport",
                    value: lastExportDate?.formatted(date: .abbreviated, time: .shortened)
                        ?? String(localized: "AutoExport.Never", defaultValue: "Never")
                )
                Button("AutoExport.ExportNow") {
                    exportNow()
                }
                .disabled(folderName == nil)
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
            }
        }
        .navigationTitle("More.AutoExport")
        .toolbarTitleDisplayMode(.inline)
        .onChange(of: isEnabled) { _, newValue in
            AutoExportService.isEnabled = newValue
        }
        .onChange(of: schedule) { _, newValue in
            AutoExportService.schedule = newValue
        }
        .fileImporter(
            isPresented: $isPickingFolder,
            allowedContentTypes: [.folder],
            allowsMultipleSelection: false
        ) { result in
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
