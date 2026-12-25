import Foundation
import SwiftUI
import UIKit
import FoundationModels
import Vision

// MARK: - Generable Types for Apple AI FoundationModels

/// Properties are generated in order: naming the subject first grounds the yes/no answer.
@Generable
struct PhotoSubjectCheck {
    @Guide(description: "What the photo shows, in under eight words")
    var subject: String

    @Guide(description: "True only if clothing, shoes or a dressed person is clearly visible. False for landscapes, plants, food, animals, buildings and other objects.")
    var showsClothing: Bool
}

@Generable
struct DetectedOutfitAnalysis {
    @Guide(description: "A short, stylish summary of the outfit, e.g. 'Casual Streetwear' or 'Classic Navy Blazer & White Chinos'")
    var outfitSummary: String

    // Without a maximum the model can keep inventing entries for a photo with no clothes in it.
    @Guide(description: "Distinct garments, shoes, or accessories clearly visible in the photo, each listed once. Empty if there is no clothing.", .maximumCount(8))
    var detectedGarments: [DetectedGarment]
}

@Generable
struct DetectedGarment {
    @Guide(description: "Garment category: Tops, Bottoms, Footwear, Outerwear, or Accessories")
    var category: String

    @Guide(description: "Clear descriptive name of the garment, e.g. 'White Oxford Shirt', 'Dark Slim Chinos', 'White Leather Sneakers'")
    var name: String

    @Guide(description: "Dominant color of the garment")
    var color: String

    @Guide(description: "UUID string of the matching candidate wardrobe item if closely matched, otherwise empty string")
    var matchedCandidateId: String
}

@Generable
struct DetectedSingleGarmentAnalysis {
    @Guide(description: "A concise, stylish name for the garment, e.g. 'Raw Denim Jacket', 'Oversized Linen Shirt', 'Navy Chinos', 'Leather Chelsea Boots'")
    var name: String

    @Guide(description: "Garment category: Tops, Bottoms, Footwear, Outerwear, or Accessories")
    var category: String

    @Guide(description: "Dominant color of the garment, e.g. 'Blue', 'Black', 'White', 'Beige'")
    var color: String
}

public struct DetectedSingleGarmentResult: Equatable {
    public var name: String
    public var category: GarmentCategory
    public var color: String
    public var source: String

    public init(name: String, category: GarmentCategory, color: String = "", source: String = "Apple Foundation Models") {
        self.name = name
        self.category = category
        self.color = color
        self.source = source
    }
}

// MARK: - App-facing Identified Outfit Models

struct IdentifiedGarment: Identifiable, Hashable {
    let id: UUID
    var category: GarmentCategory
    var name: String
    var color: String
    var matchedWardrobeItemID: UUID?
    var isSelected: Bool
    /// Price for pieces that get added to the wardrobe, as typed by the user.
    var priceText: String = ""

    init(
        id: UUID = UUID(),
        category: GarmentCategory,
        name: String,
        color: String,
        matchedWardrobeItemID: UUID? = nil,
        isSelected: Bool = true
    ) {
        self.id = id
        self.category = category
        self.name = name
        self.color = color
        self.matchedWardrobeItemID = matchedWardrobeItemID
        self.isSelected = isSelected
    }
}

struct IdentifiedOutfitResult {
    var summary: String
    var garments: [IdentifiedGarment]
}

// MARK: - Outfit Analysis Service

@MainActor
final class OutfitAnalysisService {
    static let shared = OutfitAnalysisService()

    private init() {}

    /// Analyzes a single garment photo using Apple AI FoundationModels (LanguageModelSession)
    /// or on-device Vision classification fallback to detect item name and category.
    func analyzeSingleGarment(image: UIImage) async -> DetectedSingleGarmentResult {
        // 1. Try on-device FoundationModels if available
        if SystemLanguageModel.default.isAvailable {
            do {
                if let result = try await runSingleGarmentFoundationModelInference(image: image) {
                    return result
                }
            } catch {
                print("FoundationModels single garment inference error: \(error). Falling back to Vision.")
            }
        }

        // 2. Intelligent Vision fallback
        return await runSingleGarmentVisionFallback(image: image)
    }

