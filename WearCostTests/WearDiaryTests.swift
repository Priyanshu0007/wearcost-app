import Foundation
import Testing
@testable import WearCost

@MainActor
@Suite("Wear diary")
struct WearDiaryTests {
    private func calendar(firstWeekday: Int) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
        calendar.firstWeekday = firstWeekday
        return calendar
    }

    @Test("The first of the month lands under its weekday", arguments: [
        (firstWeekday: 1, blanks: 2),
        (firstWeekday: 2, blanks: 1)
    ])
    func grid(firstWeekday: Int, blanks: Int) throws {
        // 1 December 2026 is a Tuesday.
        let calendar = calendar(firstWeekday: firstWeekday)
        let month = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 26)))
        let grid = WearDiary.grid(for: month, calendar: calendar)

        #expect(grid.prefix { $0 == nil }.count == blanks)
        #expect(grid.compactMap { $0 }.count == 31)
    }

    @Test("Weekday initials start on the user's first weekday")
    func weekdays() {
        let symbols = WearDiary.weekdaySymbols(calendar: calendar(firstWeekday: 2))
        #expect(symbols.count == 7)
        #expect(symbols.first == "M")
        #expect(symbols.last == "S")
    }

    @Test("Wears just before and after midnight fall on different days")
    func byDay() throws {
        let calendar = calendar(firstWeekday: 1)
        let midnight = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 26)))
        let days = WearDiary.byDay(
            [midnight.addingTimeInterval(-60), midnight.addingTimeInterval(60), midnight.addingTimeInterval(3600)],
            date: { $0 },
            calendar: calendar
        )
        #expect(days.count == 2)
        #expect(days[midnight]?.count == 2)
    }

    @Test("A layer represents the day before an accessory does")
    func cover() throws {
        let store = try TestStore()
        let bag = store.garment("Bag", category: .accessories, wornDaysAgo: [0])
        let coat = store.garment("Coat", category: .outerwear, wornDaysAgo: [0])
        let logs = (bag.wearLogs ?? []) + (coat.wearLogs ?? [])
        #expect(WearDiary.cover(of: logs)?.name == "Coat")
        #expect(WearDiary.cover(of: []) == nil)
    }
}
