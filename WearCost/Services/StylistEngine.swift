import Foundation
import SwiftUI
import SwiftData
import FoundationModels
import Combine

struct StylistRecommendation: Identifiable, Equatable {
    let id = UUID()
    var weather: DailyWeatherReport
    var suggestedItems: [WardrobeItem]
    var heroItem: WardrobeItem?
    var stylistAdvice: String
    /// True once the on-device model has written the advice; the template text is not AI.
    var isAdviceFromModel = false
    var outfitTitle: String
    var occasionTag: String

    var combinedCPWDrop: Double {
        suggestedItems.reduce(0.0) { $0 + $1.cpwDropNextWear }
    }
}

@MainActor
final class StylistEngine: ObservableObject {
    static let shared = StylistEngine()

    @Published private(set) var currentRecommendation: StylistRecommendation?
    @Published private(set) var isGeneratingAdvice: Bool = false
    /// Recommendations already logged or saved, so neither can happen twice by accident.
    @Published private(set) var loggedRecommendationID: UUID?
    @Published private(set) var savedRecommendationID: UUID?
    private var lastLoggedDate: Date?

    private var shuffleSeed: Int = 0
    private var lastInputs: Inputs?

    /// What a recommendation was built from. Unchanged inputs keep the current outfit on screen.
    private struct Inputs: Equatable {
        let itemIDs: Set<UUID>
        let weather: DailyWeatherReport
        let day: Date
    }

    private init() {}

    // MARK: - Generate Weather & CPW-Optimized Outfit

    /// Regenerates only when the wardrobe, weather or day changed since the last outfit.
    func refreshIfNeeded(
        for items: [WardrobeItem],
        weather: DailyWeatherReport,
        currencyManager: CurrencyManager? = nil
    ) {
        let inputs = Inputs(
            itemIDs: Set(items.map(\.id)),
            weather: weather,
            day: Calendar.current.startOfDay(for: Date())
        )
        guard inputs != lastInputs || currentRecommendation == nil else { return }
        lastInputs = inputs
        shuffleSeed = 0
        generateRecommendation(for: items, weather: weather, currencyManager: currencyManager)
    }

    func generateRecommendation(
        for items: [WardrobeItem],
        weather: DailyWeatherReport,
        currencyManager: CurrencyManager? = nil
    ) {
        guard !items.isEmpty else {
            currentRecommendation = nil
            return
        }

        // 1. Group items by category
        let tops = items.filter { $0.category == GarmentCategory.tops.rawValue }
        let bottoms = items.filter { $0.category == GarmentCategory.bottoms.rawValue }
        let footwear = items.filter { $0.category == GarmentCategory.footwear.rawValue }
        let outerwear = items.filter { $0.category == GarmentCategory.outerwear.rawValue }
        let accessories = items.filter { $0.category == GarmentCategory.accessories.rawValue }

        // 2. Score candidates in each category
        var pickedItems: [WardrobeItem] = []

        if let bestTop = pickBestCandidate(from: tops, category: .tops, weather: weather) {
            pickedItems.append(bestTop)
        }

        if let bestBottom = pickBestCandidate(from: bottoms, category: .bottoms, weather: weather) {
            pickedItems.append(bestBottom)
        }

        if let bestShoes = pickBestCandidate(from: footwear, category: .footwear, weather: weather) {
            pickedItems.append(bestShoes)
        }

        // Outerwear decision: Cold, freezing, mild, or raining
        let shouldIncludeOuterwear = weather.temperatureFahrenheit < 68 || weather.isRaining
        if shouldIncludeOuterwear, let bestOuter = pickBestCandidate(from: outerwear, category: .outerwear, weather: weather) {
            pickedItems.append(bestOuter)
        }

        // Accessories decision: Cold -> beanie/scarf; Sunny/Warm -> glasses/bag
        if let bestAccessory = pickBestCandidate(from: accessories, category: .accessories, weather: weather) {
            pickedItems.append(bestAccessory)
        }

        // If items were scarce across categories, grab top CPW drop items overall
        if pickedItems.isEmpty {
            pickedItems = Array(items.sorted(by: { $0.cpwDropNextWear > $1.cpwDropNextWear }).prefix(3))
        }

        // 3. Find the Hero CPW Piece
        let sortedByDrop = pickedItems.sorted(by: { $0.cpwDropNextWear > $1.cpwDropNextWear })
        let hero = sortedByDrop.first
        let formattedDrop = (currencyManager ?? .shared).format(hero?.cpwDropNextWear ?? 0)

        // Determine title and occasion
        let titleAndOccasion = determineTitleAndOccasion(weather: weather)

        let initialAdvice = templateAdvice(weather: weather, hero: hero, heroDrop: formattedDrop)

        let rec = StylistRecommendation(
            weather: weather,
            suggestedItems: pickedItems,
            heroItem: hero,
            stylistAdvice: initialAdvice,
            outfitTitle: titleAndOccasion.title,
            occasionTag: titleAndOccasion.occasion
        )

        self.currentRecommendation = rec

        // 4. Optionally enrich with Apple AI FoundationModels
        Task {
            await enrichAdviceWithFoundationModels(rec: rec, weather: weather, hero: hero, heroDrop: formattedDrop)
        }
    }

