import Foundation
import CoreLocation
import MapKit
import SwiftUI
import Combine

public enum TemperatureBand: String, CaseIterable, Identifiable {
    case freezing = "Freezing"
    case cold = "Cold"
    case mild = "Mild"
    case warm = "Warm"
    case hot = "Hot"

    public var id: String { rawValue }

    public var color: Color {
        switch self {
        case .freezing: return .cyan
        case .cold: return .blue
        case .mild: return .teal
        case .warm: return .orange
        case .hot: return .red
        }
    }

    public var iconName: String {
        switch self {
        case .freezing: return "snowflake"
        case .cold: return "thermometer.snowflake"
        case .mild: return "cloud.sun.fill"
        case .warm: return "sun.max.fill"
        case .hot: return "flame.fill"
        }
    }
}

public enum WeatherPreset: String, CaseIterable, Identifiable {
    case live = "My Location"
    case mildSpring = "Mild"
    case chillyRain = "Rainy"
    case coldWinter = "Cold"
    case warmSunny = "Warm"
    case hotSummer = "Hot"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .live: return "location.fill"
        case .mildSpring: return "cloud.sun.fill"
        case .chillyRain: return "cloud.rain.fill"
        case .coldWinter: return "snowflake"
        case .warmSunny: return "sun.max.fill"
        case .hotSummer: return "thermometer.sun.fill"
        }
    }
}

extension WeatherPreset {
    /// Typical numbers for the scenario; nil for the live forecast.
    var report: DailyWeatherReport? {
        switch self {
        case .live:
            return nil
        case .mildSpring:
            return DailyWeatherReport(
                temperatureFahrenheit: 64.0,
                conditionDescription: "Mild and breezy",
                symbolName: "cloud.sun.fill",
                locationName: rawValue,
                isRaining: false,
                highFahrenheit: 68.0,
                lowFahrenheit: 52.0,
                precipitationChancePercent: 15,
                isLive: false,
                summaryAdvice: "Pleasantly mild. Ideal weather for shirts, lightweight outerwear, or sweaters."
            )
        case .chillyRain:
            return DailyWeatherReport(
                temperatureFahrenheit: 48.0,
                conditionDescription: "Chilly rain showers",
                symbolName: "cloud.rain.fill",
                locationName: rawValue,
                isRaining: true,
                highFahrenheit: 50.0,
                lowFahrenheit: 42.0,
                precipitationChancePercent: 85,
                isLive: false,
                summaryAdvice: "Wet and chilly. Prioritize water-resistant outerwear, boots, and warm layers."
            )
        case .coldWinter:
            return DailyWeatherReport(
                temperatureFahrenheit: 34.0,
                conditionDescription: "Freezing, overcast",
                symbolName: "snowflake",
                locationName: rawValue,
                isRaining: false,
                highFahrenheit: 38.0,
                lowFahrenheit: 28.0,
                precipitationChancePercent: 40,
                isLive: false,
                summaryAdvice: "Cold winter air. Time to wear heavy wool coats, beanies, and warm boots."
            )
        case .warmSunny:
            return DailyWeatherReport(
                temperatureFahrenheit: 76.0,
                conditionDescription: "Clear and sunny",
                symbolName: "sun.max.fill",
                locationName: rawValue,
                isRaining: false,
                highFahrenheit: 80.0,
                lowFahrenheit: 66.0,
                precipitationChancePercent: 0,
                isLive: false,
                summaryAdvice: "Warm and bright. Perfect for short sleeves, lightweight chinos, and sunglasses."
            )
        case .hotSummer:
            return DailyWeatherReport(
                temperatureFahrenheit: 88.0,
                conditionDescription: "Hot and clear",
                symbolName: "thermometer.sun.fill",
                locationName: rawValue,
                isRaining: false,
                highFahrenheit: 92.0,
                lowFahrenheit: 78.0,
                precipitationChancePercent: 5,
                isLive: false,
                summaryAdvice: "Hot summer temperatures. Prioritize breathable shorts, tees, linen garments, and sunglasses."
            )
        }
    }
}

public struct DailyWeatherReport: Equatable {
    public var temperatureFahrenheit: Double
    public var conditionDescription: String
    public var symbolName: String
    public var locationName: String
    public var isRaining: Bool
    public var highFahrenheit: Double
    public var lowFahrenheit: Double
    public var precipitationChancePercent: Int
    public var isLive: Bool
    public var summaryAdvice: String

    public var temperatureBand: TemperatureBand {
        if temperatureFahrenheit < 40 {
            return .freezing
        } else if temperatureFahrenheit < 56 {
            return .cold
        } else if temperatureFahrenheit < 70 {
            return .mild
        } else if temperatureFahrenheit < 82 {
            return .warm
        } else {
            return .hot
        }
    }

    /// Whole degrees in the unit the user reads temperatures in, e.g. "19°".
    public static func degrees(_ fahrenheit: Double) -> String {
        let value = Measurement(value: fahrenheit, unit: UnitTemperature.fahrenheit)
            .converted(to: UnitTemperature(forLocale: .current))
            .value
        return "\(Int(value.rounded()))°"
    }

    /// Same as `degrees`, with the unit spelled out for prose and prompts, e.g. "19°C".
    public var temperatureWithUnit: String {
        let isFahrenheit = UnitTemperature(forLocale: .current) == .fahrenheit
        return Self.degrees(temperatureFahrenheit) + (isFahrenheit ? "F" : "C")
    }