    private func runSingleGarmentFoundationModelInference(
        image: UIImage
    ) async throws -> DetectedSingleGarmentResult? {
        guard let cgImage = image.cgImage else { return nil }

        let instructions = """
        You are an expert personal stylist and wardrobe recognition AI.
        Examine this garment photo closely.
        Provide a concise, stylish name for this individual garment (e.g., 'Raw Denim Jacket', 'Oversized Linen Shirt', 'Navy Tailored Trousers', 'White Canvas Sneakers') and identify its category (Tops, Bottoms, Footwear, Outerwear, Accessories) and dominant color.
        """

        let session = LanguageModelSession(instructions: instructions)

        let prompt = Prompt {
            """
            Analyze this single garment image and determine its name, category, and color.
            """
            Attachment(cgImage, orientation: image.cgOrientation)
        }

        let response = try await session.respond(
            to: prompt,
            generating: DetectedSingleGarmentAnalysis.self,
            options: GenerationOptions(maximumResponseTokens: 200)
        )

        let analysis = response.content
        let cat = GarmentCategory(rawValue: analysis.category) ?? parseCategory(from: analysis.category)
        let trimmedName = analysis.name.trimmingCharacters(in: .whitespacesAndNewlines)

        return DetectedSingleGarmentResult(
            name: trimmedName.isEmpty ? "New garment" : trimmedName,
            category: cat,
            color: analysis.color,
            source: "Apple Foundation Models"
        )
    }

    private func runSingleGarmentVisionFallback(image: UIImage) async -> DetectedSingleGarmentResult {
        let visionLabels = await classifyImageWithVision(image: image)
        let dominantColor = detectDominantColor(in: image)

        let detected = visionLabels.lazy.compactMap { self.garment(fromLabel: $0) }.first
        let detectedTitle = detected?.name ?? "Garment"

        let fullName = dominantColor.isEmpty ? detectedTitle : "\(dominantColor) \(detectedTitle)"

        return DetectedSingleGarmentResult(
            name: fullName,
            category: detected?.category ?? .tops,
            color: dominantColor,
            source: "On-device Vision"
        )
    }

    private func detectDominantColor(in image: UIImage) -> String {
        guard let cgImage = image.cgImage else { return "" }
        let width = 20
        let height = 20
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        var rawData = [UInt8](repeating: 0, count: width * height * 4)
        guard let context = CGContext(
            data: &rawData,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return "" }

        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var totalR: Double = 0
        var totalG: Double = 0
        var totalB: Double = 0
        var validPixelCount: Double = 0

        for i in stride(from: 0, to: rawData.count, by: 4) {
            let a = Double(rawData[i + 3])
            if a > 80 { // Ignore transparent pixels
                totalR += Double(rawData[i])
                totalG += Double(rawData[i + 1])
                totalB += Double(rawData[i + 2])
                validPixelCount += 1
            }
        }

        guard validPixelCount > 0 else { return "" }

        let r = totalR / validPixelCount
        let g = totalG / validPixelCount
        let b = totalB / validPixelCount

        var hue: CGFloat = 0, saturation: CGFloat = 0, value: CGFloat = 0
        UIColor(red: r / 255, green: g / 255, blue: b / 255, alpha: 1)
            .getHue(&hue, saturation: &saturation, brightness: &value, alpha: nil)
        let degrees = hue * 360

        if value < 0.18 { return "Black" }
        if saturation < 0.12 {
            if value > 0.86 { return "White" }
            return value > 0.55 ? "Light Gray" : "Charcoal"
        }

        switch degrees {
        case ..<18, 345...:
            return value < 0.5 ? "Burgundy" : "Red"
        case 18..<48:
            if saturation < 0.45 && value > 0.6 { return "Beige" }
            return value < 0.65 ? "Brown" : "Orange"
        case 48..<70:
            return value < 0.55 ? "Olive Green" : "Yellow"
        case 70..<170:
            return value < 0.45 ? "Olive Green" : "Green"
        case 170..<200:
            return "Teal"
        case 200..<260:
            return value < 0.45 ? "Navy Blue" : "Blue"
        case 260..<300:
            return "Purple"
        default:
            return "Pink"
        }
    }

    /// Analyzes an outfit photo using Apple AI FoundationModels (LanguageModelSession)
    /// and matches detected garments against the user's wardrobe items.
    func analyzeOutfit(
        image: UIImage,
        wardrobeItems: [WardrobeItem]
    ) async -> IdentifiedOutfitResult {
        // 1. Try on-device FoundationModels if available
        if SystemLanguageModel.default.isAvailable {
            do {
                let aiResult = try await runFoundationModelInference(
                    image: image,
                    wardrobeItems: wardrobeItems
                )
                return aiResult
            } catch {
                print("FoundationModels inference error: \(error). Falling back to smart Vision analysis.")
            }
        }

        // 2. Intelligent fallback (Vision classification + wardrobe matching)
        return await runSmartFallbackAnalysis(image: image, wardrobeItems: wardrobeItems)
    }

    // MARK: - Apple AI FoundationModels Engine

