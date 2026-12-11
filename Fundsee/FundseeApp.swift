import SwiftData
import SwiftUI

@main
struct FundseeApp: App {
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var container: ModelContainer
    @State private var store: BudgetStore

    init() {
        let container = SharedModelContainer.current
        _container = State(initialValue: container)
        _store = State(initialValue: BudgetStore(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if hasCompletedOnboarding {
                    ContentView()
                } else {
                    OnboardingView()
                }
            }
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
