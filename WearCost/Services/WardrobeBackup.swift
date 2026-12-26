import Foundation
import SwiftData
import UniformTypeIdentifiers

extension UTType {
    /// Declared in WearCost-Info.plist.
    nonisolated static let wearCostBackup = UTType(exportedAs: "app.wearcost.backup")
}

/// Everything in the wardrobe as plain values, independent of how SwiftData stores it.
///
/// Written as a binary property list, which holds photos as they are; JSON would make them a third larger.
nonisolated struct WardrobeBackup: Codable, Sendable, Equatable {
    /// Raise this only when an older app would misread the file. New optional fields don't need it.
    static let currentVersion = 1

    var version = WardrobeBackup.currentVersion
    var createdAt = Date()
    var currencyCode: String
    /// Nil while the tiers follow the currency's recommended cutoffs.
    var customTiers: Tiers?
    var garments: [Garment]
    var outfits: [Outfit]
    var trips: [PlannedTrip]?

    struct Tiers: Codable, Sendable, Equatable {
        var high: Double
        var moderate: Double
    }

    struct Garment: Codable, Sendable, Equatable {
        var id: UUID
        var name: String
        var category: String
        var purchasePrice: Double
        var datePurchased: Date
        var imageData: Data?
        var exit: Exit?
        var careExpenses: [Care]?
        var snoozedUntil: Date?
        var wears: [Wear]
    }

    struct Exit: Codable, Sendable, Equatable {
        var reason: String
        var date: Date?
        var salePrice: Double?
    }

    struct Care: Codable, Sendable, Equatable {
        var id: UUID
        var kind: String
        var amount: Double
        var date: Date
        var note: String?
    }

    struct Wear: Codable, Sendable, Equatable {
        var id: UUID
        var loggedAt: Date
    }

    struct Outfit: Codable, Sendable, Equatable {
        var id: UUID
        var name: String
        var occasion: String
        var createdAt: Date
        var lastWorn: Date?
        var notes: String?
        var garmentIDs: [UUID]
    }

    struct PlannedTrip: Codable, Sendable, Equatable {
        var id: UUID
        var destination: String
        var startDate: Date
        var endDate: Date
        var createdAt: Date
        var latitude: Double?
        var longitude: Double?
        var highFahrenheit: Double
        var lowFahrenheit: Double
        var isRainy: Bool
        var isForecast: Bool
        var followsForecast: Bool
        var garmentIDs: [UUID]
        var packedGarmentIDs: [UUID]
        var extras: [PackingExtra]
    }

    enum ReadError: LocalizedError, Equatable {
        case notABackup
        case tooNew

        var errorDescription: String? {
            switch self {
            case .notABackup: "This file isn't a WearCost backup, or it's damaged."
            case .tooNew: "This backup was made by a newer version of WearCost. Update the app, then try again."
            }
        }
    }

    var wearCount: Int { garments.reduce(0) { $0 + $1.wears.count } }

}

// MARK: - File Format

nonisolated extension WardrobeBackup {
    func encoded() throws -> Data {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(self)
    }

    init(fileData: Data) throws {
        /// Read first, so a newer file is reported as newer and not as damaged.
        struct Header: Decodable { let version: Int }

        let decoder = PropertyListDecoder()
        guard let header = try? decoder.decode(Header.self, from: fileData) else { throw ReadError.notABackup }
        guard header.version <= Self.currentVersion else { throw ReadError.tooNew }
        guard let backup = try? decoder.decode(Self.self, from: fileData) else { throw ReadError.notABackup }
        self = backup
    }
}

// MARK: - Reading the Wardrobe

