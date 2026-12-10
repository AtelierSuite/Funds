import AppIntents

@available(iOS 27.3, *) extension LogSpendIntent: ToolIntent {}
@available(iOS 27.3, *) extension LogOverallSpendIntent: ToolIntent {}
@available(iOS 27.3, *) extension CheckAffordabilityIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetBudgetStatusIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetTotalSpentIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetSpendRecordsIntent: ToolIntent {}
@available(iOS 27.3, *) extension EditSpendRecordIntent: ToolIntent {}
@available(iOS 27.3, *) extension DeleteSpendRecordIntent: ToolIntent {}
@available(iOS 27.3, *) extension UndoLastSpendIntent: ToolIntent {}
@available(iOS 27.3, *) extension GetDayPlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension ResetDayPlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension SetWeekdayPlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension CreatePlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension RenamePlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension DuplicatePlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension DeletePlanIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddCategoryIntent: ToolIntent {}
@available(iOS 27.3, *) extension SetCategoryBudgetIntent: ToolIntent {}
@available(iOS 27.3, *) extension RenameCategoryIntent: ToolIntent {}
@available(iOS 27.3, *) extension DeleteCategoryIntent: ToolIntent {}
@available(iOS 27.3, *) extension SetOverallBudgetIntent: ToolIntent {}
@available(iOS 27.3, *) extension SetCarryoverIntent: ToolIntent {}
@available(iOS 27.3, *) extension AddPlanReminderIntent: ToolIntent {}
@available(iOS 27.3, *) extension OpenTabIntent: ToolIntent {}
@available(iOS 27.3, *) extension ExportDataIntent: ToolIntent {}
