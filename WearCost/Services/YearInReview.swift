import Foundation

/// A calendar year of wears, purchases and goodbyes. Pass past garments too: they were part of the year.
@MainActor
struct YearInReview {
    struct WornPiece: Identifiable {
        let item: WardrobeItem
        let wears: Int
        var id: UUID { item.id }
    }

    struct CostDrop {
        let item: WardrobeItem
        let from: Double
        let to: Double
    }

    let year: Int
    let wears: Int
    let daysLogged: Int
    /// Every piece worn in the year, most worn first.
    let pieces: [WornPiece]
    /// Wears per month, January first.
    let monthlyWears: [Int]
    /// The piece whose cost per wear fell furthest during the year.
    let biggestDrop: CostDrop?
    let newPieces: [WardrobeItem]
    let departedPieces: [WardrobeItem]
    /// Prices of new pieces, plus care paid for in the year.
    let spent: Double
    let recovered: Double

    var mostWorn: [WornPiece] { Array(pieces.prefix(5)) }

    /// One-based, nil when nothing was worn. The earlier month wins a tie.
    var busiestMonth: Int? {
        guard let most = monthlyWears.max(), most > 0 else { return nil }
        return monthlyWears.firstIndex(of: most).map { $0 + 1 }
    }

    init(year: Int, items: [WardrobeItem], calendar: Calendar = .current) {
        func isInYear(_ date: Date) -> Bool { calendar.component(.year, from: date) == year }

        var monthly = Array(repeating: 0, count: 12)
        var days = Set<Date>()
        var worn: [WornPiece] = []
        var drops: [CostDrop] = []

        for item in items {
            let dates = (item.wearLogs ?? []).map(\.loggedAt)
            let thisYear = dates.filter(isInYear)
            guard !thisYear.isEmpty else { continue }

            worn.append(WornPiece(item: item, wears: thisYear.count))
            for date in thisYear {
                monthly[calendar.component(.month, from: date) - 1] += 1
                days.insert(calendar.startOfDay(for: date))
            }

            let before = dates.filter { calendar.component(.year, from: $0) < year }.count
            let drop = CostDrop(
                item: item,
                from: item.netCost / Double(max(1, before)),
                to: item.netCost / Double(before + thisYear.count)
            )
            if drop.to < drop.from { drops.append(drop) }
        }

        self.year = year
        wears = monthly.reduce(0, +)
        daysLogged = days.count
        monthlyWears = monthly
        pieces = worn.sorted { ($1.wears, $0.item.name) < ($0.wears, $1.item.name) }
        biggestDrop = drops.max { $0.from - $0.to < $1.from - $1.to }
        newPieces = items.filter { isInYear($0.datePurchased) }
        departedPieces = items.filter { !$0.isInWardrobe && $0.exitDate.map(isInYear) == true }
        recovered = departedPieces.reduce(0) { $0 + ($1.salePrice ?? 0) }
        spent = newPieces.reduce(0) { $0 + $1.purchasePrice }
            + items.flatMap { $0.careExpenses ?? [] }.filter { isInYear($0.date) }.reduce(0) { $0 + $1.amount }
    }

    /// Years with at least one wear, latest first.
    static func years(in items: [WardrobeItem], calendar: Calendar = .current) -> [Int] {
        let dates = items.flatMap { $0.wearLogs ?? [] }.map(\.loggedAt)
        return Set(dates.map { calendar.component(.year, from: $0) }).sorted(by: >)
    }

    /// The latest year, except in January, when the year that just ended is the one worth looking back on.
    static func featuredYear(from years: [Int], now: Date = .now, calendar: Calendar = .current) -> Int? {
        let lastYear = calendar.component(.year, from: now) - 1
        if calendar.component(.month, from: now) == 1, years.contains(lastYear) { return lastYear }
        return years.first
    }
}
