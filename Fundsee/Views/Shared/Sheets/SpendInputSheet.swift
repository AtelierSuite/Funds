import SwiftData
import SwiftUI

struct SpendInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext

    @Environment(BudgetStore.self) private var store

    let date: Date
    let categoryName: String
    let categoryID: String?
    let scope: SpendScope
    let period: DateInterval?

    @Query private var periodEntries: [SpendEntry]

    @State private var amount: Decimal?
    @State private var note = ""
    @State private var recentAmounts: [Decimal] = []
    @State private var deletedSnapshot: DeletedSpendSnapshot?
    @State private var saveCount = 0
    @State private var chipTapCount = 0
    @FocusState private var focusedField: Field?

    @ScaledMetric(relativeTo: .largeTitle) private var amountFontSize: CGFloat = 44

    private enum Field {
        case amount, note
    }

    init(date: Date, categoryName: String, categoryID: String? = nil, scope: SpendScope = .day, period: DateInterval? = nil) {
        self.date = date
        self.categoryName = categoryName
        self.categoryID = categoryID
        self.scope = scope
        self.period = period
        let calendar = Calendar.current
        let dayStart = calendar.startOfDay(for: date)
        let start = period?.start ?? dayStart
        let end = period?.end ?? calendar.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart
        let scopeRaw = scope.rawValue
        _periodEntries = Query(
            filter: #Predicate { $0.dayKey >= start && $0.dayKey < end && $0.scopeRaw == scopeRaw },
            sort: \.timestamp,
            order: .reverse
        )
    }

    private var recordedEntries: [SpendEntry] {
        guard scope == .day else { return periodEntries }
        let engine = store.engine(around: date)
        return periodEntries.filter { engine.entry($0, belongsTo: categoryID ?? "", named: categoryName) }
    }

    private var category: TemplateCategory? {
        let categories = store.engine(around: date).monthlyCategories
        if let categoryID, !categoryID.isEmpty, let match = categories.first(where: { $0.uuid == categoryID }) {
            return match
        }
        return categories.first { $0.name == categoryName }
    }

    private var budget: Decimal? {
        let engine = store.engine(around: date)
        switch scope {
        case .day:
            guard let category else { return nil }
            let monthly = engine.monthlyCategoryBudget(for: category)
            return monthly > 0 ? monthly : nil
        case .week:
            return engine.weeklyExtra
        case .month:
            return engine.monthlyExtra
        }
    }

    private var spent: Decimal {
        recordedEntries.reduce(0) { $0 + $1.amount }
    }

    private var previewUsed: Decimal {
        guard scope == .day else { return spent }
        let engine = store.engine(around: date)
        let month = engine.monthInterval(containing: date)
        let targetID = category?.uuid ?? categoryID ?? ""
        let targetName = category?.name ?? categoryName
        return engine.entries(in: month, forCategoryNamed: targetName, categoryID: targetID)
            .reduce(0) { $0 + $1.amount }
    }

    private var recordedTitle: String {
        if period != nil {
            return String(localized: LocalizedStringResource("SpendInput.Recorded", defaultValue: "Recorded", locale: locale))
        }
        if date.isToday {
            return String(localized: LocalizedStringResource("Common.TodaysSpend", defaultValue: "Today's Spend", locale: locale))
        }
        let day = date.formatted(.dateTime.month(.abbreviated).day().locale(locale))
        return String(localized: LocalizedStringResource("Common.SpendOnDate", defaultValue: "Spend on \(day)", locale: locale))
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    inputArea
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if !recordedEntries.isEmpty {
                    Section(recordedTitle) {
                        ForEach(recordedEntries) { entry in
                            NavigationLink {
                                SpendEntryEditorView(entry: entry)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(period == nil
                                             ? entry.timestamp.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale))
                                             : entry.dayKey.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)))
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        if !entry.note.isEmpty {
                                            Text(entry.note)
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }
                                    Spacer()
                                    Text(entry.amount.currencyString)
                                        .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                        .monospacedDigit()
                                        .contentTransition(.numericText())
                                }
                            }
                            .swipeActions(edge: .trailing) {
                                Button("Common.Delete", systemImage: "trash", role: .destructive) {
                                    deletedSnapshot = DeletedSpendSnapshot(entry: entry)
                                    modelContext.delete(entry)
                                    try? modelContext.save()
                                    store.invalidate()
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle(categoryName)
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("SpendInput.Add") {
                        if let amount, amount > 0 {
                            let entry = SpendEntry(
                                dayKey: date,
                                categoryName: categoryName,
                                categoryID: categoryID ?? "",
                                amount: amount,
                                scope: scope
                            )
                            entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
                            modelContext.insert(entry)
                            try? modelContext.save()
                            store.invalidate()
                            saveCount += 1
                        }
                        dismiss()
                    }
                    .disabled((amount ?? 0) <= 0)
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Common.Done") {
                        focusedField = nil
                    }
                }
            }
            .undoDeleteBanner(snapshot: $deletedSnapshot) { snapshot in
                snapshot.restore(into: modelContext)
                store.invalidate()
            }
            .sensoryFeedback(.success, trigger: saveCount)
            .sensoryFeedback(.selection, trigger: chipTapCount)
            .onAppear {
                focusedField = .amount
                recentAmounts = store.recentAmounts(categoryID: categoryID, name: categoryName, scope: scope)
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var inputArea: some View {
        VStack(spacing: 24) {
            Text(date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(locale)))
                .font(.subheadline)
                .foregroundStyle(.secondary)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(locale.currencySymbol ?? Locale.current.currencySymbol ?? "")
                    .font(.system(size: amountFontSize * 0.65, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                TextField("Common.Amount", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .focused($focusedField, equals: .amount)
                    .font(.system(size: amountFontSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal)

            TextField("SpendInput.NotePlaceholder", text: $note)
                .focused($focusedField, equals: .note)
                .submitLabel(.done)
                .onSubmit { focusedField = nil }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.background.secondary, in: .capsule)
                .padding(.horizontal, 24)

            if let budget {
                SpendPreviewBar(
                    used: previewUsed,
                    pending: max(0, amount ?? 0),
                    budget: budget,
                    tint: category?.iconColor ?? .accentColor
                )
                .padding(.horizontal, 24)
            }

            if !recentAmounts.isEmpty {
                GlassEffectContainer {
                    HStack(spacing: 12) {
                        ForEach(recentAmounts, id: \.self) { recent in
                            Button {
                                amount = recent
                                chipTapCount += 1
                            } label: {
                                Text(recent.currencyString)
                                    .font(.callout.weight(.semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            }
                            .buttonStyle(.glass)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 16)
        .padding(.bottom, 8)
    }
}
