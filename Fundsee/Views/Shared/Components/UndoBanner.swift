import SwiftData
import SwiftUI

struct DeletedSpendSnapshot: Identifiable, Equatable {
    let id: UUID
    let dayKey: Date
    let timestamp: Date
    let categoryName: String
    let categoryID: String
    let amount: Decimal
    let scope: SpendScope
    let note: String

    init(entry: SpendEntry) {
        self.id = UUID()
        self.dayKey = entry.dayKey
        self.timestamp = entry.timestamp
        self.categoryName = entry.categoryName
        self.categoryID = entry.categoryID
        self.amount = entry.amount
        self.scope = entry.scope
        self.note = entry.note
    }

    func restore(into context: ModelContext) {
        let restored = SpendEntry(
            dayKey: dayKey,
            categoryName: categoryName,
            categoryID: categoryID,
            amount: amount,
            scope: scope
        )
        restored.timestamp = timestamp
        restored.note = note
        context.insert(restored)
        try? context.save()
    }
}

struct UndoBannerOverlay: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme

    @Binding var deletedSnapshot: DeletedSpendSnapshot?
    var onUndo: (DeletedSpendSnapshot) -> Void

    @State private var undoCount = 0

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let snapshot = deletedSnapshot {
                    banner(for: snapshot)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 12)
                        .transition(
                            reduceMotion
                                ? .opacity
                                : .move(edge: .bottom).combined(with: .opacity)
                        )
                }
            }
            .animation(Animation.adaptive(.snappy, reduceMotion: reduceMotion), value: deletedSnapshot?.id)
            .task(id: deletedSnapshot?.id) {
                guard deletedSnapshot != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                    deletedSnapshot = nil
                }
            }
            .sensoryFeedback(.warning, trigger: deletedSnapshot?.id) { _, newValue in
                newValue != nil
            }
            .sensoryFeedback(.success, trigger: undoCount)
    }

    @ViewBuilder
    private func banner(for snapshot: DeletedSpendSnapshot) -> some View {
        let row = HStack(spacing: 10) {
            Image(systemName: "trash")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text("Undo.DeletedEntry")
                .font(.subheadline)
                .lineLimit(1)
            Text(snapshot.amount.currencyString)
                .font(.subheadline.weight(.semibold))
                .monospacedDigit()
            Spacer(minLength: 4)
            Button("Common.Undo") {
                guard let current = deletedSnapshot, current.id == snapshot.id else { return }
                withAnimation(Animation.adaptive(.standard, reduceMotion: reduceMotion)) {
                    deletedSnapshot = nil
                }
                undoCount += 1
                onUndo(current)
            }
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .controlSize(.small)
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .padding(.vertical, 8)

        if reduceTransparency {
            row
                .background(Color(.secondarySystemBackground), in: .capsule)
                .overlay(Capsule().strokeBorder(.separator, lineWidth: 0.5))
                .shadow(color: colorScheme == .light ? .black.opacity(0.12) : .clear, radius: 10, y: 4)
        } else {
            row
                .glassEffect(.regular, in: .capsule)
                .shadow(color: colorScheme == .light ? .black.opacity(0.12) : .clear, radius: 10, y: 4)
        }
    }
}

extension View {
    func undoDeleteBanner(
        snapshot: Binding<DeletedSpendSnapshot?>,
        onUndo: @escaping (DeletedSpendSnapshot) -> Void
    ) -> some View {
        modifier(UndoBannerOverlay(deletedSnapshot: snapshot, onUndo: onUndo))
    }
}
