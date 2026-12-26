import Foundation

/// How often someone expects to wear a garment, in words people use.
nonisolated enum WearFrequency: Int, CaseIterable, Identifiable {
    /// Raw values are wears a year.
    case fewTimesAYear = 4
    case monthly = 12
    case twiceAMonth = 24
    case weekly = 52
    case twiceAWeek = 104
    case everyOtherDay = 182
    case daily = 365

    var id: Int { rawValue }
    var wearsPerYear: Double { Double(rawValue) }

    var label: String {
        switch self {
        case .fewTimesAYear: "A few times a year"
        case .monthly: "Once a month"
        case .twiceAMonth: "Twice a month"
        case .weekly: "Once a week"
        case .twiceAWeek: "Twice a week"
        case .everyOtherDay: "Every other day"
        case .daily: "Every day"
        }
    }

    /// Compared as ratios, so that 8 a year is nearer to 12 than to 4.
    static func closest(toWearsPerYear rate: Double) -> WearFrequency {
        guard rate > 0 else { return .fewTimesAYear }
        return allCases.min { abs(log($0.wearsPerYear / rate)) < abs(log($1.wearsPerYear / rate)) }!
    }
}

/// Works out whether a garment is likely to earn its price before it's bought.
nonisolated struct PurchaseCheck {
    enum Verdict {
        case good, unsure, poor
    }

    let price: Double
    let frequency: WearFrequency
    let highCutoff: Double
    let moderateCutoff: Double

    /// Judged on the first year: long enough to be fair, short enough to predict.
    var costPerWearAfterOneYear: Double {
        price / frequency.wearsPerYear
    }

    var verdict: Verdict {
        if costPerWearAfterOneYear < highCutoff { return .good }
        return costPerWearAfterOneYear <= moderateCutoff ? .unsure : .poor
    }

    func wears(toReach costPerWear: Double) -> Int {
        guard costPerWear > 0 else { return 0 }
        return max(1, Int((price / costPerWear).rounded(.up)))
    }

    func months(toReach costPerWear: Double) -> Double {
        Double(wears(toReach: costPerWear)) / frequency.wearsPerYear * 12
    }

    static func durationText(months: Double) -> String {
        if months < 1 { return "within a month" }
        if months < 23.5 {
            let whole = Int(months.rounded())
            return whole == 1 ? "about a month" : "about \(whole) months"
        }
        return "about \(Int((months / 12).rounded())) years"
    }
}

extension PurchaseCheck {
    /// The typical number of wears a year for garments like these, from their own history.
    ///
    /// Garments owned for less than a month are left out: a few days say nothing about a year. The median keeps one
    /// everyday favourite from setting the expectation for everything.
    @MainActor
    static func usualWearsPerYear(for items: [WardrobeItem], now: Date = .now) -> Double? {
        let rates = items.compactMap { item -> Double? in
            let days = (item.exitDate ?? now).timeIntervalSince(item.datePurchased) / 86_400
            guard days >= 30 else { return nil }
            return Double(item.totalWears) / days * 365
        }
        .sorted()

        guard !rates.isEmpty else { return nil }
        let middle = rates.count / 2
        return rates.count.isMultiple(of: 2) ? (rates[middle - 1] + rates[middle]) / 2 : rates[middle]
    }
}
