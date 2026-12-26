import Foundation
import Testing
@testable import WearCost

@Suite("Open-Meteo forecasts")
struct OpenMeteoTests {
    private let json = Data("""
    {"current":{"time":"2026-12-26T06:45","interval":900,"temperature_2m":54.3,"weather_code":3,"is_day":0},
     "daily":{"time":["2026-12-26","2026-12-27","2026-12-28"],
              "weather_code":[61,0,null],
              "temperature_2m_max":[55.8,52.7,null],
              "temperature_2m_min":[43.2,42.3,null],
              "precipitation_probability_max":[100,null,null]}}
    """.utf8)

    @Test("Reads the current weather and drops days without values")
    func decode() throws {
        let forecast = try OpenMeteo.decode(json)

        #expect(forecast.temperatureFahrenheit == 54.3)
        #expect(forecast.condition.description == "Cloudy")
        #expect(forecast.days.map(\.isoDate) == ["2026-12-26", "2026-12-27"])
        #expect(forecast.days[0].condition.isRain)
        #expect(forecast.days[0].precipitationChance == 100)
        #expect(forecast.days[1].precipitationChance == 0)
    }

    @Test("Sends a rounded location, never the exact one")
    func rounding() {
        let url = OpenMeteo.url(latitude: 28.613939, longitude: -77.209021).absoluteString
        #expect(url.contains("latitude=28.6&"))
        #expect(url.contains("longitude=-77.2&"))
        #expect(!url.contains("28.61"))
    }

    @Test("Only wet codes count as rain", arguments: [
        (0, false), (3, false), (45, false), (53, true), (65, true), (75, false), (82, true), (86, false), (95, true)
    ])
    func rain(code: Int, isRain: Bool) {
        #expect(WeatherCondition(code: code, isDay: true).isRain == isRain)
    }

    @MainActor
    @Test("A dry morning with likely rain still dresses for rain")
    func rainExpected() throws {
        let report = DailyWeatherReport(forecast: try OpenMeteo.decode(json), place: "London")
        #expect(report.isRaining)
        #expect(report.isLive)
        #expect(report.highFahrenheit == 55.8)
        #expect(report.locationName == "London")
    }
}
