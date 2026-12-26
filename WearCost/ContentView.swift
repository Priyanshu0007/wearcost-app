import SwiftUI
import SwiftData

struct ContentView: View {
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
    }
}

#Preview {
    let container = SampleData.createSampleContainer()
    return ContentView()
        .modelContainer(container)
}
