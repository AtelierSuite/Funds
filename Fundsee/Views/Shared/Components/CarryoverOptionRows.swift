import SwiftUI

struct CarryoverOptionRows: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.saveFailed) private var saveFailed

    let settings: PlanSettings

    var body: some View {
        ForEach(CarryoverBehavior.allCases) { behavior in
            Button {
                modelContext.commit(reportingTo: saveFailed) { settings.carryover = behavior }
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(behavior.title)
                            .font(.body.weight(.medium))
                        Text(behavior.subtitle)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    if settings.carryover == behavior {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
            }
            .tint(.primary)
        }
    }
}
