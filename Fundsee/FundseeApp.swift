import SwiftData
import SwiftUI

@main
struct FundseeApp: App {
    @AppStorage("iCloudSyncEnabled") private var iCloudSyncEnabled = true
    @AppStorage("hasCompletedOnboarding") private var hasCompletedOnboarding = false
    @State private var container: ModelContainer
    @State private var store: BudgetStore
    @State private var saveFailed = false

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
            .environment(\.saveFailed, $saveFailed)
            .saveFailedAlert(isPresented: $saveFailed)
            .onChange(of: iCloudSyncEnabled) { _, enabled in
                SharedModelContainer.current = Self.makeContainer(cloudSync: enabled)
                container = SharedModelContainer.current
                store = BudgetStore(context: container.mainContext)
            }
        }
    }

    fileprivate static func makeContainer(cloudSync: Bool) -> ModelContainer {
        #if DEBUG && ATELIER_SCREENSHOTS && targetEnvironment(simulator)
        return try! ScreenshotMode.makeContainer()
        #else
        let schema = AppGroup.schema
        let configuration = ModelConfiguration(
            schema: schema,
            groupContainer: .identifier(AppGroup.identifier),
            cloudKitDatabase: cloudSync ? .automatic : .none
        )
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            do {
                return try AppGroup.localContainer()
            } catch {
                fatalError("Could not create ModelContainer: \(error)")
            }
        }
        #endif
    }
}

@MainActor
enum SharedModelContainer {
    static var current: ModelContainer = FundseeApp.makeContainer(
        cloudSync: UserDefaults.standard.object(forKey: "iCloudSyncEnabled") as? Bool ?? true
    )
}