    private func runFoundationModelInference(
        image: UIImage,
        wardrobeItems: [WardrobeItem]
    ) async throws -> IdentifiedOutfitResult {
        guard let cgImage = image.cgImage else {
            throw NSError(domain: "OutfitAnalysisService", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid CGImage"])
        }

        // Asked on its own: next to a list of wardrobe pieces the model "finds" them in any photo.
        guard try await showsClothing(cgImage, orientation: image.cgOrientation) else {
            return IdentifiedOutfitResult(summary: "", garments: [])
        }

        // Build candidate list string
        var candidateListText = ""
        if !wardrobeItems.isEmpty {
            candidateListText = wardrobeItems.map { item in
                "- ID: \(item.id.uuidString) | Category: \(item.category) | Name: \(item.name)"
            }.joined(separator: "\n")
        }

        let instructions = """
        You are an expert personal stylist and wardrobe recognition AI.
        Carefully examine the person's outfit in the provided photo.
        Identify all distinct items of clothing they are wearing (tops, bottoms, footwear, outerwear, accessories).
        Only list clothing you can actually see. If the photo shows no clothing, return an empty list.
        If the user has candidate items in their wardrobe, match a detected piece to a candidate ID only when type and color both agree.
        """

        let session = LanguageModelSession(instructions: instructions)

        let prompt = Prompt {
            """
            Analyze the outfit worn in this photo.
            Existing candidate wardrobe items:
            \(candidateListText.isEmpty ? "None yet." : candidateListText)

            Identify each distinct garment or accessory worn by the user.
            """
            Attachment(cgImage, orientation: image.cgOrientation)
        }

        let response = try await session.respond(
            to: prompt,
            generating: DetectedOutfitAnalysis.self,
            options: GenerationOptions(maximumResponseTokens: 1000)
        )

        let analysis = response.content
        var identifiedGarments: [IdentifiedGarment] = []

        for piece in analysis.detectedGarments {
            let cat = GarmentCategory(rawValue: piece.category) ?? parseCategory(from: piece.category)

            // Attempt matching to existing wardrobe item
            var matchedID: UUID? = nil
            if !piece.matchedCandidateId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               let uuid = UUID(uuidString: piece.matchedCandidateId.trimmingCharacters(in: .whitespacesAndNewlines)),
               wardrobeItems.contains(where: { $0.id == uuid }) {
                matchedID = uuid
            } else {
                // Secondary heuristic match by name & category
                if let bestMatch = wardrobeItems.first(where: { item in
                    item.category == cat.rawValue &&
                    (item.name.localizedCaseInsensitiveContains(piece.name) ||
                     piece.name.localizedCaseInsensitiveContains(item.name))
                }) {
                    matchedID = bestMatch.id
                }
            }

            // The same piece listed twice would be logged or added twice.
            let isRepeat = identifiedGarments.contains { existing in
                if let matchedID { return existing.matchedWardrobeItemID == matchedID }
                return existing.category == cat && existing.name.localizedCaseInsensitiveCompare(piece.name) == .orderedSame
            }
            if isRepeat { continue }

            let garment = IdentifiedGarment(
                category: cat,
                name: piece.name,
                color: piece.color,
                matchedWardrobeItemID: matchedID,
                isSelected: true
            )
            identifiedGarments.append(garment)
        }

        let summary = analysis.outfitSummary.isEmpty ? "Today's Outfit" : analysis.outfitSummary

        return IdentifiedOutfitResult(
            summary: summary,
            garments: identifiedGarments
        )
    }

    private func showsClothing(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) async throws -> Bool {
        let session = LanguageModelSession(instructions: "Describe photos accurately. Only report what is visible.")
        let prompt = Prompt {
            "What does this photo show, and is any clothing visible in it?"
            Attachment(cgImage, orientation: orientation)
        }
        let response = try await session.respond(
            to: prompt,
            generating: PhotoSubjectCheck.self,
            options: GenerationOptions(maximumResponseTokens: 80)
        )
        return response.content.showsClothing
    }

    // MARK: - Smart Heuristic & Vision Fallback

    private func runSmartFallbackAnalysis(
        image: UIImage,
        wardrobeItems: [WardrobeItem]
    ) async -> IdentifiedOutfitResult {
        let labels = await classifyImageWithVision(image: image)
        guard !labels.isEmpty else {
            return IdentifiedOutfitResult(summary: "", garments: [])
        }

        // Turn labels into garments, one per category, and link a wardrobe piece only when its name backs it up.
        var garments: [IdentifiedGarment] = []
        for label in labels {
            guard let detected = garment(fromLabel: label),
                  !garments.contains(where: { $0.category == detected.category }) else { continue }

            let words = detected.keywords
            let match = wardrobeItems.first { item in
                item.category == detected.category.rawValue
                    && words.contains { item.name.localizedCaseInsensitiveContains($0) }
            }

            garments.append(
                IdentifiedGarment(
                    category: detected.category,
                    name: match?.name ?? detected.name,
                    color: "",
                    matchedWardrobeItemID: match?.id
                )
            )
        }

        return IdentifiedOutfitResult(summary: "Pieces found in your photo", garments: garments)
    }

    private func garment(fromLabel label: String) -> (category: GarmentCategory, name: String, keywords: [String])? {
        let words = Set(label.split(whereSeparator: { !$0.isLetter }).map(String.init))
        let table: [(labels: Set<String>, category: GarmentCategory, name: String, keywords: [String])] = [
            (["jacket", "coat", "blazer", "parka", "cardigan", "vest", "overcoat", "raincoat"], .outerwear, "Jacket", ["jacket", "coat", "blazer", "parka", "cardigan"]),
            (["jeans", "denim", "trousers", "pants", "chinos", "slacks"], .bottoms, "Trousers", ["jean", "denim", "trouser", "pant", "chino"]),
            (["shorts"], .bottoms, "Shorts", ["short"]),
            (["skirt"], .bottoms, "Skirt", ["skirt"]),
            (["sneaker", "sneakers", "shoe", "shoes", "footwear"], .footwear, "Sneakers", ["sneaker", "shoe", "trainer"]),
            (["boot", "boots"], .footwear, "Boots", ["boot"]),
            (["sandal", "sandals", "loafer", "loafers"], .footwear, "Shoes", ["sandal", "loafer"]),
            (["sweater", "hoodie", "sweatshirt", "pullover"], .tops, "Sweater", ["sweater", "hoodie", "knit", "sweatshirt"]),
            (["shirt", "tshirt", "polo", "blouse", "jersey"], .tops, "Shirt", ["shirt", "tee", "polo", "blouse"]),
            (["hat", "cap", "beanie"], .accessories, "Hat", ["hat", "cap", "beanie"]),
            (["bag", "handbag", "backpack", "purse"], .accessories, "Bag", ["bag", "tote", "backpack"]),
            (["sunglasses", "eyeglasses", "scarf", "belt", "necktie"], .accessories, "Accessory", ["glasses", "scarf", "belt", "tie"])
        ]
        guard let row = table.first(where: { !$0.labels.isDisjoint(with: words) }) else { return nil }
        return (row.category, row.name, row.keywords)
    }

    /// Runs off the main actor and reads results synchronously. A completion handler is unsafe here:
    /// when Vision fails it both calls the handler and throws, which would resume a continuation twice.
    private func classifyImageWithVision(image: UIImage) async -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        let orientation = image.cgOrientation
        return await Task.detached(priority: .userInitiated) {
            Self.classify(cgImage, orientation: orientation)
        }.value
    }