extension WardrobeBackup {
    @MainActor
    init(from context: ModelContext) throws {
        let items = try context.fetch(FetchDescriptor<WardrobeItem>(sortBy: [SortDescriptor(\.name)]))
        let savedOutfits = try context.fetch(FetchDescriptor<SavedOutfit>(sortBy: [SortDescriptor(\.createdAt)]))
        let plannedTrips = try context.fetch(FetchDescriptor<Trip>(sortBy: [SortDescriptor(\.startDate)]))
        let thresholds = ThresholdManager.shared

        currencyCode = CurrencyManager.shared.selectedCurrencyCode
        customTiers = thresholds.hasUserCustomized
            ? Tiers(high: thresholds.highThreshold, moderate: thresholds.moderateThreshold)
            : nil
        garments = items.map { item in
            Garment(
                id: item.id,
                name: item.name,
                category: item.category,
                purchasePrice: item.purchasePrice,
                datePurchased: item.datePurchased,
                imageData: item.imageData,
                exit: item.exitReason.map { Exit(reason: $0, date: item.exitDate, salePrice: item.salePrice) },
                careExpenses: (item.careExpenses ?? [])
                    .map { Care(id: $0.id, kind: $0.kind, amount: $0.amount, date: $0.date, note: $0.note) }
                    .sorted { $0.date < $1.date },
                snoozedUntil: item.snoozedUntil,
                wears: (item.wearLogs ?? [])
                    .map { Wear(id: $0.id, loggedAt: $0.loggedAt) }
                    .sorted { $0.loggedAt < $1.loggedAt }
            )
        }
        outfits = savedOutfits.map { outfit in
            Outfit(
                id: outfit.id,
                name: outfit.name,
                occasion: outfit.occasion,
                createdAt: outfit.createdAt,
                lastWorn: outfit.lastWorn,
                notes: outfit.notes,
                garmentIDs: (outfit.items ?? []).map(\.id)
            )
        }
        trips = plannedTrips.map { trip in
            PlannedTrip(
                id: trip.id,
                destination: trip.destination,
                startDate: trip.startDate,
                endDate: trip.endDate,
                createdAt: trip.createdAt,
                latitude: trip.latitude,
                longitude: trip.longitude,
                highFahrenheit: trip.highFahrenheit,
                lowFahrenheit: trip.lowFahrenheit,
                isRainy: trip.isRainy,
                isForecast: trip.isForecast,
                followsForecast: trip.followsForecast,
                garmentIDs: (trip.items ?? []).map(\.id),
                packedGarmentIDs: trip.packedItemIDs,
                extras: trip.extras
            )
        }
    }
}

// MARK: - Restoring

extension WardrobeBackup {
    enum RestoreMode {
        /// Adds what's missing and leaves everything already there as it is.
        case merge
        /// Makes the wardrobe match the backup, deleting whatever isn't in it.
        case replace
    }

    struct RestoreResult: Equatable {
        var garmentsAdded = 0
        var wearsAdded = 0
        var careCostsAdded = 0
        var outfitsAdded = 0
        var tripsAdded = 0

        /// "2 garments and 40 wears", leaving out what didn't change.
        @MainActor
        var summary: String {
            [
                (garmentsAdded, "garment"),
                (wearsAdded, "wear"),
                (careCostsAdded, "care cost"),
                (outfitsAdded, "outfit"),
                (tripsAdded, "trip")
            ]
            .filter { $0.0 > 0 }
            .map { $0.0.counted($0.1) }
            .formatted(.list(type: .and))
        }
    }

