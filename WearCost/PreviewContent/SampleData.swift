import Foundation
import SwiftData

@MainActor
struct SampleData {
    static func createSampleContainer() -> ModelContainer {
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        do {
            let container = try ModelContainer(for: WearCostStore.schema, configurations: [configuration])
            insertSampleItems(into: container.mainContext)
            return container
        } catch {
            fatalError("Failed to create sample ModelContainer: \(error)")
        }
    }

    static func insertSampleItems(into context: ModelContext) {
        let itemsData: [(name: String, category: GarmentCategory, price: Double, wears: Int, daysAgo: Int, lastWorn: Int)] = [
            ("Raw Denim Jacket", .outerwear, 180.0, 45, 120, 0),
            ("White Oxford Shirt", .tops, 65.0, 38, 90, 0),
            ("Slim Chino Pants", .bottoms, 85.0, 52, 160, 0),
            ("Leather Chelsea Boots", .footwear, 220.0, 115, 300, 0),
            ("Cashmere Knit Sweater", .tops, 150.0, 12, 60, 0),
            ("Running Sneakers", .footwear, 130.0, 70, 150, 0),
            ("Wool Overcoat", .outerwear, 320.0, 18, 200, 75),
            ("Canvas Tote Bag", .accessories, 35.0, 60, 100, 0),
            ("Merino Beanie", .accessories, 40.0, 22, 80, 0),
            ("Linen Summer Shorts", .bottoms, 55.0, 8, 140, 95)
        ]

        // Prices are authored in dollars; scale them so tiers look sensible in any currency.
        let currencyCode = CurrencyManager.shared.selectedCurrencyCode
        let priceScale = ThresholdManager.recommendedDefaults(for: currencyCode).high
            / ThresholdManager.recommendedDefaults(for: "USD").high

        let calendar = Calendar.current
        let now = Date()
        var insertedItems: [WardrobeItem] = []

        for itemInfo in itemsData {
            let purchaseDate = calendar.date(byAdding: .day, value: -itemInfo.daysAgo, to: now) ?? now
            let item = WardrobeItem(
                name: itemInfo.name,
                category: itemInfo.category.rawValue,
                purchasePrice: itemInfo.price * priceScale,
                datePurchased: purchaseDate
            )
            context.insert(item)
            insertedItems.append(item)

            if itemInfo.wears > 0 {
                let interval = max(1, (itemInfo.daysAgo - itemInfo.lastWorn) / itemInfo.wears)
                for i in 0..<itemInfo.wears {
                    let wearDate = calendar.date(byAdding: .day, value: -(itemInfo.lastWorn + i * interval), to: now) ?? now
                    let log = WearLog(loggedAt: wearDate, item: item)
                    context.insert(log)
                }
            }
        }

        let care: [(garment: String, kind: CareKind, amount: Double, note: String?, daysAgo: Int)] = [
            ("Leather Chelsea Boots", .repair, 45.0, "New soles", 70),
            ("Wool Overcoat", .cleaning, 18.0, nil, 30)
        ]
        for entry in care {
            context.insert(CareExpense(
                kind: entry.kind,
                amount: entry.amount * priceScale,
                date: calendar.date(byAdding: .day, value: -entry.daysAgo, to: now) ?? now,
                note: entry.note,
                item: insertedItems.first { $0.name == entry.garment }
            ))
        }

        // Create initial Lookbook combos
        if let oxford = insertedItems.first(where: { $0.name == "White Oxford Shirt" }),
           let chinos = insertedItems.first(where: { $0.name == "Slim Chino Pants" }),
           let boots = insertedItems.first(where: { $0.name == "Leather Chelsea Boots" }) {
            let officeOutfit = SavedOutfit(
                name: "Office Formal",
                occasion: "Work",
                createdAt: calendar.date(byAdding: .day, value: -30, to: now) ?? now,
                lastWorn: calendar.date(byAdding: .day, value: -2, to: now),
                notes: "Sharp, clean pairing for boardroom and weekly sprint demos.",
                items: [oxford, chinos, boots]
            )
            context.insert(officeOutfit)
        }

        if let denim = insertedItems.first(where: { $0.name == "Raw Denim Jacket" }),
           let oxford = insertedItems.first(where: { $0.name == "White Oxford Shirt" }),
           let chinos = insertedItems.first(where: { $0.name == "Slim Chino Pants" }),
           let sneakers = insertedItems.first(where: { $0.name == "Running Sneakers" }),
           let tote = insertedItems.first(where: { $0.name == "Canvas Tote Bag" }) {
            let casualOutfit = SavedOutfit(
                name: "Weekend Casual",
                occasion: "Casual",
                createdAt: calendar.date(byAdding: .day, value: -20, to: now) ?? now,
                lastWorn: calendar.date(byAdding: .day, value: -5, to: now),
                notes: "Effortless weekend uniform for coffee runs and casual strolls.",
                items: [denim, oxford, chinos, sneakers, tote]
            )
            context.insert(casualOutfit)
        }

        if let coat = insertedItems.first(where: { $0.name == "Wool Overcoat" }),
           let cashmere = insertedItems.first(where: { $0.name == "Cashmere Knit Sweater" }),
           let chinos = insertedItems.first(where: { $0.name == "Slim Chino Pants" }),
           let boots = insertedItems.first(where: { $0.name == "Leather Chelsea Boots" }),
           let beanie = insertedItems.first(where: { $0.name == "Merino Beanie" }) {
            let chillyOutfit = SavedOutfit(
                name: "Chilly Commute",
                occasion: "Cold Weather",
                createdAt: calendar.date(byAdding: .day, value: -15, to: now) ?? now,
                lastWorn: calendar.date(byAdding: .day, value: -10, to: now),
                notes: "Layered warmth maximizing high-investment outerwear ROI.",
                items: [coat, cashmere, chinos, boots, beanie]
            )
            context.insert(chillyOutfit)
        }

        try? context.save()
    }
}
