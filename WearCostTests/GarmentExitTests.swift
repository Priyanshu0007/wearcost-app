import Foundation
import SwiftData
import Testing
@testable import WearCost

@MainActor
@Suite("Sold and donated garments")
struct GarmentExitTests {
    @Test("A sale lowers the final cost per wear")
    func sold() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1, 2, 3, 4])
        item.leaveWardrobe(.sold, on: .now, salePrice: 40)

        #expect(item.netCost == 60)
        #expect(item.costPerWear == 15)
    }

    @Test("Selling at a profit never makes a wear cost less than nothing")
    func profit() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1])
        item.leaveWardrobe(.sold, on: .now, salePrice: 150)

        #expect(item.costPerWear == 0)
    }

    @Test("A donation ignores a price typed before switching to Donated")
    func donated() throws {
        let store = try TestStore()
        let item = store.garment(price: 100)
        item.leaveWardrobe(.donated, on: .now, salePrice: 40)

        #expect(item.salePrice == nil)
        #expect(item.costPerWear == 100)
    }

    @Test("Past garments leave the wardrobe query and come back when returned")
    func filters() throws {
        let store = try TestStore()
        store.garment("Shirt")
        let coat = store.garment("Coat", category: .outerwear)
        coat.leaveWardrobe(.sold, on: .now, salePrice: 10)
        try store.context.save()

        func names(_ predicate: Predicate<WardrobeItem>) throws -> [String] {
            try store.context.fetch(FetchDescriptor(predicate: predicate)).map(\.name)
        }
        #expect(try names(WardrobeItem.inWardrobe) == ["Shirt"])
        #expect(try names(WardrobeItem.pastGarments) == ["Coat"])

        coat.returnToWardrobe()
        try store.context.save()
        #expect(try names(WardrobeItem.pastGarments).isEmpty)
        #expect(coat.netCost == 100)
    }

    @Test("Logging a saved outfit skips pieces that were sold")
    func outfitSkipsSold() throws {
        let store = try TestStore()
        let shirt = store.garment("Shirt")
        let boots = store.garment("Boots", category: .footwear)
        let outfit = SavedOutfit(name: "Work", items: [shirt, boots])
        store.context.insert(outfit)
        boots.leaveWardrobe(.sold, on: .now, salePrice: 10)

        #expect(outfit.logWear(in: store.context) == 1)
        #expect(shirt.totalWears == 1)
        #expect(boots.totalWears == 0)
    }
}
