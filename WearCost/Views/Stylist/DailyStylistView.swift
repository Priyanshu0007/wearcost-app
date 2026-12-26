import SwiftUI
import SwiftData

struct DailyStylistView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]
    @ObservedObject private var weatherManager = WeatherServiceManager.shared
    @ObservedObject private var stylistEngine = StylistEngine.shared
    @ObservedObject private var currencyManager = CurrencyManager.shared

    @State private var selectedTabMode: StylistTabMode = .today
    @State private var showingSaveLookbookSheet = false
    @State private var customOutfitName = ""

    enum StylistTabMode: String, CaseIterable, Identifiable {
        case today = "Today"
        case lookbook = "Lookbook"
        case trips = "Trips"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    // Segmented Control
                    Picker("Stylist Mode", selection: $selectedTabMode) {
                        ForEach(StylistTabMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 16)

                    switch selectedTabMode {
                    case .today: todayStylistContent
                    case .lookbook: LookbookView()
                    case .trips: TripsView()
                    }
                }
                .padding(.vertical, 14)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Stylist")
            .toolbar {
                if selectedTabMode == .today, !items.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            shuffle()
                        } label: {
                            Label("Shuffle Outfit", systemImage: "shuffle")
                        }
                    }
                }
            }
            .onAppear {
                weatherManager.refreshIfNeeded()
                refreshRecommendation()
            }
            .onChange(of: weatherManager.currentWeather) {
                refreshRecommendation()
            }
            .onChange(of: items.map(\.id)) {
                refreshRecommendation()
            }
            .alert("Save to Lookbook", isPresented: $showingSaveLookbookSheet) {
                TextField("Outfit Name", text: $customOutfitName)
                Button("Save") {
                    _ = stylistEngine.saveRecommendationToLookbook(
                        name: customOutfitName.trimmingCharacters(in: .whitespaces).isEmpty ? nil : customOutfitName,
                        in: modelContext
                    )
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Keep this outfit so you can log it again in one tap.")
            }
        }
    }

    // MARK: - Today's Stylist Content
    @ViewBuilder
    private var todayStylistContent: some View {
        if items.isEmpty {
            emptyWardrobeView
        } else {
            weatherCard
            conditionsRow

            if let rec = stylistEngine.currentRecommendation {
                let isLogged = stylistEngine.loggedRecommendationID == rec.id

                if let hero = rec.heroItem {
                    heroCard(hero: hero, isLogged: isLogged)
                }
                outfitSection(rec: rec)
                adviceCard(rec: rec)
                actionButtons(rec: rec, isLogged: isLogged)
            } else {
                ProgressView("Putting an outfit together…")
                    .padding(.vertical, 40)
            }
        }
    }

    // MARK: - Weather
    private var weatherCard: some View {
        let weather = weatherManager.currentWeather

        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: weather.symbolName)
                    .symbolRenderingMode(.hierarchical)
                    .font(.largeTitle)
                    .foregroundStyle(weather.temperatureBand.color)
                    .frame(width: 48)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text(weather.locationName)
                        .font(.headline)
                    Text(weather.conditionDescription)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 2) {
                    Text(DailyWeatherReport.degrees(weather.temperatureFahrenheit))
                        .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                        .contentTransition(.numericText())
                    Text("H \(DailyWeatherReport.degrees(weather.highFahrenheit))  L \(DailyWeatherReport.degrees(weather.lowFahrenheit))")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .accessibilityElement(children: .combine)

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if weatherManager.isLoading {
                    ProgressView()
                        .controlSize(.mini)
                }
                Text(weatherManager.isLoading
                     ? "Getting your local weather…"
                     : weatherManager.statusMessage ?? weather.summaryAdvice)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if weather.isLive {
                WeatherCredit()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .padding(.horizontal, 16)
        .animation(.snappy, value: weather)
    }

    private var conditionsRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(WeatherPreset.allCases) { preset in
                    FilterChip(
                        title: preset.rawValue,
                        icon: Image(systemName: preset.iconName),
                        isSelected: weatherManager.selectedPreset == preset
                    ) {
                        weatherManager.applyPreset(preset)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    // MARK: - Hero Piece
    private func heroCard(hero: WardrobeItem, isLogged: Bool) -> some View {
        HStack(spacing: 14) {
            GarmentTile(item: hero, height: 72, width: 72)

            VStack(alignment: .leading, spacing: 6) {
                Text(heroHeadline(hero: hero, isLogged: isLogged))
                    .font(.subheadline.weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)

                if !isLogged, hero.cpwDropNextWear > 0 {
                    HStack(spacing: 6) {
                        Text(currencyManager.format(hero.costPerWear))
                            .foregroundStyle(.secondary)
                        Image(systemName: "arrow.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("drops to")
                        Text(currencyManager.format(hero.nextCostPerWear))
                            .foregroundStyle(Color.tierHigh)
                        Text("per wear")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(.subheadline, design: .rounded, weight: .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                }
            }

            Spacer(minLength: 0)
        }
        .card(padding: 12)
        .padding(.horizontal, 16)
    }

    private func heroHeadline(hero: WardrobeItem, isLogged: Bool) -> String {
        if isLogged {
            return "\(hero.name): now \(currencyManager.format(hero.costPerWear)) per wear"
        }
        if hero.totalWears == 0 {
            return "Wear your \(hero.name) for the first time"
        }
        return "Get the most from your \(hero.name) today"
    }

    // MARK: - Outfit
    private func outfitSection(rec: StylistRecommendation) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(rec.outfitTitle)
                    .font(.title3.weight(.semibold))
                Text(rec.suggestedItems.count.counted("piece"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(rec.suggestedItems) { item in
                        VStack(alignment: .leading, spacing: 8) {
                            GarmentTile(item: item, height: 120, width: 128)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name)
                                    .font(.footnote.weight(.semibold))
                                HStack(spacing: 3) {
                                    Text(currencyManager.format(item.costPerWear))
                                        .fontWeight(.semibold)
                                        .foregroundStyle(item.utilityTier.color)
                                        .contentTransition(.numericText(countsDown: true))
                                    Text("/ wear")
                                        .foregroundStyle(.secondary)
                                }
                                .font(.caption)
                            }
                            .lineLimit(1)
                            .frame(width: 124, alignment: .leading)
                            .padding(.horizontal, 2)
                        }
                        .card(padding: 8)
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.horizontal, 16)
                .animation(.snappy, value: rec.suggestedItems.map(\.totalWears))
            }
            .scrollClipDisabled()
        }
        .padding(.top, 6)
        .id(rec.id)
        .transition(.opacity)
    }

    // MARK: - Advice
    private func adviceCard(rec: StylistRecommendation) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text("Why this works")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                if rec.isAdviceFromModel {
                    Label("Apple Intelligence", systemImage: "sparkles")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if stylistEngine.isGeneratingAdvice {
                    ProgressView()
                        .controlSize(.mini)
                }
            }

            Text(rec.stylistAdvice)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .padding(.horizontal, 16)
    }

    // MARK: - Actions
    private func actionButtons(rec: StylistRecommendation, isLogged: Bool) -> some View {
        let isSaved = stylistEngine.savedRecommendationID == rec.id

        return VStack(spacing: 10) {
            Button {
                withAnimation(.snappy) {
                    _ = stylistEngine.logCurrentOutfit(in: modelContext)
                }
            } label: {
                Label(
                    isLogged ? "Logged for Today" : "Wear This Today",
                    systemImage: isLogged ? "checkmark.circle.fill" : "checkmark"
                )
                .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(isLogged)

            Button {
                customOutfitName = rec.outfitTitle
                showingSaveLookbookSheet = true
            } label: {
                Label(
                    isSaved ? "Saved to Lookbook" : "Save to Lookbook",
                    systemImage: isSaved ? "bookmark.fill" : "bookmark"
                )
            }
            .buttonStyle(TintedActionButtonStyle(minHeight: 48))
            .disabled(isSaved)
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Empty State
    private var emptyWardrobeView: some View {
        ContentUnavailableView {
            Label("Nothing to style yet", systemImage: "hanger")
        } description: {
            Text("Add a few garments in Wardrobe and you'll get a daily outfit that suits the weather and your wear goals.")
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
    }

    private func refreshRecommendation() {
        stylistEngine.refreshIfNeeded(
            for: items,
            weather: weatherManager.currentWeather,
            currencyManager: currencyManager
        )
    }

    private func shuffle() {
        UISelectionFeedbackGenerator().selectionChanged()
        withAnimation(.snappy) {
            stylistEngine.shuffleRecommendation(
                for: items,
                weather: weatherManager.currentWeather,
                currencyManager: currencyManager
            )
        }
    }
}
