import Foundation
import Testing
@testable import WearCost

@MainActor
@Suite("Purchase check")
struct PurchaseCheckTests {
    private func check(_ price: Double, _ frequency: WearFrequency) -> PurchaseCheck {
        PurchaseCheck(price: price, frequency: frequency, highCutoff: 2, moderateCutoff: 10)
    }

    @Test("The verdict follows the cost per wear after a year")
    func verdicts() {
        #expect(check(100, .weekly).verdict == .good)        // 1.92
        #expect(check(104, .weekly).verdict == .unsure)      // 2.00, on the cutoff
        #expect(check(520, .weekly).verdict == .unsure)      // 10.00, on the cutoff
        #expect(check(600, .weekly).verdict == .poor)        // 11.54
        #expect(check(100, .fewTimesAYear).verdict == .poor) // 25.00
    }

    @Test("Wears needed are rounded up, and never fewer than one")
    func wears() {
        #expect(check(101, .weekly).wears(toReach: 10) == 11)
        #expect(check(5, .weekly).wears(toReach: 10) == 1)
    }

    @Test("Durations read naturally", arguments: [
        (0.4, "within a month"), (1.2, "about a month"), (7.6, "about 8 months"), (25.0, "about 2 years")
    ])
    func durations(months: Double, text: String) {
        #expect(PurchaseCheck.durationText(months: months) == text)
    }

    @Test("The usual rate is a median that ignores pieces owned for less than a month")
    func usualRate() throws {
        let store = try TestStore()
        store.garment("New", bought: .daysAgo(3), wornDaysAgo: [0, 1, 2])
        #expect(PurchaseCheck.usualWearsPerYear(for: [store.garment("Newer", bought: .daysAgo(1))]) == nil)

        let items = [
            store.garment("Unworn", bought: .daysAgo(365)),
            store.garment("Monthly", bought: .daysAgo(365), wornDaysAgo: Array(1...12)),
            store.garment("Daily", bought: .daysAgo(365), wornDaysAgo: Array(1...365))
        ]
        let rate = try #require(PurchaseCheck.usualWearsPerYear(for: items))
        #expect(abs(rate - 12) < 0.1)
        #expect(WearFrequency.closest(toWearsPerYear: rate) == .monthly)
    }

    @Test("A rate of zero suggests the rarest option")
    func neverWorn() {
        #expect(WearFrequency.closest(toWearsPerYear: 0) == .fewTimesAYear)
        #expect(WearFrequency.closest(toWearsPerYear: 1000) == .daily)
    }
}
