import SwiftUI
import SwiftData
import MapKit

struct NewTripSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]
    @StateObject private var search = PlaceSearch()
    @FocusState private var isDestinationFocused: Bool

    let onCreate: (Trip) -> Void

    @State private var destination = ""
    @State private var place: PlaceSearch.Place?
    @State private var startDate = Calendar.current.startOfDay(for: .now)
    @State private var endDate = Calendar.current.date(byAdding: .day, value: 3, to: Calendar.current.startOfDay(for: .now))!
    /// Nil means "use the forecast".
    @State private var preset: WeatherPreset? = .mildSpring
    @State private var forecast: OpenMeteo.Forecast?
    @State private var forecastState = ForecastState.needsPlace

    private enum ForecastState {
        case needsPlace, loading, loaded, failed
    }

    private var forecastWeather: TripWeather? {
        forecast.flatMap { TripWeather(forecast: $0, from: startDate, to: endDate) }
    }

    private var weather: TripWeather {
        if preset == nil, let forecastWeather { return forecastWeather }
        return TripWeather(preset: preset ?? .mildSpring)
    }

    private var trimmedDestination: String {
        destination.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Where to?", text: $destination)
                        .textContentType(.addressCity)
                        .autocorrectionDisabled()
                        .submitLabel(.done)
                        .focused($isDestinationFocused)
                        .accessibilityLabel("Destination")

                    if isDestinationFocused {
                        ForEach(search.suggestions, id: \.self) { suggestion in
                            Button {
                                Task { await choose(suggestion) }
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(suggestion.title)
                                        .foregroundStyle(.primary)
                                    if !suggestion.subtitle.isEmpty {
                                        Text(suggestion.subtitle)
                                            .font(.footnote)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Section {
                    DatePicker("From", selection: $startDate, in: Calendar.current.startOfDay(for: .now)..., displayedComponents: .date)
                    DatePicker("To", selection: $endDate, in: startDate..., displayedComponents: .date)
                } footer: {
                    Text(TripWeather.days(from: startDate, to: endDate).count.counted("day"))
                }

                weatherSection
            }
            .navigationTitle("New Trip")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Create") { create() }
                        .disabled(trimmedDestination.isEmpty)
                }
            }
            .onAppear { isDestinationFocused = true }
            .onChange(of: destination) { _, text in
                guard text != place?.name else { return }
                // The name no longer matches the place it was picked from, so its forecast doesn't apply.
                place = nil
                forecast = nil
                forecastState = .needsPlace
                if preset == nil { preset = .mildSpring }
                search.update(query: text)
            }
            .onChange(of: startDate) { _, start in
                if endDate < start { endDate = start }
                followForecastAvailability()
            }
            .onChange(of: endDate) { followForecastAvailability() }
        }
    }

    // MARK: - Weather
    private var weatherSection: some View {
        Section {
            Picker("Weather", selection: $preset) {
                if forecastWeather != nil {
                    Text("Forecast").tag(WeatherPreset?.none)
                }
                ForEach(WeatherPreset.allCases.filter { $0 != .live }) { option in
                    Text(option.rawValue).tag(WeatherPreset?.some(option))
                }
            }

            HStack(spacing: 10) {
                if forecastState == .loading {
                    ProgressView()
                    Text("Getting the forecast…")
                } else {
                    Image(systemName: weather.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(weather.report.temperatureBand.color)
                        .accessibilityHidden(true)
                    Text(weather.summary)
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                Text(weatherNote)
                if weather.isForecast { WeatherCredit() }
            }
        }
    }

    private var weatherNote: String {
        switch forecastState {
        case .needsPlace:
            return "Pick a suggested place to get its forecast, or choose the weather you expect."
        case .loading:
            return ""
        case .failed:
            return "Couldn't get the forecast. Choose the weather you expect."
        case .loaded where forecastWeather == nil:
            return "Forecasts reach about two weeks ahead. Choose the weather you expect for now, and the forecast takes over when it's available."
        case .loaded:
            return weather.isForecast ? "Averages for your trip." : "Your choice is used instead of the forecast."
        }
    }

    /// Uses the forecast as soon as it covers the dates, and falls back when it stops covering them.
    private func followForecastAvailability() {
        if forecastWeather == nil, preset == nil { preset = .mildSpring }
    }

    private func choose(_ suggestion: MKLocalSearchCompletion) async {
        isDestinationFocused = false
        search.clear()
        forecastState = .loading

        guard let found = await search.place(for: suggestion) else {
            destination = suggestion.title
            forecastState = .failed
            return
        }
        place = found
        destination = found.name

        do {
            let result = try await OpenMeteo.forecast(latitude: found.latitude, longitude: found.longitude)
            guard place == found else { return }
            forecast = result
            forecastState = .loaded
            if forecastWeather != nil { preset = nil }
        } catch {
            guard place == found else { return }
            forecastState = .failed
        }
    }

    private func create() {
        let trip = Trip(
            destination: trimmedDestination,
            startDate: startDate,
            endDate: endDate,
            latitude: place?.latitude,
            longitude: place?.longitude,
            weather: weather,
            followsForecast: preset == nil || forecastWeather == nil
        )
        modelContext.insert(trip)
        trip.items = PackingPlanner.plan(from: items, days: trip.dayCount, weather: trip.weather)
        try? modelContext.save()

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
        onCreate(trip)
    }
}
