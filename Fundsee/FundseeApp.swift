import SwiftData
import SwiftUI

@main
struct FundseeApp: App {
    @State private var container: ModelContainer
    @State private var store: BudgetStore

    init() {
        let container = SharedModelContainer.current
        _container = State(initialValue: container)
        _store = State(initialValue: BudgetStore(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .environment(store)
        }
    }

    fileprivate static func makeContainer() -> ModelContainer {
        let schema = AppGroup.schema
        let configuration = ModelConfiguration(
            schema: schema,
            cloudKitDatabase: .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }
}

@MainActor
enum SharedModelContainer {
    static var current: ModelContainer = FundseeApp.makeContainer()
}

private struct RootView: View {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @AppStorage(AppAppearance.storageKey) private var appearanceRaw = AppAppearance.system.rawValue
    @AppStorage(AppLanguage.storageKey) private var languageRaw = AppLanguage.system.rawValue
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.locale) private var systemLocale

    private var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceRaw) ?? .system
    }

    private var language: AppLanguage {
        AppLanguage(rawValue: languageRaw) ?? .system
    }

    var body: some View {
        Group {
            if hasCompletedOnboarding {
                ContentView()
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(appearance.colorScheme)
        .environment(\.locale, language.locale ?? systemLocale)
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .standard, value: hasCompletedOnboarding)
    }
}
