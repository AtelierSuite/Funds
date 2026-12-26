import SwiftUI

struct CarryoverOptionRows: View {
    @Environment(\.modelContext) private var modelContext

    let settings: PlanSettings

    var body: some View {
        ForEach(CarryoverBehavior.allCases) { behavior in
            Button {
                settings.carryover = behavior
                try? modelContext.save()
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
