import Foundation

enum CarryoverBehavior: String, CaseIterable, Identifiable {
    case leaveAsIs
    case nextMonth

    var id: String { rawValue }

    var title: String {
        switch self {
        case .leaveAsIs: String(localized: "Carryover.LeaveAsIs.Title", defaultValue: "Leave As-Is")
        case .nextMonth: String(localized: "Carryover.NextMonth.Title", defaultValue: "Carry to Next Month")
        }
    }

    var subtitle: String {
        switch self {
        case .leaveAsIs: String(localized: "Carryover.LeaveAsIs.Subtitle", defaultValue: "Each month's budget stands on its own.")
        case .nextMonth: String(localized: "Carryover.NextMonth.Subtitle", defaultValue: "Last month's leftover or overspend adjusts this month's budget.")
        }
    }
}
