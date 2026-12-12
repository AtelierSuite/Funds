import SwiftData
import SwiftUI
import UIKit
import WidgetKit

struct ContentView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase
    @Environment(BudgetStore.self) private var store

    @State private var navigation = AppNavigation.shared
    @State private var openedRecord: SpendEntry?
    @State private var pendingScreenshot: IdentifiableImageData?

    var body: some View {
        TabView(selection: $navigation.selectedTab) {
            Tab("Tab.Today", systemImage: "sun.max.fill", value: "today") {
                TodayView()
            }
            Tab("Tab.Month", systemImage: "calendar", value: "month") {
                MonthView()
            }
            Tab("Tab.Year", systemImage: "chart.bar.xaxis", value: "year") {
                YearView()
            }
            Tab("Tab.More", systemImage: "ellipsis", value: "more") {
                MoreView()
            }
        }
        .onChange(of: navigation.selectedTab, initial: true) { _, tab in
            if tab == "week" {
                navigation.selectedTab = "today"
            }
        }
        .sheet(item: $openedRecord) { entry in
            NavigationStack {
                SpendEntryEditorView(entry: entry)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { openedRecord = nil }
                        }
                    }
            }
        }
        .sheet(item: $pendingScreenshot) { item in
            AIScreenshotConfirmSheet(imageData: item.data)
        }
        .onOpenURL { url in
            guard url.isFileURL,
                  let data = try? ScreenshotOCRService.loadImageData(from: url),
                  UIImage(data: data) != nil else {
                return
            }
            pendingScreenshot = IdentifiableImageData(data: data)
        }
        .onChange(of: navigation.recordID, initial: true) { _, id in
            guard let id else { return }
            navigation.recordID = nil
            guard let persistentID = SpendRecordEntity.persistentID(from: id) else { return }
            var descriptor = FetchDescriptor<SpendEntry>(predicate: #Predicate { $0.persistentModelID == persistentID })
            descriptor.fetchLimit = 1
            openedRecord = (try? modelContext.fetch(descriptor))?.first
        }
        .task {
            DefaultData.seedIfNeeded(context: modelContext)
            #if DEBUG
            importDebugCSVIfRequested()
            #endif
            DefaultData.seedSampleDataIfRequested(context: modelContext)
            FundsShortcuts.updateAppShortcutParameters()
        }
        .task(id: store.revision) {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await NotificationService.reschedule(engine: store.engine())
            await SpotlightIndex.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                store.refresh()
                AutoExportService.runIfDue(context: modelContext)
            } else {
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }

    #if DEBUG
    private func importDebugCSVIfRequested() {
        guard let dirPath = UserDefaults.standard.string(forKey: "importCSVDir"), !dirPath.isEmpty else { return }
        let dirURL = URL(fileURLWithPath: dirPath)
        let budgetURL = dirURL.appendingPathComponent("Budget_converted.csv")
        let txURL = dirURL.appendingPathComponent("Transactions_converted.csv")

        if UserDefaults.standard.bool(forKey: "resetBeforeImport") {
            for model in (try? modelContext.fetch(FetchDescriptor<SpendEntry>())) ?? [] { modelContext.delete(model) }
            for model in (try? modelContext.fetch(FetchDescriptor<DayOverride>())) ?? [] { modelContext.delete(model) }
            for model in (try? modelContext.fetch(FetchDescriptor<TemplateReminder>())) ?? [] { modelContext.delete(model) }
            for model in (try? modelContext.fetch(FetchDescriptor<TemplateCategory>())) ?? [] { modelContext.delete(model) }
            for model in (try? modelContext.fetch(FetchDescriptor<BudgetTemplate>())) ?? [] { modelContext.delete(model) }
            try? modelContext.save()
        }

        if FileManager.default.fileExists(atPath: budgetURL.path) {
            _ = try? CSVImporter.importCSV(from: budgetURL, context: modelContext)
        }
        if FileManager.default.fileExists(atPath: txURL.path) {
            _ = try? CSVImporter.importCSV(from: txURL, context: modelContext)
        }
        store.invalidate()
    }
    #endif
}

#Preview {
    let container = try! ModelContainer(
        for: AppGroup.schema,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    )
    ContentView()
        .modelContainer(container)
        .environment(BudgetStore(context: container.mainContext))
}