    private nonisolated static func classify(_ cgImage: CGImage, orientation: CGImagePropertyOrientation) -> [String] {
        let request = VNClassifyImageRequest()
        do {
            try VNImageRequestHandler(cgImage: cgImage, orientation: orientation, options: [:]).perform([request])
        } catch {
            return []
        }
        return (request.results ?? [])
            .filter { $0.confidence > 0.1 }
            .sorted { $0.confidence > $1.confidence }
            .prefix(12)
            .map { $0.identifier.lowercased() }
    }

    private func parseCategory(from text: String) -> GarmentCategory {
        let lower = text.lowercased()
        if lower.contains("top") || lower.contains("dress") || lower.contains("shirt") || lower.contains("sweater") || lower.contains("tee") || lower.contains("hoodie") {
            return .tops
        }
        if lower.contains("bottom") || lower.contains("pant") || lower.contains("jean") || lower.contains("trouser") || lower.contains("short") || lower.contains("skirt") {
            return .bottoms
        }
        if lower.contains("shoe") || lower.contains("boot") || lower.contains("sneaker") || lower.contains("footwear") || lower.contains("loafer") {
            return .footwear
        }
        if lower.contains("jacket") || lower.contains("coat") || lower.contains("outerwear") || lower.contains("blazer") {
            return .outerwear
        }
        return .accessories
    }
}

private extension UIImage {
    var cgOrientation: CGImagePropertyOrientation {
        switch imageOrientation {
        case .up: .up
        case .down: .down
        case .left: .left
        case .right: .right
        case .upMirrored: .upMirrored
        case .downMirrored: .downMirrored
        case .leftMirrored: .leftMirrored
        case .rightMirrored: .rightMirrored
        @unknown default: .up
        }
    }
}
