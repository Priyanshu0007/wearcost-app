import Foundation
import SwiftData
import Testing
@testable import WearCost

@MainActor
@Suite("Packing")
struct PackingTests {
    private let mild = TripWeather(highFahrenheit: 70, lowFahrenheit: 58, isRainy: false, isForecast: false)
    private let cold = TripWeather(highFahrenheit: 38, lowFahrenheit: 28, isRainy: false, isForecast: false)
    private let hot = TripWeather(highFahrenheit: 92, lowFahrenheit: 78, isRainy: false, isForecast: false)

    private func forecast() -> OpenMeteo.Forecast {
        func day(_ date: String, high: Double, low: Double, chance: Int) -> OpenMeteo.Day {
            .init(isoDate: date, condition: .init(code: 3, isDay: true), highFahrenheit: high, lowFahrenheit: low, precipitationChance: chance)
        }
        return OpenMeteo.Forecast(
            temperatureFahrenheit: 50,
            condition: .init(code: 3, isDay: true),
            days: [
                day("2026-12-26", high: 60, low: 40, chance: 0),
                day("2026-12-27", high: 50, low: 40, chance: 80),
                day("2026-12-28", high: 40, low: 30, chance: 10)
            ]
        )
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: 2026, month: month, day: day, hour: 9))!
    }

    @Test("Trip weather averages only the days away")
    func averages() throws {
        let weather = try #require(TripWeather(forecast: forecast(), from: date(12, 27), to: date(12, 30)))
        #expect(weather.highFahrenheit == 45)
        #expect(weather.lowFahrenheit == 35)
        #expect(weather.isRainy)
        #expect(weather.isForecast)
    }

    @Test("No forecast for a trip out of reach")
    func outOfReach() {
        #expect(TripWeather(forecast: forecast(), from: date(6, 1), to: date(6, 5)) == nil)
    }

    @Test("A day trip is one day, and a weekend is two")
    func days() {
        #expect(TripWeather.days(from: date(12, 26), to: date(12, 26)).count == 1)
        #expect(TripWeather.days(from: date(12, 26), to: date(12, 27)).count == 2)
    }

    @Test("Amounts grow with the trip, then level off", arguments: [
        (days: 1, tops: 1, bottoms: 1, shoes: 1),
        (days: 4, tops: 4, bottoms: 2, shoes: 2),
        (days: 21, tops: 7, bottoms: 4, shoes: 2)
    ])
    func counts(days: Int, tops: Int, bottoms: Int, shoes: Int) {
        #expect(PackingPlanner.count(of: .tops, days: days, weather: mild) == tops)
        #expect(PackingPlanner.count(of: .bottoms, days: days, weather: mild) == bottoms)
        #expect(PackingPlanner.count(of: .footwear, days: days, weather: mild) == shoes)
    }

    @Test("Packs for the weather, from what's still owned")
    func plan() throws {
        let store = try TestStore()
        let sold = store.garment("Sold Shirt")
        sold.leaveWardrobe(.sold, on: .now, salePrice: 5)
        let items = [
            sold,
            store.garment("Oxford Shirt"),
            store.garment("Wool Sweater"),
            store.garment("Chinos", category: .bottoms),
            store.garment("Shorts", category: .bottoms),
            store.garment("Wool Overcoat", category: .outerwear),
            store.garment("Merino Beanie", category: .accessories)
        ]

        let winter = PackingPlanner.plan(from: items, days: 4, weather: cold).map(\.name)
        #expect(Set(winter) == ["Oxford Shirt", "Wool Sweater", "Chinos", "Wool Overcoat", "Merino Beanie"])

        let summer = PackingPlanner.plan(from: items, days: 4, weather: hot).map(\.name)
        #expect(Set(summer) == ["Oxford Shirt", "Chinos", "Shorts"])
    }

    @Test("Brings the only bottoms there are, even in the wrong weather")
    func onlyShorts() throws {
        let store = try TestStore()
        let items = [store.garment("Shorts", category: .bottoms)]
        #expect(PackingPlanner.plan(from: items, days: 2, weather: cold).map(\.name) == ["Shorts"])
    }

    @Test("Progress counts garments and extras, but not pieces sold since")
    func progress() throws {
        let store = try TestStore()
        let shirt = store.garment("Shirt")
        let coat = store.garment("Coat", category: .outerwear)
        let trip = Trip(destination: "Lisbon", startDate: .now, endDate: .now, weather: mild)
        store.context.insert(trip)
        trip.items = [shirt, coat]
        trip.packedItemIDs = [shirt.id, coat.id]
        trip.extras = [PackingExtra(name: "Charger")]
        try store.context.save()

        #expect(trip.packedCount == 2)
        #expect(trip.totalCount == 3)

        coat.leaveWardrobe(.donated, on: .now, salePrice: nil)
        #expect(trip.packedCount == 1)
        #expect(trip.totalCount == 2)
    }
}
