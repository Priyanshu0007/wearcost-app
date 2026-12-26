import Foundation
import SwiftData

enum CareKind: String, CaseIterable, Identifiable {
    case cleaning = "Cleaning"
    case repair = "Repair"
    case alteration = "Alteration"
    case other = "Other"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .cleaning: "bubbles.and.sparkles"
        case .repair: "hammer"
        case .alteration: "scissors"
        case .other: "ellipsis.circle"
        }
    }
}

/// Money spent keeping a garment wearable. It counts towards the garment's cost per wear.
@Model
final class CareExpense {
    @Attribute(.unique) var id: UUID
    var kind: String
    var amount: Double
    var date: Date
    var note: String?
    var item: WardrobeItem?

    init(
        id: UUID = UUID(),
        kind: CareKind = .cleaning,
        amount: Double,
        date: Date = Date(),
        note: String? = nil,
        item: WardrobeItem? = nil
    ) {
        self.id = id
        self.kind = kind.rawValue
        self.amount = amount
        self.date = date
        self.note = note
        self.item = item
    }

    var careKind: CareKind { CareKind(rawValue: kind) ?? .other }
}
