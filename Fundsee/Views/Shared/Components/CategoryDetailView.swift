import SwiftData
import SwiftUI

struct CategoryDetailView: View {
    @Environment(BudgetStore.self) private var store
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext

    let categoryName: String
    let categoryID: String?
    let iconName: String
    let interval: DateInterval
    let periodTitle: String
    let budget: Decimal
    let canAddEntry: Bool

    @State private var showingAddSheet = false
    @State private var deletedSnapshot: DeletedSpendSnapshot?

    init(
        categoryName: String,
        categoryID: String? = nil,
        iconName: String = "tag.fill",
        interval: DateInterval,
        periodTitle: String,
        budget: Decimal,
        canAddEntry: Bool = true
    ) {
        self.categoryName = categoryName
        self.categoryID = categoryID
        self.iconName = iconName
        self.interval = interval
        self.periodTitle = periodTitle
        self.budget = budget
        self.canAddEntry = canAddEntry
    }

    private var entries: [SpendEntry] {
        store.engine(around: interval.start)
            .entries(in: interval, forCategoryNamed: categoryName, categoryID: categoryID)
            .sorted { ($0.dayKey, $0.timestamp) > ($1.dayKey, $1.timestamp) }
    }

    private var spent: Decimal {
        entries.reduce(Decimal(0)) { $0 + $1.amount }
    }

    private var defaultEntryDate: Date {
        let today = Calendar.current.startOfDay(for: .now)
        return (today >= interval.start && today < interval.end) ? today : interval.start
    }

    var body: some View {
        List {
            summarySection
            entriesSection
        }
        .listStyle(.plain)
        .navigationTitle(categoryName)
        .toolbarTitleDisplayMode(.inline)
        .toolbar {
            if canAddEntry {
                ToolbarItem(placement: .primaryAction) {
                    Button("Common.Add", systemImage: "plus") {
                        showingAddSheet = true
                    }
                }
            }
        }
        .sheet(isPresented: $showingAddSheet) {
            SpendInputSheet(
                date: defaultEntryDate,
                categoryName: categoryName,
                categoryID: categoryID,
                scope: .day
            )
        }
        .undoDeleteBanner(snapshot: $deletedSnapshot) { snapshot in
            snapshot.restore(into: modelContext)
            store.invalidate()
        }
    }

    @ViewBuilder
    private var summarySection: some View {
        let count = entries.count
        if budget > 0 {
            Section {
                BudgetSummaryHeader(
                    used: spent,
                    budget: budget,
                    caption: String(localized: LocalizedStringResource("CategoryDetail.BudgetCaption", defaultValue: "of \(budget.currencyString) in \(periodTitle)", locale: locale)),
                    spendPalette: [SpendSlice(color: CategoryIconPalette.color(for: iconName), weight: max(spent.doubleValue, 1))]
                ) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(String(localized: LocalizedStringResource("CategoryDetail.EntryCount", defaultValue: "\(count) entries", locale: locale)))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        if count > 0 {
                            let average = spent / Decimal(count)
                            Text(String(localized: LocalizedStringResource("CategoryDetail.AverageEntry", defaultValue: "Avg \(average.currencyString) per entry", locale: locale)))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
        } else {
            Section {
                HStack(spacing: 14) {
                    RoundRectIcon(systemImage: iconName, color: CategoryIconPalette.color(for: iconName))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(spent.currencyString)
                            .font(.title.bold())
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        HStack(spacing: 8) {
                            Text(periodTitle)
                            Text(String(localized: LocalizedStringResource("CategoryDetail.EntryCount", defaultValue: "\(count) entries", locale: locale)))
                                .monospacedDigit()
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                .padding(.vertical, 8)
            }
        }
    }

    private var entriesSection: some View {
        Section("CategoryDetail.Section.Entries") {
            if entries.isEmpty {
                ContentUnavailableView("CategoryDetail.Empty", systemImage: iconName)
            } else {
                ForEach(entries) { entry in
                    NavigationLink {
                        SpendEntryEditorView(entry: entry)
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(entry.dayKey.formatted(.dateTime.month(.abbreviated).day().weekday(.abbreviated).locale(locale)))
                                        .font(.subheadline.weight(.medium))
                                    Text(entry.timestamp.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                if !entry.note.isEmpty {
                                    Text(entry.note)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 12)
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
}
