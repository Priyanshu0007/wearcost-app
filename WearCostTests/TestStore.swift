import Foundation
import SwiftData
@testable import WearCost

/// An empty in-memory wardrobe. Keep it alive for the whole test: models stop working once it's gone.
@MainActor
struct TestStore {
    let container: ModelContainer
    var context: ModelContext { container.mainContext }

    init() throws {
        container = try ModelContainer(
            for: WearCostStore.schema,
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true, cloudKitDatabase: .none)]
        )
    }

    @discardableResult
    func garment(
        _ name: String = "Oxford Shirt",
        category: GarmentCategory = .tops,
        price: Double = 100,
        bought: Date = .daysAgo(100),
        wornDaysAgo: [Int] = []
    ) -> WardrobeItem {
        let item = WardrobeItem(name: name, category: category.rawValue, purchasePrice: price, datePurchased: bought)
        context.insert(item)
        for days in wornDaysAgo {
            context.insert(WearLog(loggedAt: .daysAgo(days), item: item))
        }
        try? context.save()
        return item
    }
}

extension Date {
    nonisolated static func daysAgo(_ days: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: -days, to: .now)!
    }
}

extension DailyWeatherReport {
    static func test(fahrenheit: Double, raining: Bool = false) -> DailyWeatherReport {
        var report = DailyWeatherReport.estimate(for: "Test")
        report.temperatureFahrenheit = fahrenheit
        report.isRaining = raining
        return report
    }
}