    /// All or nothing: if saving fails, the wardrobe is left as it was.
    ///
    /// Records are matched by id and updated in place. Deleting and re-inserting the same unique id in one save
    /// makes SwiftData merge the two.
    @MainActor
    func restore(into context: ModelContext, mode: RestoreMode) throws -> RestoreResult {
        do {
            let result = try apply(to: context, mode: mode)
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    @MainActor
    private func apply(to context: ModelContext, mode: RestoreMode) throws -> RestoreResult {
        var result = RestoreResult()
        var items = Self.byID(try context.fetch(FetchDescriptor<WardrobeItem>()), \.id)
        var logs = Self.byID(try context.fetch(FetchDescriptor<WearLog>()), \.id)
        var expenses = Self.byID(try context.fetch(FetchDescriptor<CareExpense>()), \.id)
        var savedOutfits = Self.byID(try context.fetch(FetchDescriptor<SavedOutfit>()), \.id)
        var plannedTrips = Self.byID(try context.fetch(FetchDescriptor<Trip>()), \.id)

        if mode == .replace {
            let garmentIDs = Set(garments.map(\.id))
            let wearIDs = Set(garments.flatMap(\.wears).map(\.id))
            let expenseIDs = Set(garments.flatMap { $0.careExpenses ?? [] }.map(\.id))
            let outfitIDs = Set(outfits.map(\.id))
            let tripIDs = Set((trips ?? []).map(\.id))
            plannedTrips.values.filter { !tripIDs.contains($0.id) }.forEach(context.delete)
            savedOutfits.values.filter { !outfitIDs.contains($0.id) }.forEach(context.delete)
            expenses.values.filter { !expenseIDs.contains($0.id) }.forEach(context.delete)
            logs.values.filter { !wearIDs.contains($0.id) }.forEach(context.delete)
            items.values.filter { !garmentIDs.contains($0.id) }.forEach(context.delete)
        }

        for garment in garments {
            let existing = items[garment.id]
            let item = existing ?? WardrobeItem(id: garment.id, name: "", category: "", purchasePrice: 0)
            if existing == nil {
                context.insert(item)
                items[garment.id] = item
                result.garmentsAdded += 1
            }
            if existing == nil || mode == .replace {
                item.name = garment.name
                item.category = garment.category
                item.purchasePrice = garment.purchasePrice
                item.datePurchased = garment.datePurchased
                item.imageData = garment.imageData
                item.exitReason = garment.exit?.reason
                item.exitDate = garment.exit?.date
                item.salePrice = garment.exit?.salePrice
                item.snoozedUntil = garment.snoozedUntil
            }

            for wear in garment.wears {
                if let log = logs[wear.id] {
                    guard mode == .replace else { continue }
                    log.loggedAt = wear.loggedAt
                    log.item = item
                } else {
                    let log = WearLog(id: wear.id, loggedAt: wear.loggedAt, item: item)
                    context.insert(log)
                    logs[wear.id] = log
                    result.wearsAdded += 1
                }
            }

            for care in garment.careExpenses ?? [] {
                if expenses[care.id] != nil, mode == .merge { continue }
                let expense = expenses[care.id] ?? CareExpense(id: care.id, amount: 0)
                if expenses[care.id] == nil {
                    context.insert(expense)
                    expenses[care.id] = expense
                    result.careCostsAdded += 1
                }
                expense.kind = care.kind
                expense.amount = care.amount
                expense.date = care.date
                expense.note = care.note
                expense.item = item
            }
        }

        for saved in outfits {
            let existing = savedOutfits[saved.id]
            if existing != nil, mode == .merge { continue }

            let outfit = existing ?? SavedOutfit(id: saved.id, name: "")
            if existing == nil {
                context.insert(outfit)
                savedOutfits[saved.id] = outfit
                result.outfitsAdded += 1
            }
            outfit.name = saved.name
            outfit.occasion = saved.occasion
            outfit.createdAt = saved.createdAt
            outfit.lastWorn = saved.lastWorn
            outfit.notes = saved.notes
            outfit.items = saved.garmentIDs.compactMap { items[$0] }
        }

        for saved in trips ?? [] {
            let existing = plannedTrips[saved.id]
            if existing != nil, mode == .merge { continue }

            let weather = TripWeather(
                highFahrenheit: saved.highFahrenheit,
                lowFahrenheit: saved.lowFahrenheit,
                isRainy: saved.isRainy,
                isForecast: saved.isForecast
            )
            let trip = existing ?? Trip(
                id: saved.id, destination: "", startDate: saved.startDate, endDate: saved.endDate, weather: weather
            )
            if existing == nil {
                context.insert(trip)
                plannedTrips[saved.id] = trip
                result.tripsAdded += 1
            }
            trip.destination = saved.destination
            trip.startDate = saved.startDate
            trip.endDate = saved.endDate
            trip.createdAt = saved.createdAt
            trip.latitude = saved.latitude
            trip.longitude = saved.longitude
            trip.weather = weather
            trip.followsForecast = saved.followsForecast
            trip.items = saved.garmentIDs.compactMap { items[$0] }
            trip.packedItemIDs = saved.packedGarmentIDs
            trip.extras = saved.extras
        }

        return result
    }

    /// Amounts mean nothing without their currency, so a full restore brings it and the tiers back too.
    @MainActor
    func restorePreferences() {
        CurrencyManager.shared.selectedCurrencyCode = currencyCode
        if let customTiers {
            ThresholdManager.shared.setCustomThresholds(high: customTiers.high, moderate: customTiers.moderate)
        } else {
            ThresholdManager.shared.resetToDefaults(for: currencyCode)
        }
    }

    private static func byID<Model>(_ models: [Model], _ id: (Model) -> UUID) -> [UUID: Model] {
        Dictionary(models.map { (id($0), $0) }, uniquingKeysWith: { first, _ in first })
    }
}

// MARK: - Spreadsheet

enum WardrobeSpreadsheet {
    /// One row per garment. Numbers and dates use fixed formats, so any spreadsheet app reads them.
    static func csv(for items: [WardrobeItem], currencyCode: String) -> String {
        let header = [
            "Name", "Category", "Price", "Care costs", "Currency", "Purchased", "Wears", "Cost per wear", "Last worn", "Status", "Sold for"
        ]
        let rows = items.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }.map { item in
            [
                item.name,
                item.category,
                amount(item.purchasePrice),
                amount(item.careCost),
                currencyCode,
                day(item.datePurchased),
                String(item.totalWears),
                amount(item.costPerWear),
                item.lastWorn.map { day($0) } ?? "",
                item.exit?.rawValue ?? "In wardrobe",
                item.salePrice.map { amount($0) } ?? ""
            ]
        }
        return ([header] + rows)
            .map { $0.map { escaped($0) }.joined(separator: ",") }
            .joined(separator: "\r\n") + "\r\n"
    }

    private static func amount(_ value: Double) -> String {
        String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func day(_ date: Date) -> String {
        date.formatted(.iso8601.year().month().day().dateSeparator(.dash))
    }

    private static func escaped(_ field: String) -> String {
        guard field.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