    func shuffleRecommendation(
        for items: [WardrobeItem],
        weather: DailyWeatherReport,
        currencyManager: CurrencyManager? = nil
    ) {
        shuffleSeed += 1
        generateRecommendation(for: items, weather: weather, currencyManager: currencyManager)
    }

    // MARK: - Candidate Scoring Engine

    /// Best first. A negative score means the piece is wrong for the weather.
    func rankedCandidates(
        from pool: [WardrobeItem],
        category: GarmentCategory,
        weather: DailyWeatherReport
    ) -> [(item: WardrobeItem, score: Double)] {
        let code = CurrencyManager.shared.selectedCurrencyCode
        let currencyScale = ThresholdManager.recommendedDefaults(for: code).high
            / ThresholdManager.recommendedDefaults(for: "USD").high

        return pool.map { item -> (item: WardrobeItem, score: Double) in
            var score = 0.0

            // 1. CPW Optimization Priority. Amounts are scaled to dollar size and capped, so that
            // weather still decides in currencies with large numbers such as INR or JPY.
            score += min(40.0, item.cpwDropNextWear / currencyScale * 4.0)

            // Low utility tier priority
            if item.utilityTier == .low {
                score += 35.0
            } else if item.utilityTier == .moderate {
                score += 15.0
            }

            // Unworn penalty / priority: Prioritize items with 0 wears
            if item.totalWears == 0 {
                score += 40.0
            } else if item.totalWears < 5 {
                score += 20.0
            }

            // High initial purchase price prioritization
            score += min(30.0, item.purchasePrice / currencyScale * 0.15)

            // 2. Weather Suitability
            let lowerName = item.name.lowercased()

            if Self.isUnsuitable(lowerName, category: category, weather: weather) {
                score -= Self.unsuitablePenalty
            }

            switch category {
            case .outerwear:
                if weather.temperatureFahrenheit < 45 {
                    if lowerName.contains("wool") || lowerName.contains("coat") || lowerName.contains("parka") {
                        score += 50.0
                    }
                } else if weather.temperatureFahrenheit < 65 {
                    if lowerName.contains("denim") || lowerName.contains("jacket") || lowerName.contains("cardigan") {
                        score += 40.0
                    }
                }
                if weather.isRaining {
                    if lowerName.contains("jacket") || lowerName.contains("coat") {
                        score += 30.0
                    }
                }
            case .tops:
                if weather.temperatureFahrenheit < 55 {
                    if lowerName.contains("sweater") || lowerName.contains("knit") || lowerName.contains("cashmere") || lowerName.contains("hoodie") {
                        score += 45.0
                    }
                } else if weather.temperatureFahrenheit > 75 {
                    if lowerName.contains("tee") || lowerName.contains("linen") || lowerName.contains("short") || lowerName.contains("t-shirt") {
                        score += 40.0
                    }
                } else {
                    if lowerName.contains("oxford") || lowerName.contains("shirt") || lowerName.contains("polo") {
                        score += 30.0
                    }
                }
            case .bottoms:
                if weather.temperatureFahrenheit > 78 {
                    if lowerName.contains("short") || lowerName.contains("linen") {
                        score += 40.0
                    }
                } else if weather.temperatureFahrenheit < 60 {
                    if lowerName.contains("chino") || lowerName.contains("denim") || lowerName.contains("pant") || lowerName.contains("trouser") {
                        score += 30.0
                    }
                }
            case .footwear:
                if weather.isRaining || weather.temperatureFahrenheit < 50 {
                    if lowerName.contains("boot") || lowerName.contains("chelsea") || lowerName.contains("leather") {
                        score += 50.0
                    }
                } else if weather.temperatureFahrenheit > 75 {
                    if lowerName.contains("sneaker") || lowerName.contains("loafer") || lowerName.contains("sandal") {
                        score += 35.0
                    }
                }
            case .accessories:
                if weather.temperatureFahrenheit < 48 {
                    if lowerName.contains("beanie") || lowerName.contains("scarf") {
                        score += 50.0
                    }
                } else if weather.temperatureFahrenheit > 72 {
                    if lowerName.contains("sunglasses") || lowerName.contains("tote") || lowerName.contains("hat") {
                        score += 35.0
                    }
                }
            }

            return (item, score)
        }
        .sorted { $0.score > $1.score }
    }

