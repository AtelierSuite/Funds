import PhotosUI
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    @State private var spendTarget: SpendTarget?
    @State private var showingQuickLog = false
    @State private var pickedTarget: SpendTarget?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var pendingScreenshot: IdentifiableImageData?
    @State private var navigation = AppNavigation.shared
    @Namespace private var cardZoom

    private var engine: BudgetEngine { store.engine(around: today) }

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private var todayEntries: [SpendEntry] {
        engine.entries(on: today).sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        NavigationStack {
            List {
                todaySummarySection
                categoriesSection
                extraBudgetsSection
                todayEntriesSection
            }
            .listStyle(.plain)
            .navigationTitle(Date.now.formatted(.dateTime.weekday(.wide).month().day()))
            .toolbarTitleDisplayMode(.inlineLarge)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        Label("Today.ScanReceipt", systemImage: "doc.text.viewfinder")
                    }
                    Button {
                        showingQuickLog = true
                    } label: {
                        Label("Today.Log", systemImage: "plus")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
            .sheet(item: $spendTarget) { target in
                SpendInputSheet(
                    date: today,
                    categoryName: target.name,
                    categoryID: target.categoryID,
                    scope: target.scope,
                    period: target.period
                )
                .navigationTransition(.zoom(sourceID: target.name, in: cardZoom))
            }
            .sheet(isPresented: $showingQuickLog, onDismiss: presentPickedTarget) {
                QuickLogPickerSheet { target in
                    pickedTarget = target
                    showingQuickLog = false
                }
            }
            .sheet(item: $pendingScreenshot) { item in
                AIScreenshotConfirmSheet(imageData: item.data)
            }
            .onChange(of: selectedPhoto) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    selectedPhoto = nil
                    if let data {
                        pendingScreenshot = IdentifiableImageData(data: data)
                    }
                }
            }
            .onChange(of: navigation.quickLog, initial: true) { _, request in
                guard let request else { return }
                navigation.quickLog = nil
                handle(request)
            }
        }
    }

    private func handle(_ request: QuickLogRequest) {
        let categories = engine.monthlyCategories
        if let id = request.categoryID,
           let category = categories.first(where: { $0.uuid == id }) ?? categories.first(where: { $0.name == id }) {
            showingQuickLog = false
            spendTarget = SpendTarget(name: category.name, categoryID: category.uuid)
        } else {
            spendTarget = nil
            showingQuickLog = true
        }
    }

    private func presentPickedTarget() {
        guard let pickedTarget else { return }
        self.pickedTarget = nil
        spendTarget = pickedTarget
    }

    private var todaySummarySection: some View {
        let total = engine.spent(on: today)
        let count = todayEntries.count
        return Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("Today.Summary.TotalSpent")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(total.currencyString)
                    .font(.system(size: 40, weight: .bold, design: .rounded))
                    .contentTransition(.numericText())
                Text(
                    count == 0
                        ? String(localized: "Today.Summary.NoSpend", defaultValue: "No spending today")
                        : String(localized: "Today.Summary.EntryCount", defaultValue: "\(count) entries")
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .background {
                RoundedRectangle(cornerRadius: 24)
                    .fill(.background.secondary)
                    .shadow(color: colorScheme == .light ? .black.opacity(0.07) : .clear, radius: 8, y: 3)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 12)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var categoriesSection: some View {
        let engine = self.engine
        let categories = engine.monthlyCategories
        return Section {
            if !categories.isEmpty {
                LazyVGrid(columns: CategoryGridCell.columns, spacing: CategoryGridCell.spacing) {
                    ForEach(categories) { category in
                        let used = engine.spent(on: today, category: category)
                        Button {
                            spendTarget = SpendTarget(name: category.name, categoryID: category.uuid)
                        } label: {
                            CategoryGridCell(category: CategorySnapshot(category, used: used), showBudget: false)
                        }
                        .buttonStyle(.plain)
                        .matchedTransitionSource(id: category.name, in: cardZoom)
                    }
                }
                .padding(.horizontal, 16)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
            } else {
                ContentUnavailableView(
                    "Today.NoTemplate.Title",
                    systemImage: "square.dashed"
                )
            }
        }
    }

    private var extraBudgetsSection: some View {
        Section {
            ExtraBudgetCards(engine: engine, date: today, namespace: cardZoom, spendTarget: $spendTarget, kinds: [.monthly])
                .padding(.horizontal, 16)
                .padding(.top, 10)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    @ViewBuilder
    private var todayEntriesSection: some View {
        if !todayEntries.isEmpty {
            Section("Today.Section.Entries") {
                ForEach(todayEntries) { entry in
                    NavigationLink {
                        SpendEntryEditorView(entry: entry)
                    } label: {
                        HStack(spacing: 12) {
                            let iconName = engine.categoryIconName(for: entry)
                            RoundRectIcon(systemImage: iconName, color: CategoryIconPalette.color(for: iconName))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(engine.categoryName(for: entry))
                                    .font(.subheadline.weight(.medium))
                                HStack(spacing: 6) {
                                    Text(entry.timestamp.formatted(date: .omitted, time: .shortened))
                                    if !entry.note.isEmpty {
                                        Text(entry.note)
                                            .lineLimit(1)
                                    }
                                }
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 12)
                            Text(entry.amount.currencyString)
                                .font(.system(.subheadline, design: .rounded, weight: .semibold))
                                .contentTransition(.numericText())
                        }
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Common.Delete", systemImage: "trash", role: .destructive) {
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
