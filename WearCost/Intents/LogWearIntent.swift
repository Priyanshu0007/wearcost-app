import AppIntents
import SwiftData
import Foundation

/// A garment as Siri and Shortcuts see it, so people pick it by name.
struct GarmentEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Garment"
    static let defaultQuery = GarmentQuery()

    let id: UUID
    let name: String
    let category: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(category)")
    }

    @MainActor
    init(_ item: WardrobeItem) {
        id = item.id
        name = item.name
        category = item.category
    }
}

struct GarmentQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [GarmentEntity] {
        try allItems().filter { identifiers.contains($0.id) }.map { GarmentEntity($0) }
    }

    @MainActor
    func entities(matching string: String) async throws -> [GarmentEntity] {
        try allItems().filter { $0.name.localizedCaseInsensitiveContains(string) }.map { GarmentEntity($0) }
    }

    @MainActor
    func suggestedEntities() async throws -> [GarmentEntity] {
        try allItems().map { GarmentEntity($0) }
    }

    @MainActor
    private func allItems() throws -> [WardrobeItem] {
        try WearCostStore.container.mainContext.fetch(
            FetchDescriptor(predicate: WardrobeItem.inWardrobe, sortBy: [SortDescriptor(\.name)])
        )
    }
}

struct LogWearIntent: AppIntent {
    static let title: LocalizedStringResource = "Log a Wear"
    static let description = IntentDescription("Adds one wear to a garment in your wardrobe.")

    @Parameter(title: "Garment")
    var garment: GarmentEntity

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let context = WearCostStore.container.mainContext
        let garmentID = garment.id
        var descriptor = FetchDescriptor<WardrobeItem>(predicate: #Predicate { $0.id == garmentID })
        descriptor.fetchLimit = 1

        guard let item = try context.fetch(descriptor).first, item.isInWardrobe else {
            return .result(dialog: "That garment is no longer in your wardrobe.")
        }

        context.insert(WearLog(loggedAt: Date(), item: item))
        try context.save()

        return .result(dialog: "Logged. \(item.name) is now \(CurrencyManager.shared.format(item.costPerWear)) per wear.")
    }
}

struct WearCostShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LogWearIntent(),
            phrases: [
                "Log wear in \(.applicationName)",
                "Log a garment in \(.applicationName)"
            ],
            shortTitle: "Log Wear",
            systemImageName: "plus.circle.fill"
        )
    }
}