    func pickBestCandidate(
        from pool: [WardrobeItem],
        category: GarmentCategory,
        weather: DailyWeatherReport
    ) -> WardrobeItem? {
        var ranked = rankedCandidates(from: pool, category: category, weather: weather)
        // An outfit works without a layer or accessory, so leave out ones wrong for the weather.
        if category == .outerwear || category == .accessories {
            ranked.removeAll { $0.score < 0 }
            guard !ranked.isEmpty else { return nil }
        }
        guard shuffleSeed > 0, !ranked.isEmpty else { return ranked.first?.item }

        // Shuffling walks down the best few candidates, skipping pieces wrong for the weather.
        let suitable = ranked.filter { $0.score > 0 }
        let candidates = (suitable.isEmpty ? ranked : suitable).prefix(4)
        return candidates[shuffleSeed % candidates.count].item
    }

    /// Larger than every bonus combined, so an unsuitable piece is only picked when it is the only one.
    private static let unsuitablePenalty = 500.0

    private static func isUnsuitable(
        _ name: String,
        category: GarmentCategory,
        weather: DailyWeatherReport
    ) -> Bool {
        let temperature = weather.temperatureFahrenheit
        func mentions(_ words: String...) -> Bool { words.contains { name.contains($0) } }

        switch category {
        case .tops:
            return temperature > 75 && mentions("sweater", "knit", "cashmere", "hoodie", "wool", "fleece")
        case .bottoms:
            return (temperature < 68 || weather.isRaining) && mentions("shorts")
        case .footwear:
            return (temperature < 60 || weather.isRaining) && mentions("sandal", "flip flop", "slides")
        case .outerwear:
            return temperature >= 62 && mentions("wool", "overcoat", "parka", "puffer")
        case .accessories:
            return temperature >= 62 && mentions("beanie", "scarf", "glove")
        }
    }

    private func determineTitleAndOccasion(
        weather: DailyWeatherReport
    ) -> (title: String, occasion: String) {
        if weather.isRaining {
            return ("Rain-ready commute", "Rain")
        }
        if weather.temperatureFahrenheit < 45 {
            return ("Winter layers", "Cold Weather")
        } else if weather.temperatureFahrenheit < 62 {
            return ("Light layers", "Everyday")
        } else if weather.temperatureFahrenheit < 75 {
            return ("Smart casual", "Work")
        } else {
            return ("Warm-day light", "Warm Weather")
        }
    }

    // MARK: - Smart Stylist Copy

