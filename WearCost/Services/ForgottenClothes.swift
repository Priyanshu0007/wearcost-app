import Foundation

/// Finds garments that have gone unworn for a while.
enum ForgottenClothes {
    static let daysKey = "wearcost_forgotten_days"
    static let defaultDays = 60
    static let dayOptions = [30, 60, 90, 180]
    /// About a season, for pieces that are only waiting for different weather.
    static let snoozeDays = 90

    struct Reminder: Equatable {
        let date: Date
        let garmentID: UUID
    }

    /// Longest unworn first.
    static func find(in items: [WardrobeItem], days: Int, now: Date = .now) -> [WardrobeItem] {
        items
            .filter { $0.isInWardrobe && !$0.isSnoozed(at: now) && $0.daysUnworn(at: now) >= days }
            .sorted { $0.lastUsed < $1.lastUsed }
    }

    /// One garment for each of the coming Saturdays, so a reminder never repeats the week before.
    ///
    /// Notifications can't look at the wardrobe when they fire, so the content is worked out ahead and refreshed each
    /// time the app is left.
    static func reminders(
        for items: [WardrobeItem],
        days: Int,
        from now: Date = .now,
        weeks: Int = 4,
        calendar: Calendar = .current
    ) -> [Reminder] {
        var reminders: [Reminder] = []
        var date = now
        for _ in 0..<weeks {
            guard let next = calendar.nextDate(
                after: date,
                matching: DateComponents(hour: 10, minute: 0, weekday: 7),
                matchingPolicy: .nextTime
            ) else { break }
            date = next

            let used = Set(reminders.map(\.garmentID))
            if let item = find(in: items, days: days, now: next).first(where: { !used.contains($0.id) }) {
                reminders.append(Reminder(date: next, garmentID: item.id))
            }
        }
        return reminders
    }
}

extension WardrobeItem {
    /// The last wear, or the purchase for a garment that was never worn.
    var lastUsed: Date { lastWorn ?? datePurchased }

    func daysUnworn(at now: Date = .now) -> Int {
        let calendar = Calendar.current
        return calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: lastUsed),
            to: calendar.startOfDay(for: now)
        ).day ?? 0
    }

    func isSnoozed(at now: Date = .now) -> Bool {
        snoozedUntil.map { $0 > now } ?? false
    }

    /// "Last worn 75 days ago" or "Never worn, bought 90 days ago"
    var unwornSummary: String {
        let days = daysUnworn().counted("day")
        return lastWorn == nil ? "Never worn, bought \(days) ago" : "Last worn \(days) ago"
    }
}
