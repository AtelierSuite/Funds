import AppIntents

@available(iOS 27.3, *)
@AppEntity(.generable)
struct DayPlanAssignment: TransientAppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "Intent.Parameter.Assignment")

    @Property(title: "Intent.Parameter.Plan", description: "Intent.ParameterDescription.PlanName")
    var planName: String

    @Property(title: "Intent.Parameter.StartDate", description: "Intent.ParameterDescription.AssignmentStart")
    var startDate: Date

    @Property(title: "Intent.Parameter.EndDate", description: "Intent.ParameterDescription.AssignmentEnd")
    var endDate: Date

    var displayRepresentation: DisplayRepresentation {
        let rangeText = IntentData.rangeLabel(IntentData.days(from: IntentData.calendarDay(startDate), through: IntentData.calendarDay(endDate)))
        return DisplayRepresentation(
            title: LocalizedStringResource("Intent.Verbatim", defaultValue: "\(planName)"),
            subtitle: LocalizedStringResource("Intent.Verbatim", defaultValue: "\(rangeText)")
        )
    }

    init() {}
}
