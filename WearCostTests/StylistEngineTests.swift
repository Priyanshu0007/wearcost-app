import Foundation
import Testing
@testable import WearCost

@MainActor
@Suite("Stylist picks")
struct StylistEngineTests {
    @Test("Weather beats price, whatever the size of the amounts")
    func shortsStayHomeInTheCold() throws {
        let store = try TestStore()
        let shorts = store.garment("Linen Shorts", category: .bottoms, price: 90_000)
        let chinos = store.garment("Chinos", category: .bottoms, price: 1_000, wornDaysAgo: Array(1...60))

        let pick = StylistEngine.shared.pickBestCandidate(
            from: [shorts, chinos], category: .bottoms, weather: .test(fahrenheit: 40)
        )
        #expect(pick?.name == "Chinos")
    }

    @Test("Unsuitable layers and accessories are left out")
    func noOvercoatInSummer() throws {
        let store = try TestStore()
        let coat = store.garment("Wool Overcoat", category: .outerwear)
        let beanie = store.garment("Merino Beanie", category: .accessories)

        #expect(StylistEngine.shared.pickBestCandidate(from: [coat], category: .outerwear, weather: .test(fahrenheit: 85)) == nil)
        #expect(StylistEngine.shared.pickBestCandidate(from: [beanie], category: .accessories, weather: .test(fahrenheit: 85)) == nil)
    }

    @Test("An outfit still gets a bottom when only an unsuitable one exists")
    func onlyShorts() throws {
        let store = try TestStore()
        let shorts = store.garment("Shorts", category: .bottoms)

        let pick = StylistEngine.shared.pickBestCandidate(from: [shorts], category: .bottoms, weather: .test(fahrenheit: 40))
        #expect(pick?.name == "Shorts")
    }

    @Test("An unworn piece wins over a well-worn one in the same weather")
    func favoursUnworn() throws {
        let store = try TestStore()
        let worn = store.garment("Blue Shirt", wornDaysAgo: Array(1...50))
        let unworn = store.garment("White Shirt")

        let pick = StylistEngine.shared.pickBestCandidate(from: [worn, unworn], category: .tops, weather: .test(fahrenheit: 65))
        #expect(pick?.name == "White Shirt")
    }
}
