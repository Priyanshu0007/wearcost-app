import Foundation
import SwiftData
import Testing
@testable import WearCost

@MainActor
@Suite("Care costs")
struct CareCostTests {
    @Test("Care raises the cost per wear and the wears needed to reach a goal")
    func raisesCost() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1, 2, 3, 4])
        #expect(item.wearsNeeded(forTargetCPW: 10) == 6)

        store.context.insert(CareExpense(kind: .repair, amount: 20, item: item))
        try store.context.save()

        #expect(item.careCost == 20)
        #expect(item.netCost == 120)
        #expect(item.costPerWear == 30)
        #expect(item.wearsNeeded(forTargetCPW: 10) == 8)
    }

    @Test("A sale comes off the price and care together")
    func careThenSale() throws {
        let store = try TestStore()
        let item = store.garment(price: 100, wornDaysAgo: [1])
        store.context.insert(CareExpense(amount: 20, item: item))
        try store.context.save()
        item.leaveWardrobe(.sold, on: .now, salePrice: 50)

        #expect(item.netCost == 70)
    }

    @Test("Deleting a garment deletes its care costs")
    func cascade() throws {
        let store = try TestStore()
        let item = store.garment()
        store.context.insert(CareExpense(amount: 20, item: item))
        try store.context.save()
        store.context.delete(item)
        try store.context.save()

        #expect(try store.context.fetchCount(FetchDescriptor<CareExpense>()) == 0)
    }
}
