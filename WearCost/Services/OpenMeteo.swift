import Foundation

/// Forecasts from Open-Meteo, which needs no account or key.
///
/// The free service is for non-commercial apps and asks for credit where its data is shown (`creditURL`). An app with
/// ads, subscriptions or a price needs a paid Open-Meteo plan, or WeatherKit.
nonisolated enum OpenMeteo {
    static let creditURL = URL(string: "https://open-meteo.com")!
    /// How many days ahead a forecast reaches, today included.
    static let forecastDays = 16

    struct Forecast: Equatable {
        var temperatureFahrenheit: Double
        var condition: WeatherCondition
        var days: [Day]
    }

    struct Day: Equatable {
        /// "2026-12-26" in the place's own time zone.
        var isoDate: String
        var condition: WeatherCondition
        var highFahrenheit: Double
        var lowFahrenheit: Double
        var precipitationChance: Int
    }

    static func forecast(latitude: Double, longitude: Double) async throws -> Forecast {
        var request = URLRequest(url: url(latitude: latitude, longitude: longitude))
        request.timeoutInterval = 15
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try decode(data)
    }

    /// Rounded to about 10 km: plenty for the weather, and it doesn't give away where someone lives.
    static func url(latitude: Double, longitude: Double) -> URL {
        func rounded(_ value: Double) -> String {
            String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
        }

        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: rounded(latitude)),
            URLQueryItem(name: "longitude", value: rounded(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code,is_day"),
            URLQueryItem(
                name: "daily",
                value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"
            ),
            URLQueryItem(name: "temperature_unit", value: "fahrenheit"),
            URLQueryItem(name: "timezone", value: "auto"),
            URLQueryItem(name: "forecast_days", value: String(forecastDays))
        ]
        return components.url!
    }

    static func decode(_ data: Data) throws -> Forecast {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let daily = response.daily

        // The furthest days can come back without values, so only complete days are kept.
        let days = daily.time.indices.compactMap { index -> Day? in
            guard let code = daily.weather_code[safe: index] ?? nil,
                  let high = daily.temperature_2m_max[safe: index] ?? nil,
                  let low = daily.temperature_2m_min[safe: index] ?? nil else { return nil }
            return Day(
                isoDate: daily.time[index],
                condition: WeatherCondition(code: code, isDay: true),
                highFahrenheit: high,
                lowFahrenheit: low,
                precipitationChance: (daily.precipitation_probability_max[safe: index] ?? nil) ?? 0
            )
        }

        return Forecast(
            temperatureFahrenheit: response.current.temperature_2m,
            condition: WeatherCondition(code: response.current.weather_code, isDay: response.current.is_day == 1),
            days: days
        )
    }

    /// Named as in the API.
    private struct Response: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let weather_code: Int
            let is_day: Int
        }

        struct Daily: Decodable {
            let time: [String]
            let weather_code: [Int?]
            let temperature_2m_max: [Double?]
            let temperature_2m_min: [Double?]
            let precipitation_probability_max: [Int?]
        }

        let current: Current
        let daily: Daily
    }
}

/// A WMO weather code in words, with its symbol.
nonisolated struct WeatherCondition: Equatable {
    var description: String
    var symbolName: String
    var isRain = false

    init(code: Int, isDay: Bool) {
        switch code {
        case 0:
            (description, symbolName) = (isDay ? "Sunny" : "Clear", isDay ? "sun.max.fill" : "moon.stars.fill")
        case 1, 2:
            (description, symbolName) = ("Partly cloudy", isDay ? "cloud.sun.fill" : "cloud.moon.fill")
        case 45, 48:
            (description, symbolName) = ("Foggy", "cloud.fog.fill")
        case 51...57:
            (description, symbolName, isRain) = ("Drizzle", "cloud.drizzle.fill", true)
        case 61...67, 80...82:
            let isHeavy = [65, 67, 82].contains(code)
            (description, symbolName, isRain) = (
                isHeavy ? "Heavy rain" : "Rain",
                isHeavy ? "cloud.heavyrain.fill" : "cloud.rain.fill",
                true
            )
        case 71...77, 85, 86:
            (description, symbolName) = ("Snow", "cloud.snow.fill")
        case 95...99:
            (description, symbolName, isRain) = ("Thunderstorms", "cloud.bolt.rain.fill", true)
        default:
            (description, symbolName) = ("Cloudy", "cloud.fill")
        }
    }
}

nonisolated extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
