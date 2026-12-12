import PhotosUI
import SwiftData
import SwiftUI

struct TodayView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @Environment(\.modelContext) private var modelContext
    @Environment(BudgetStore.self) private var store

    @State private var spendTarget: SpendTarget?
    @State private var showingQuickLog = false
    @State private var showingAddCategory = false
    @State private var pickedTarget: SpendTarget?
    @State private var selectedPhoto: PhotosPickerItem?
    @State private var pendingScreenshot: IdentifiableImageData?
    @State private var deletedSnapshot: DeletedSpendSnapshot?
    @State private var actionTapCount = 0
    @State private var hasAIAPIKey = KeychainStore.hasAPIKey
    @State private var showingAISetup = false
    @State private var navigation = AppNavigation.shared
    @Namespace private var cardZoom

    @ScaledMetric(relativeTo: .largeTitle) private var summaryAmountSize: CGFloat = 38

    private var engine: BudgetEngine { store.engine(around: today) }

    private var today: Date { Calendar.current.startOfDay(for: .now) }

    private var todayEntries: [SpendEntry] {
        engine.entries(on: today).sorted { $0.timestamp > $1.timestamp }
    }

    var body: some View {
        NavigationStack {
            List {
                todaySummarySection
                quickActionsSection
                categoriesSection
                extraBudgetsSection
                todayEntriesSection
            }
            .listStyle(.plain)
            .navigationTitle(Date.now.formatted(.dateTime.weekday(.wide).month().day().locale(locale)))
            .toolbarTitleDisplayMode(.inlineLarge)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: actionTapCount)
            .undoDeleteBanner(snapshot: $deletedSnapshot) { snapshot in
                snapshot.restore(into: modelContext)
                store.invalidate()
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
            .sheet(isPresented: $showingAddCategory) {
                AddCategorySheet()
            }
            .sheet(item: $pendingScreenshot) { item in
                AIScreenshotConfirmSheet(imageData: item.data)
            }
            .sheet(isPresented: $showingAISetup) {
                NavigationStack {
                    AISettingsView(onSaved: {
                        hasAIAPIKey = KeychainStore.hasAPIKey
                        showingAISetup = false
                    })
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .cancel) { showingAISetup = false }
                        }
                    }
                }
            }
            .onAppear {
                hasAIAPIKey = KeychainStore.hasAPIKey
            }
            .onChange(of: showingAISetup) { _, isPresented in
                if !isPresented {
                    hasAIAPIKey = KeychainStore.hasAPIKey
                }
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
        let engine = self.engine
        let todayTotal = engine.spent(on: today)
        let count = todayEntries.count
        let month = engine.monthInterval(containing: today)
        let monthBudget = engine.monthBudget(containing: today)
        let monthSpent = engine.spent(in: month)
        let monthRemaining = monthBudget - monthSpent
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 14))

        return Section {
            layout {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Today.Summary.TotalSpent")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(todayTotal.currencyString)
                        .font(.system(size: summaryAmountSize, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Group {
                        if count == 0 {
                            Text("Today.Summary.NoSpend")
                        } else {
                            Text(String(localized: LocalizedStringResource("Today.Summary.EntryCount", defaultValue: "\(count) entries", locale: locale)))
                        }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if monthBudget > 0 {
                    HStack(spacing: 10) {
                        BudgetRingView(
                            used: monthSpent,
                            budget: monthBudget,
                            centerCaption: "",
                            spendPalette: engine.spendPalette(in: month),
                            showsLabel: false
                        )
                        .frame(width: 58, height: 58)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(
                                monthRemaining >= 0
                                    ? LocalizedStringKey("Today.MonthRemaining")
                                    : LocalizedStringKey("Today.MonthOver")
                            )
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            Text(abs(monthRemaining).compactCurrencyString)
                                .font(.subheadline.bold())
                                .monospacedDigit()
                                .foregroundStyle(monthRemaining < 0 ? Color.red : .primary)
                                .contentTransition(.numericText())
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                        }
                    }
                }
            }
            .padding(20)
            .background {
                RoundedRectangle(cornerRadius: 24)
                    .fill(
                        colorScheme == .dark
                            ? AnyShapeStyle(Color(uiColor: .secondarySystemGroupedBackground))
                            : AnyShapeStyle(.background.secondary)
                    )
                    .shadow(color: colorScheme == .light ? .black.opacity(0.07) : .clear, radius: 8, y: 3)
            }
            .overlay {
                if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: 24)
                        .strokeBorder(Color.white.opacity(0.08), lineWidth: 1)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private var quickActionsSection: some View {
        Section {
            HStack(spacing: 10) {
                if hasAIAPIKey {
                    PhotosPicker(selection: $selectedPhoto, matching: .images) {
                        quickActionCard(
                            systemImage: "doc.text.viewfinder",
                            title: "Today.Action.ScanReceipt",
                            subtitle: "Today.Action.ScanReceipt.Subtitle",
                            tint: .indigo
                        )
                    }
                    .buttonStyle(TactileCardButtonStyle())
                } else {
                    Button {
                        actionTapCount += 1
                        showingAISetup = true
                    } label: {
                        quickActionCard(
                            systemImage: "doc.text.viewfinder",
                            title: "Today.Action.ScanReceipt",
                            subtitle: "Today.Action.ScanReceipt.SetupSubtitle",
                            tint: .indigo
                        )
                    }
                    .buttonStyle(TactileCardButtonStyle())
                }

                Button {
                    actionTapCount += 1
                    showingAddCategory = true
                } label: {
                    quickActionCard(
                        systemImage: "folder.badge.plus",
                        title: "Today.Action.AddCategory",
                        subtitle: "Today.Action.AddCategory.Subtitle",
                        tint: .accentColor
                    )
                }
                .buttonStyle(TactileCardButtonStyle())
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 12)
        }
        .listRowBackground(Color.clear)
        .listRowInsets(EdgeInsets())
        .listRowSeparator(.hidden)
    }

    private func quickActionCard(
        systemImage: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        tint: Color
    ) -> some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 11)
                    .fill(tint.opacity(colorScheme == .dark ? 0.20 : 0.18))
                Image(systemName: systemImage)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(colorScheme == .dark ? tint : tint.mix(with: .black, by: 0.35))
            }
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 68, alignment: .leading)
        .background {
            if colorScheme == .dark {
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color(uiColor: .secondarySystemGroupedBackground))
                    RoundedRectangle(cornerRadius: 22)
                        .fill(
                            RadialGradient(
                                colors: [tint.opacity(0.10), .clear],
                                center: .topLeading,
                                startRadius: 0,
                                endRadius: 110
                            )
                        )
                    RoundedRectangle(cornerRadius: 22)
                        .strokeBorder(tint.opacity(0.28), lineWidth: 1)
                }
            } else {
                RoundedRectangle(cornerRadius: 22)
                    .fill(tint.opacity(0.12))
                    .shadow(color: tint.opacity(0.16), radius: 6, y: 3)
            }
        }
        .contentShape(.rect(cornerRadius: 22))
    }

    private var categoriesSection: some View {
        let engine = self.engine
        let categories = engine.monthlyCategories
        let month = engine.monthInterval(containing: today)
        let columns = dynamicTypeSize.isAccessibilitySize
            ? Array(repeating: GridItem(.flexible(), spacing: CategoryGridCell.spacing), count: 2)
            : CategoryGridCell.columns

        return Section {
            if !categories.isEmpty {
                LazyVGrid(columns: columns, spacing: CategoryGridCell.spacing) {
                    ForEach(categories) { category in
                        let monthUsed = engine.entries(in: month, forCategoryNamed: category.name, categoryID: category.uuid)
                            .reduce(Decimal(0)) { $0 + $1.amount }
                        let monthlyBudget = engine.monthlyCategoryBudget(for: category)
                        Button {
                            spendTarget = SpendTarget(name: category.name, categoryID: category.uuid)
                        } label: {
                            CategoryGridCell(
                                category: CategorySnapshot(category, used: monthUsed, budget: monthlyBudget),
                                showBudget: monthlyBudget > 0
                            )
                        }
                        .buttonStyle(TactileCardButtonStyle())
                        .matchedTransitionSource(id: category.name, in: cardZoom)
                    }
                }
                .padding(.horizontal, 16)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
            } else {
                ContentUnavailableView(
                    "Today.NoCategories.Title",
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
        let month = engine.monthInterval(containing: today)
        if !todayEntries.isEmpty {
            Section("Today.Section.Entries") {
                ForEach(todayEntries) { entry in
                    entryRow(entry, showsDate: false)
                }
            }
        } else {
            let recent = Array(
                engine.entries(in: month)
                    .filter { $0.scope == .day }
                    .sorted { $0.timestamp > $1.timestamp }
                    .prefix(5)
            )
            if !recent.isEmpty {
                Section("Today.Section.Recent") {
                    ForEach(recent) { entry in
                        entryRow(entry, showsDate: true)
                    }
                }
            }
        }
    }

    private func entryRow(_ entry: SpendEntry, showsDate: Bool) -> some View {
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
                        if showsDate {
                            Text(entry.dayKey.formatted(.dateTime.month(.abbreviated).day().locale(locale)))
                        }
                        Text(entry.timestamp.formatted(Date.FormatStyle(date: .omitted, time: .shortened).locale(locale)))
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
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
        }
        .swipeActions(edge: .trailing) {
            Button("Common.Delete", systemImage: "trash", role: .destructive) {
                withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                    deletedSnapshot = DeletedSpendSnapshot(entry: entry)
                    modelContext.delete(entry)
                    try? modelContext.save()
                    store.invalidate()
                }
            }
        }
    }
}
