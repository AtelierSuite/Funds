import SwiftData
import SwiftUI

struct OnboardingCarryoverSection: View {
    @Query private var allSettings: [PlanSettings]

    var body: some View {
        if let settings = allSettings.primary {
            Section("Onboarding.Carryover.Header") {
                CarryoverOptionRows(settings: settings)
            }
        }
    }
}
