import SwiftData
import SwiftUI
import UserNotifications
import WidgetKit

struct ManageDataView: View {
    @AppStorage("iCloudSyncEnabled") private var iCloudSyncEnabled = true
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false

    @Environment(\.modelContext) private var modelContext
    @Environment(\.saveFailed) private var saveFailed

    @State private var isConfirmingDeletion = false

    var body: some View {
        List {
            Section {
                Button("ManageData.DeleteAll", role: .destructive) {
                    isConfirmingDeletion = true
                }
            }
        }
        .navigationTitle("More.ManageData")
        .toolbarTitleDisplayMode(.inline)
        .alert("ManageData.DeleteAll.Alert.Title", isPresented: $isConfirmingDeletion) {
            Button(role: .cancel) {}
            Button("ManageData.DeleteAll.Alert.Delete", role: .destructive) {
                deleteAllData()
            }
        } message: {
            Text(iCloudSyncEnabled ? "ManageData.DeleteAll.Alert.Message.ICloud" : "ManageData.DeleteAll.Alert.Message")
        }
    }

    private func deleteAllData() {
        let deleted = modelContext.commit(reportingTo: saveFailed) {
            try deleteAll(SpendEntry.self)
            try deleteAll(DayOverride.self)
            try deleteAll(TemplateCategory.self)
            try deleteAll(TemplateReminder.self)
            try deleteAll(BudgetTemplate.self)
            try deleteAll(PlanSettings.self)
        }
        guard deleted else { return }

        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        Task { await SpotlightIndex.refresh() }
        WidgetCenter.shared.reloadAllTimelines()
        hasCompletedOnboarding = false
    }

    private func deleteAll<Model: PersistentModel>(_ type: Model.Type) throws {
        for model in try modelContext.fetch(FetchDescriptor<Model>()) {
            modelContext.delete(model)
        }
    }
}
