import SwiftUI
import SwiftData

/// The single store behind the app and its App Intents.
@MainActor
enum WearCostStore {
    static let schema = Schema([
        WardrobeItem.self,
        WearLog.self,
        SavedOutfit.self,
        CareExpense.self,
        Trip.self
    ])

    static let container: ModelContainer = {
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
}

@main
struct MyApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .modelContainer(WearCostStore.container)
    }
}
