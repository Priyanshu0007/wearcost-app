import Foundation
import SwiftData

/// A trip and what to pack for it.
@Model
final class Trip {
    @Attribute(.unique) var id: UUID
    var destination: String
    var startDate: Date
    var endDate: Date
    var createdAt: Date

    /// Missing when the destination was typed without picking a place, which rules out a forecast.
    var latitude: Double?
    var longitude: Double?

    var highFahrenheit: Double
    var lowFahrenheit: Double
    var isRainy: Bool
    /// Whether the numbers above come from a forecast. Otherwise they're the conditions the user expects.
    var isForecast: Bool
    /// False once the user picks conditions over an available forecast, so it isn't replaced behind their back.
    var followsForecast: Bool

    @Relationship(deleteRule: .nullify, inverse: \WardrobeItem.trips)
    var items: [WardrobeItem]? = []
    var packedItemIDs: [UUID] = []
    var extras: [PackingExtra] = []

    init(
        id: UUID = UUID(),
        destination: String,
        startDate: Date,
        endDate: Date,
        createdAt: Date = Date(),
        latitude: Double? = nil,
        longitude: Double? = nil,
        weather: TripWeather,
        followsForecast: Bool = true
    ) {
        self.id = id
        self.destination = destination
        self.startDate = startDate
        self.endDate = endDate
        self.createdAt = createdAt
        self.latitude = latitude
        self.longitude = longitude
        self.highFahrenheit = weather.highFahrenheit
        self.lowFahrenheit = weather.lowFahrenheit
        self.isRainy = weather.isRainy
        self.isForecast = weather.isForecast
        self.followsForecast = followsForecast
    }

    var weather: TripWeather {
        get {
            TripWeather(
                highFahrenheit: highFahrenheit,
                lowFahrenheit: lowFahrenheit,
                isRainy: isRainy,
                isForecast: isForecast
            )
        }
        set {
            highFahrenheit = newValue.highFahrenheit
            lowFahrenheit = newValue.lowFahrenheit
            isRainy = newValue.isRainy
            isForecast = newValue.isForecast
        }
    }

    var dayCount: Int { TripWeather.days(from: startDate, to: endDate).count }

    var isOver: Bool { endDate < Calendar.current.startOfDay(for: .now) }

    /// Pieces sold or donated after planning drop off the list.
    var garments: [WardrobeItem] { (items ?? []).filter(\.isInWardrobe) }

    var packedCount: Int {
        garments.filter { packedItemIDs.contains($0.id) }.count + extras.filter(\.isPacked).count
    }

    var totalCount: Int { garments.count + extras.count }
}

/// Something to bring that isn't in the wardrobe, such as a charger.
nonisolated struct PackingExtra: Codable, Identifiable, Equatable, Hashable, Sendable {
    var id = UUID()
    var name: String
    var isPacked = false
}
