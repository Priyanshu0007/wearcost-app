import Foundation

/// Calendar maths for the wear diary, kept out of the views so it can be tested.
nonisolated enum WearDiary {
    /// The days of a month laid out in weeks, starting on the user's first weekday. Blanks pad the first week.
    static func grid(for month: Date, calendar: Calendar = .current) -> [Date?] {
        guard let interval = calendar.dateInterval(of: .month, for: month),
              let dayCount = calendar.range(of: .day, in: .month, for: month)?.count else { return [] }

        let weekday = calendar.component(.weekday, from: interval.start)
        let blanks = (weekday - calendar.firstWeekday + 7) % 7
        let days = (0..<dayCount).map { calendar.date(byAdding: .day, value: $0, to: interval.start) }
        return Array(repeating: nil, count: blanks) + days
    }

    /// Weekday initials in the same order as the grid's columns.
    static func weekdaySymbols(calendar: Calendar = .current) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    static func byDay<Entry>(
        _ entries: [Entry],
        date: (Entry) -> Date,
        calendar: Calendar = .current
    ) -> [Date: [Entry]] {
        Dictionary(grouping: entries) { calendar.startOfDay(for: date($0)) }
    }
}

extension WearDiary {
    /// Layers and tops say most about an outfit at thumbnail size, so they stand for the day.
    @MainActor
    static func cover(of logs: [WearLog]) -> WardrobeItem? {
        let order: [GarmentCategory] = [.outerwear, .tops, .bottoms, .footwear, .accessories]
        return logs.compactMap(\.item).min {
            order.firstIndex(of: $0.garmentCategory)! < order.firstIndex(of: $1.garmentCategory)!
        }
    }
}
