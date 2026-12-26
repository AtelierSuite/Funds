import SwiftData
import SwiftUI

struct CarryoverSettingsView: View {
    @Query private var allSettings: [PlanSettings]

    var body: some View {
        List {
            if let settings = allSettings.primary {
                Section {
                    CarryoverOptionRows(settings: settings)
                } footer: {
                    Text("Carryover.Footer")
                }
            }
        }
        .navigationTitle("More.Leftovers")
        .toolbarTitleDisplayMode(.inline)
    }
}
