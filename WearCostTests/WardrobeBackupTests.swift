import Foundation
import SwiftData
import Testing
@testable import WearCost

@MainActor
@Suite("Backup")
struct WardrobeBackupTests {
    private func filledStore() throws -> TestStore {
        let store = try TestStore()
        let shirt = store.garment("Oxford, White", price: 65.5, wornDaysAgo: [1, 8, 15])
        shirt.imageData = Data([0xFF, 0x00, 0x7F])
        let boots = store.garment("Boots", category: .footwear, price: 220, wornDaysAgo: [1])
        let coat = store.garment("Coat", category: .outerwear, price: 300, wornDaysAgo: [40])
        coat.leaveWardrobe(.sold, on: .daysAgo(5), salePrice: 120)
        boots.snoozedUntil = .daysAgo(-30)
        store.context.insert(CareExpense(kind: .repair, amount: 45, date: .daysAgo(20), note: "New soles", item: boots))
        store.context.insert(SavedOutfit(name: "Work", occasion: "Work", lastWorn: .daysAgo(1), notes: "Sharp", items: [shirt, boots]))
        let trip = Trip(
            destination: "Lisbon",
            startDate: .daysAgo(-10),
            endDate: .daysAgo(-14),
            latitude: 38.7,
            longitude: -9.1,
            weather: TripWeather(highFahrenheit: 60, lowFahrenheit: 50, isRainy: true, isForecast: true)
        )
        store.context.insert(trip)
        trip.items = [boots]
        trip.packedItemIDs = [boots.id]
        trip.extras = [PackingExtra(name: "Charger", isPacked: true)]
        try store.context.save()
        return store
    }

    /// Fetched garments come back in no particular order, so outfit members are compared sorted.
    private func snapshot(_ store: TestStore) throws -> WardrobeBackup {
        var backup = try WardrobeBackup(from: store.context)
        backup.createdAt = .distantPast
        for index in backup.outfits.indices {
            backup.outfits[index].garmentIDs.sort { $0.uuidString < $1.uuidString }
        }
        return backup
    }

    @Test("A backup written to a file and restored into an empty wardrobe is identical")
    func roundTrip() throws {
        let original = try filledStore()
        let file = try WardrobeBackup(from: original.context).encoded()

        let fresh = try TestStore()
        let result = try WardrobeBackup(fileData: file).restore(into: fresh.context, mode: .replace)

        #expect(result == .init(garmentsAdded: 3, wearsAdded: 5, careCostsAdded: 1, outfitsAdded: 1, tripsAdded: 1))
        #expect(try snapshot(fresh) == snapshot(original))
    }

    @Test("Adding what's missing keeps newer edits, garments and wears")
    func merge() throws {
        let store = try filledStore()
        let backup = try WardrobeBackup(from: store.context)

        let items = try store.context.fetch(FetchDescriptor<WardrobeItem>())
        let boots = try #require(items.first { $0.name == "Boots" })
        let shirt = try #require(items.first { $0.name.hasPrefix("Oxford") })
        boots.name = "Resoled Boots"
        store.context.insert(WearLog(item: boots))
        store.context.delete(shirt)
        store.garment("New Scarf", category: .accessories)

        let result = try backup.restore(into: store.context, mode: .merge)

        #expect(result == .init(garmentsAdded: 1, wearsAdded: 3, outfitsAdded: 0))
        let names = try store.context.fetch(FetchDescriptor<WardrobeItem>()).map(\.name).sorted()
        #expect(names == ["Coat", "New Scarf", "Oxford, White", "Resoled Boots"])
        #expect(boots.totalWears == 2)
    }

    @Test("Merging the same backup twice adds nothing")
    func mergeTwice() throws {
        let store = try filledStore()
        let backup = try WardrobeBackup(from: store.context)
        #expect(try backup.restore(into: store.context, mode: .merge) == .init())
    }

    @Test("Replacing removes what isn't in the backup and reverts edits")
    func replace() throws {
        let store = try filledStore()
        let before = try snapshot(store)

        let items = try store.context.fetch(FetchDescriptor<WardrobeItem>())
        let boots = try #require(items.first { $0.name == "Boots" })
        boots.name = "Changed"
        store.context.insert(WearLog(item: boots))
        store.garment("New Scarf", wornDaysAgo: [0])
        _ = try before.restore(into: store.context, mode: .replace)

        #expect(try snapshot(store) == before)
    }

    @Test("Files that aren't backups, and newer ones, are refused with a reason")
    func unreadable() throws {
        #expect(throws: WardrobeBackup.ReadError.notABackup) {
            try WardrobeBackup(fileData: Data("hello".utf8))
        }

        var newer = WardrobeBackup(currencyCode: "USD", garments: [], outfits: [])
        newer.version = WardrobeBackup.currentVersion + 1
        let file = try newer.encoded()
        #expect(throws: WardrobeBackup.ReadError.tooNew) {
            try WardrobeBackup(fileData: file)
        }
    }

    @Test("Spreadsheet quotes names with commas and uses plain numbers")
    func csv() throws {
        let store = try TestStore()
        let item = store.garment("Shirt, \"Blue\"", price: 1250.5, wornDaysAgo: [0, 1])
        let lines = WardrobeSpreadsheet.csv(for: [item], currencyCode: "INR").components(separatedBy: "\r\n")

        #expect(lines[0].hasPrefix("Name,Category,Price"))
        #expect(lines[1].hasPrefix("\"Shirt, \"\"Blue\"\"\",Tops,1250.50,0.00,INR,"))
        #expect(lines[1].contains(",2,625.25,"))
    }
}
