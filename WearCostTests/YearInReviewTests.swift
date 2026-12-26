import Foundation
import SwiftData
import Testing
import UIKit
@testable import WearCost

@MainActor
@Suite("Year in review")
struct YearInReviewTests {
    private func date(_ year: Int, _ month: Int, _ day: Int, hour: Int = 12) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func wear(_ item: WardrobeItem, _ dates: Date..., in store: TestStore) throws {
        for date in dates { store.context.insert(WearLog(loggedAt: date, item: item)) }
        try store.context.save()
    }

    @Test("Counts only the year's wears, and each day once")
    func wears() throws {
        let store = try TestStore()
        let shirt = store.garment("Shirt")
        let jeans = store.garment("Jeans", category: .bottoms)
        store.garment("Unworn")
        try wear(shirt, date(2025, 12, 31, hour: 23), date(2026, 1, 1, hour: 0), date(2026, 3, 5), in: store)
        try wear(jeans, date(2026, 3, 5, hour: 9), date(2026, 3, 6), date(2026, 3, 7), in: store)

        let review = YearInReview(year: 2026, items: try store.context.fetch(FetchDescriptor<WardrobeItem>()))
        #expect(review.wears == 5)
        #expect(review.daysLogged == 4)
        #expect(review.pieces.map(\.item.name) == ["Jeans", "Shirt"])
        #expect(review.pieces.map(\.wears) == [3, 2])
        #expect(review.monthlyWears == [1, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0])
        #expect(review.busiestMonth == 3)
    }

    @Test("Measures the drop in cost per wear within the year")
    func drop() throws {
        let store = try TestStore()
        let coat = store.garment("Coat", category: .outerwear, price: 400)
        let socks = store.garment("Socks", category: .accessories, price: 10)
        try wear(coat, date(2025, 2, 1), date(2025, 2, 2), date(2026, 2, 1), date(2026, 2, 2), in: store)
        try wear(socks, date(2026, 2, 1), date(2026, 2, 2), date(2026, 2, 3), in: store)

        let drop = try #require(YearInReview(year: 2026, items: [coat, socks]).biggestDrop)
        #expect(drop.item.name == "Coat")
        #expect(drop.from == 200)
        #expect(drop.to == 100)
    }

    @Test("A first wear isn't a drop")
    func firstWear() throws {
        let store = try TestStore()
        let coat = store.garment("Coat", category: .outerwear, price: 400)
        try wear(coat, date(2026, 2, 1), in: store)
        #expect(YearInReview(year: 2026, items: [coat]).biggestDrop == nil)
    }

    @Test("Adds up what came in, went out and was spent")
    func money() throws {
        let store = try TestStore()
        let new = store.garment("New", price: 80, bought: date(2026, 4, 1))
        let old = store.garment("Old", price: 500, bought: date(2024, 4, 1))
        store.context.insert(CareExpense(amount: 15, date: date(2026, 5, 1), item: old))
        store.context.insert(CareExpense(amount: 99, date: date(2025, 5, 1), item: old))
        old.leaveWardrobe(.sold, on: date(2026, 6, 1), salePrice: 120)
        try store.context.save()

        let review = YearInReview(year: 2026, items: [new, old])
        #expect(review.newPieces.map(\.name) == ["New"])
        #expect(review.departedPieces.map(\.name) == ["Old"])
        #expect(review.spent == 95)
        #expect(review.recovered == 120)
    }

    @Test("January looks back on the year that just ended")
    func featuredYear() {
        #expect(YearInReview.featuredYear(from: [2027, 2026], now: date(2027, 1, 10)) == 2026)
        #expect(YearInReview.featuredYear(from: [2027, 2026], now: date(2027, 2, 1)) == 2027)
        #expect(YearInReview.featuredYear(from: [2027], now: date(2027, 1, 10)) == 2027)
        #expect(YearInReview.featuredYear(from: []) == nil)
    }

    @Test("The share card renders at 1080 by 1350 pixels")
    func shareCard() throws {
        let store = try TestStore()
        let shirt = store.garment("Shirt")
        try wear(shirt, date(2026, 3, 5), in: store)
        let image = try #require(YearShareCard(review: YearInReview(year: 2026, items: [shirt])).render())
        #expect(image.cgImage?.width == 1080)
        #expect(image.cgImage?.height == 1350)
    }
}