    private func templateAdvice(
        weather: DailyWeatherReport,
        hero: WardrobeItem?,
        heroDrop: String
    ) -> String {
        let conditions = "\(weather.conditionDescription), \(weather.temperatureWithUnit)"
        guard let hero else {
            return "\(conditions). These pieces suit the day and bring their cost per wear down."
        }
        if hero.totalWears == 0 {
            return "\(conditions). Today would be the first wear for your \(hero.name), a good way to start getting value from the purchase."
        }
        return "\(conditions). Wearing your \(hero.name) today takes \(heroDrop) off the cost per wear."
    }

    private func enrichAdviceWithFoundationModels(
        rec: StylistRecommendation,
        weather: DailyWeatherReport,
        hero: WardrobeItem?,
        heroDrop: String
    ) async {
        guard SystemLanguageModel.default.isAvailable else { return }

        let gain = (hero?.totalWears ?? 0) == 0
            ? "This will be its first wear."
            : "Wearing it today takes \(heroDrop) off its cost per wear."

        isGeneratingAdvice = true
        defer { isGeneratingAdvice = false }

        let itemNames = rec.suggestedItems.map(\.name).joined(separator: ", ")
        let heroName = hero?.name ?? "hero garment"

        let instructions = """
        You are a personal stylist who also cares about getting value from clothes.
        In exactly 2 short sentences, explain why this outfit suits the weather and why the \(heroName) is worth wearing today.
        Use plain, warm language. Only use the numbers you are given.
        """

        let prompt = """
        Weather: \(weather.conditionDescription), \(weather.temperatureWithUnit).
        Outfit Pieces: \(itemNames).
        Key piece: \(heroName). \(gain)
        Write 2 sentences of personal styling advice.
        """

        do {
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(to: prompt)
            let trimmed = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
            // A shuffle or weather change may have replaced this outfit while the model was writing.
            if trimmed.count > 20, currentRecommendation?.id == rec.id {
                currentRecommendation?.stylistAdvice = trimmed
                currentRecommendation?.isAdviceFromModel = true
            }
        } catch {
            print("FoundationModels styling enrichment error: \(error.localizedDescription)")
        }
    }

    // MARK: - One-Tap Log All Items

    func logCurrentOutfit(
        in context: ModelContext,
        date: Date = Date()
    ) -> Int {
        guard let rec = currentRecommendation, !rec.suggestedItems.isEmpty,
              loggedRecommendationID != rec.id else { return 0 }

        for item in rec.suggestedItems {
            let log = WearLog(loggedAt: date, item: item)
            context.insert(log)
        }

        // The same combination may already be in the Lookbook, so its "last worn" date follows along.
        let pieces = Set(rec.suggestedItems.map(\.id))
        let savedOutfits = (try? context.fetch(FetchDescriptor<SavedOutfit>())) ?? []
        for outfit in savedOutfits where Set((outfit.items ?? []).map(\.id)) == pieces {
            outfit.lastWorn = date
        }

        try? context.save()
        loggedRecommendationID = rec.id
        lastLoggedDate = date

        let haptic = UINotificationFeedbackGenerator()
        haptic.notificationOccurred(.success)

        return rec.suggestedItems.count
    }

    // MARK: - Save Recommendation to Lookbook

    func saveRecommendationToLookbook(
        name: String? = nil,
        in context: ModelContext
    ) -> SavedOutfit? {
        guard let rec = currentRecommendation, !rec.suggestedItems.isEmpty else { return nil }

        let outfitName = name ?? rec.outfitTitle
        let outfit = SavedOutfit(
            name: outfitName,
            occasion: rec.occasionTag,
            createdAt: Date(),
            lastWorn: loggedRecommendationID == rec.id ? lastLoggedDate : nil,
            notes: "Suggested for \(rec.weather.conditionDescription.lowercased()), \(rec.weather.temperatureWithUnit).",
            items: rec.suggestedItems
        )

        context.insert(outfit)
        try? context.save()
        savedRecommendationID = rec.id

        let haptic = UINotificationFeedbackGenerator()
        haptic.notificationOccurred(.success)

        return outfit
    }
}
