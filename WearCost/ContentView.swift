import SwiftUI
import SwiftData

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab: Int = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            WardrobeGridView()
                .tabItem {
                    Label("Wardrobe", systemImage: "hanger")
                }
                .tag(0)

            WearCalendarView()
                .tabItem {
                    Label("Calendar", systemImage: "calendar")
                }
                .tag(1)

            DailyStylistView()
                .tabItem {
                    Label("Stylist", systemImage: "sparkles")
                }
                .tag(2)

            AnalyticsView()
                .tabItem {
                    Label("Analytics", systemImage: "chart.xyaxis.line")
                }
                .tag(3)

            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape")
                }
                .tag(4)
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .background else { return }
            let items = (try? modelContext.fetch(FetchDescriptor(predicate: WardrobeItem.inWardrobe))) ?? []
            NotificationManager.shared.refreshForgottenReminders(for: items)
        }
    }
}

#Preview {
    let container = SampleData.createSampleContainer()
    return ContentView()
        .modelContainer(container)
}
