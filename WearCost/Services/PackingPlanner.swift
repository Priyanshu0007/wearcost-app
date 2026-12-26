import Foundation

/// The weather to pack for, averaged over a trip.
nonisolated struct TripWeather: Equatable {
    var highFahrenheit: Double
    var lowFahrenheit: Double
    var isRainy: Bool
    var isForecast: Bool

    /// Leans towards the day, when most outfits are worn.
    var typicalFahrenheit: Double { (highFahrenheit * 2 + lowFahrenheit) / 3 }

    static func days(from start: Date, to end: Date, calendar: Calendar = .current) -> [Date] {
        let first = calendar.startOfDay(for: start)
        let last = calendar.startOfDay(for: end)
        let count = calendar.dateComponents([.day], from: first, to: last).day ?? 0
        return (0...max(0, count)).compactMap { calendar.date(byAdding: .day, value: $0, to: first) }
    }

    /// Nil when no day of the trip is within reach of the forecast. A longer trip is judged by the days that are.
    init?(forecast: OpenMeteo.Forecast, from start: Date, to end: Date, calendar: Calendar = .current) {
        let dates = Set(Self.days(from: start, to: end, calendar: calendar).map { day in
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        })
        let days = forecast.days.filter { dates.contains($0.isoDate) }
        guard !days.isEmpty else { return nil }

        highFahrenheit = days.map(\.highFahrenheit).reduce(0, +) / Double(days.count)
        lowFahrenheit = days.map(\.lowFahrenheit).reduce(0, +) / Double(days.count)
        isRainy = days.contains { $0.precipitationChance >= DailyWeatherReport.rainyChancePercent }
        isForecast = true
    }

    init(highFahrenheit: Double, lowFahrenheit: Double, isRainy: Bool, isForecast: Bool) {
        self.highFahrenheit = highFahrenheit
        self.lowFahrenheit = lowFahrenheit
        self.isRainy = isRainy
        self.isForecast = isForecast
    }
}

extension TripWeather {
    /// Conditions the user expects, for trips no forecast reaches yet.
    @MainActor
    init(preset: WeatherPreset) {
        let report = preset.report ?? .estimate(for: "")
        self.init(
            highFahrenheit: report.highFahrenheit,
            lowFahrenheit: report.lowFahrenheit,
            isRainy: report.isRaining,
            isForecast: false
        )
    }

    /// "13° by day, 6° at night, rain likely"
    var summary: String {
        let range = "\(DailyWeatherReport.degrees(highFahrenheit)) by day, \(DailyWeatherReport.degrees(lowFahrenheit)) at night"
        return isRainy ? "\(range), rain likely" : range
    }

    var symbolName: String {
        if isRainy { return "cloud.rain.fill" }
        return report.temperatureBand.iconName
    }

    /// The shape the stylist scores garments with.
    var report: DailyWeatherReport {
        DailyWeatherReport(
            temperatureFahrenheit: typicalFahrenheit,
            conditionDescription: summary,
            symbolName: "",
            locationName: "",
            isRaining: isRainy,
            highFahrenheit: highFahrenheit,
            lowFahrenheit: lowFahrenheit,
            precipitationChancePercent: isRainy ? 100 : 0,
            isLive: isForecast,
            summaryAdvice: ""
        )
    }
}

/// Picks what to bring from the wardrobe, using the stylist's scoring.
@MainActor
enum PackingPlanner {
    /// How many pieces of a category to pack. Tops change daily for up to a week, then get washed; the rest is reworn.
    static func count(of category: GarmentCategory, days: Int, weather: TripWeather) -> Int {
        switch category {
        case .tops: min(days, 7)
        case .bottoms: min((days + 2) / 3, 4)
        case .footwear: days > 3 ? 2 : 1
        case .outerwear: weather.typicalFahrenheit < 68 || weather.isRainy ? (days > 7 ? 2 : 1) : 0
        case .accessories: days > 3 ? 2 : 1
        }
    }

    static func plan(from items: [WardrobeItem], days: Int, weather: TripWeather) -> [WardrobeItem] {
        GarmentCategory.allCases.flatMap { category -> [WardrobeItem] in
            let ranked = StylistEngine.shared.rankedCandidates(
                from: items.filter { $0.isInWardrobe && $0.garmentCategory == category },
                category: category,
                weather: weather.report
            )
            let suitable = ranked.filter { $0.score >= 0 }.map(\.item)
            let wanted = count(of: category, days: days, weather: weather)

            // Shorts in the cold beat no trousers at all, but a wrong coat or scarf is dead weight.
            let isEssential = category != .outerwear && category != .accessories
            if suitable.isEmpty, isEssential {
                return Array(ranked.map(\.item).prefix(min(1, wanted)))
            }
            return Array(suitable.prefix(wanted))
        }
    }
}