    /// Stand-in used until a real forecast arrives. Never marked as live.
    @MainActor
    public static func estimate(for location: String) -> DailyWeatherReport {
        DailyWeatherReport(
            temperatureFahrenheit: 66.0,
            conditionDescription: "Typical mild day",
            symbolName: "cloud.sun.fill",
            locationName: location,
            isRaining: false,
            highFahrenheit: 70.0,
            lowFahrenheit: 55.0,
            precipitationChancePercent: 10,
            isLive: false,
            summaryAdvice: "Live weather isn't available, so this look assumes a mild day. Pick the conditions below for a closer match."
        )
    }
}

@MainActor
public final class WeatherServiceManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    public static let shared = WeatherServiceManager()

    /// Shown until the place is known. The time zone's city isn't used: it can be a thousand miles off.
    private static let unknownPlace = "Your area"

    @Published public private(set) var currentWeather: DailyWeatherReport = .estimate(for: WeatherServiceManager.unknownPlace)
    @Published public private(set) var isLoading: Bool = false
    @Published public private(set) var lastUpdated: Date? = nil
    @Published public var selectedPreset: WeatherPreset = .live
    @Published public private(set) var statusMessage: String? = nil

    private let locationManager = CLLocationManager()
    private var lastLiveWeather: DailyWeatherReport?
    private let refreshInterval: TimeInterval = 15 * 60

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyKilometer
    }

    /// Called when the Stylist appears. Keeps a chosen scenario and a recent forecast as they are.
    public func refreshIfNeeded() {
        guard selectedPreset == .live, !isLoading else { return }
        if currentWeather.isLive, let lastUpdated, Date().timeIntervalSince(lastUpdated) < refreshInterval { return }
        requestLiveWeather()
    }

    public func requestLiveWeather() {
        selectedPreset = .live
        // Drop scenario temperatures right away so they are never shown as the local weather.
        currentWeather = lastLiveWeather ?? .estimate(for: Self.unknownPlace)

        switch locationManager.authorizationStatus {
        case .notDetermined:
            statusMessage = nil
            locationManager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            isLoading = true
            statusMessage = nil
            locationManager.requestLocation()
        default:
            showLocationDenied()
        }
    }

    private func showLocationDenied() {
        isLoading = false
        statusMessage = "Location access is off. Turn it on in Settings, or pick the conditions yourself."
    }

    public func applyPreset(_ preset: WeatherPreset) {
        selectedPreset = preset
        isLoading = false
        statusMessage = nil

        if let report = preset.report {
            currentWeather = report
        } else {
            requestLiveWeather()
        }
    }

    // MARK: - Location and Forecast

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard selectedPreset == .live else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            guard !isLoading else { return }
            isLoading = true
            statusMessage = nil
            manager.requestLocation()
        case .denied, .restricted:
            showLocationDenied()
        default:
            break
        }
    }

    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        Task {
            await fetchForecast(for: location)
        }
    }

    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        isLoading = false
        if selectedPreset == .live, !currentWeather.isLive {
            statusMessage = "Couldn't find your location."
        }
    }

    private func reverseGeocode(location: CLLocation) async -> String {
        if let request = MKReverseGeocodingRequest(location: location),
           let place = try? await request.mapItems.first,
           let city = place.addressRepresentations?.cityWithContext, !city.isEmpty {
            return city
        }
        return Self.unknownPlace
    }

    private func fetchForecast(for location: CLLocation) async {
        isLoading = true
        defer { isLoading = false }

        async let place = reverseGeocode(location: location)

        do {
            let forecast = try await OpenMeteo.forecast(
                latitude: location.coordinate.latitude,
                longitude: location.coordinate.longitude
            )
            let report = DailyWeatherReport(forecast: forecast, place: await place)
            lastLiveWeather = report
            lastUpdated = Date()

            // The user may have picked a scenario while this was in flight.
            guard selectedPreset == .live else { return }
            currentWeather = report
            statusMessage = nil
        } catch {
            guard selectedPreset == .live, lastLiveWeather == nil else { return }
            currentWeather = .estimate(for: await place)
            statusMessage = "Couldn't get the weather, so this look assumes a mild day. Check your connection, or pick the conditions yourself."
        }
    }
}

extension DailyWeatherReport {
    /// How likely rain has to be before the day's outfit prepares for it.
    nonisolated static let rainyChancePercent = 60

    init(forecast: OpenMeteo.Forecast, place: String) {
        let now = forecast.temperatureFahrenheit
        let today = forecast.days.first
        let chance = today?.precipitationChance ?? 0
        let isRaining = forecast.condition.isRain || chance >= Self.rainyChancePercent

        self.init(
            temperatureFahrenheit: now,
            conditionDescription: forecast.condition.description,
            symbolName: forecast.condition.symbolName,
            locationName: place,
            isRaining: isRaining,
            highFahrenheit: today?.highFahrenheit ?? now,
            lowFahrenheit: today?.lowFahrenheit ?? now,
            precipitationChancePercent: chance,
            isLive: true,
            summaryAdvice: Self.advice(temperatureF: now, isRaining: isRaining)
        )
    }

    static func advice(temperatureF: Double, isRaining: Bool) -> String {
        if isRaining {
            return "Rain expected. Go for water-resistant outerwear, boots and an umbrella."
        }
        if temperatureF < 40 {
            return "Freezing out. Heavy coats, knitwear and warm boots."
        } else if temperatureF < 56 {
            return "Chilly. Good weather for jackets, knits and boots."
        } else if temperatureF < 70 {
            return "Pleasantly mild. Shirts, light outerwear and sneakers."
        } else if temperatureF < 82 {
            return "Warm. Light cotton shirts, breathable trousers and sneakers."
        } else {
            return "Hot. Shorts, breathable tees, linen and sunglasses."
        }
    }
}
