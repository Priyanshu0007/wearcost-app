import Foundation
import SwiftData
import Testing
@testable import WearCost

@MainActor
@Suite("Cost per wear")
struct CostPerWearTests {
    @Test("An unworn garment costs its full price and gains nothing from the next wear")
    func unworn() throws {
        let store = try TestStore()
        let item = store.garment(price: 80)

        #expect(item.totalWears == 0)
        #expect(item.costPerWear == 80)
        #expect(item.nextCostPerWear == 80)
        #expect(item.cpwDropNextWear == 0)
    }

    @Test("Each wear divides the price further")
    func worn() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1, 2, 3, 4])

        #expect(item.totalWears == 4)
        #expect(item.costPerWear == 25)
        #expect(item.nextCostPerWear == 20)
        #expect(item.cpwDropNextWear == 5)
    }

    @Test("Deleting a wear raises the cost again")
    func deletedWear() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1, 2])
        store.context.delete(try #require(item.wearLogs?.first))
        try store.context.save()

        #expect(item.costPerWear == 100)
    }

    @Test("Wears needed counts from what's already logged", arguments: [
        (target: 10.0, needed: 8),
        (target: 50.0, needed: 0),
        (target: 30.0, needed: 2),
        (target: 0.0, needed: 0)
    ])
    func wearsNeeded(target: Double, needed: Int) throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1, 2])

        #expect(item.wearsNeeded(forTargetCPW: target) == needed)
    }

    @Test("The next goal is the closest one below today's cost")
    func milestone() throws {
        let store = try TestStore()
        let moderate = ThresholdManager.shared.moderateThreshold
        let item = store.garment(price: moderate * 4, wornDaysAgo: [1])
        let milestone = try #require(item.nextMilestone)

        #expect(milestone.targetCPW == moderate)
        #expect(milestone.wearsNeeded == 3)
        #expect(milestone.progress == 0.25)
    }

    @Test("Deleting a garment deletes its wears but keeps its outfits")
    func deleteGarment() throws {
        let store = try TestStore()
        let shirt = store.garment(wornDaysAgo: [1, 2])
        let boots = store.garment("Boots", category: .footwear, wornDaysAgo: [1])
        store.context.insert(SavedOutfit(name: "Work", items: [shirt, boots]))
        try store.context.save()

        store.context.delete(shirt)
        try store.context.save()

        #expect(try store.context.fetchCount(FetchDescriptor<WearLog>()) == 1)
        let outfit = try #require(try store.context.fetch(FetchDescriptor<SavedOutfit>()).first)
        #expect(outfit.items?.map(\.name) == ["Boots"])
    }
}

@MainActor
@Suite("Tiers")
struct TierTests {
    @Test("Cutoffs: below high is high, up to and including moderate is moderate")
    func boundaries() {
        let thresholds = ThresholdManager.shared
        #expect(thresholds.tier(for: thresholds.highThreshold - 0.01) == .high)
        #expect(thresholds.tier(for: thresholds.highThreshold) == .moderate)
        #expect(thresholds.tier(for: thresholds.moderateThreshold) == .moderate)
        #expect(thresholds.tier(for: thresholds.moderateThreshold + 0.01) == .low)
    }

    @Test("Every currency's recommended cutoffs are in order", arguments: ["USD", "INR", "JPY", "KRW", "IDR", "HUF", "THB", "SEK", "XYZ"])
    func recommendedDefaults(code: String) {
        let defaults = ThresholdManager.recommendedDefaults(for: code)
        #expect(defaults.high > 0)
        #expect(defaults.moderate > defaults.high)
    }
}

@MainActor
@Suite("Typed prices")
struct PriceInputTests {
    @Test("Whole and decimal amounts", arguments: [("120", 120.0), ("0", 0.0), (" 45 ", 45.0), ("19.5", 19.5)])
    func valid(text: String, value: Double) {
        #expect(PriceInput.parse(text) == value)
    }

    @Test("Rejects anything that isn't a price", arguments: ["", "   ", "abc", "-5"])
    func invalid(text: String) {
        #expect(PriceInput.parse(text) == nil)
    }
}
