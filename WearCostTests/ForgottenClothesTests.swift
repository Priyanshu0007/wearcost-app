import Foundation
import Testing
@testable import WearCost

@MainActor
@Suite("Forgotten clothes")
struct ForgottenClothesTests {
    @Test("Finds long-unworn pieces, longest first, counting never-worn ones from their purchase")
    func find() throws {
        let store = try TestStore()
        let items = [
            store.garment("Worn lately", bought: .daysAgo(300), wornDaysAgo: [200, 5]),
            store.garment("On the day", bought: .daysAgo(300), wornDaysAgo: [60]),
            store.garment("Never worn", bought: .daysAgo(90)),
            store.garment("Just bought", bought: .daysAgo(3))
        ]
        #expect(ForgottenClothes.find(in: items, days: 60).map(\.name) == ["Never worn", "On the day"])
    }

    @Test("Skips snoozed and sold pieces, and brings snoozed ones back afterwards")
    func skips() throws {
        let store = try TestStore()
        let coat = store.garment("Coat", bought: .daysAgo(200))
        let bag = store.garment("Bag", bought: .daysAgo(200))
        coat.snoozedUntil = .daysAgo(-10)
        bag.leaveWardrobe(.donated, on: .now, salePrice: nil)

        #expect(ForgottenClothes.find(in: [coat, bag], days: 60).isEmpty)
        #expect(ForgottenClothes.find(in: [coat, bag], days: 60, now: .daysAgo(-11)).map(\.name) == ["Coat"])
    }

    @Test("Each Saturday gets a different piece, including ones that become forgotten by then")
    func reminders() throws {
        let store = try TestStore()
        let old = store.garment("Old", bought: .daysAgo(200))
        let soon = store.garment("Soon", bought: .daysAgo(200), wornDaysAgo: [45])
        let reminders = ForgottenClothes.reminders(for: [old, soon], days: 60)

        #expect(reminders.map(\.garmentID) == [old.id, soon.id])
        for reminder in reminders {
            #expect(Calendar.current.component(.weekday, from: reminder.date) == 7)
            #expect(reminder.date > .now)
        }
    }

    @Test("No reminders when everything gets worn")
    func noReminders() throws {
        let store = try TestStore()
        #expect(ForgottenClothes.reminders(for: [store.garment(wornDaysAgo: [0])], days: 60).isEmpty)
    }
}
