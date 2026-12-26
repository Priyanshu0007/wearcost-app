import Foundation
import SwiftData

/// How a garment left the wardrobe. It keeps its history, but can't be worn, styled or added to outfits any more.
enum GarmentExit: String, CaseIterable, Identifiable {
    case sold = "Sold"
    case donated = "Donated"

    var id: String { rawValue }
}

extension WardrobeItem {
    /// Garments still owned. Screens that log, style or plan use this filter; history uses everything.
    static var inWardrobe: Predicate<WardrobeItem> {
        #Predicate { $0.exitReason == nil }
    }

    static var pastGarments: Predicate<WardrobeItem> {
        #Predicate { $0.exitReason != nil }
    }

    var exit: GarmentExit? {
        exitReason.flatMap(GarmentExit.init)
    }

    var isInWardrobe: Bool { exitReason == nil }

    func leaveWardrobe(_ exit: GarmentExit, on date: Date, salePrice: Double?) {
        exitReason = exit.rawValue
        exitDate = date
        self.salePrice = exit == .sold ? salePrice : nil
    }

    func returnToWardrobe() {
        exitReason = nil
        exitDate = nil
        salePrice = nil
    }
}
