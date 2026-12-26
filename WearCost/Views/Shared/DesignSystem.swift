import SwiftUI
import UIKit

// MARK: - Color Tokens

extension Color {
    /// Tier colors are darkened in light mode so they stay readable as text, not just as dots.
    static let tierHigh = adaptive(light: 0x1C7C3B, dark: 0x3DD565)
    static let tierModerate = adaptive(light: 0xAD5200, dark: 0xFFA636)
    static let tierLow = adaptive(light: 0xC4262E, dark: 0xFF6F67)

    /// Accent for filled controls: deeper than the dark-mode tint, so white labels keep 4.5:1 contrast.
    static let accentFill = adaptive(light: 0x0E7073, dark: 0x1B8381)

    private static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }
}

// MARK: - Card Surface

extension View {
    /// The one card surface used across the app.
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
    }
}

/// Card that opens another screen: an icon, a title, one line of detail and a chevron.
struct DisclosureCard<Destination: View>: View {
    let icon: String
    let title: String
    let detail: String
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: destination) {
            DisclosureCardLabel(icon: icon, title: title, detail: detail)
        }
        .buttonStyle(.plain)
    }
}

/// The look of a `DisclosureCard`, for buttons that open a sheet.
struct DisclosureCardLabel: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 40, height: 40)
                .background(Color.accentColor.opacity(0.12), in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading)
        .card(padding: 12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Buttons

/// Full-width filled action.
struct PrimaryActionButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 52)
            .padding(.horizontal, 12)
            .foregroundStyle(isEnabled ? AnyShapeStyle(.white) : AnyShapeStyle(.secondary))
            .background(
                isEnabled ? Color.accentFill : Color(uiColor: .tertiarySystemFill),
                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
            )
            .pressFeedback(configuration.isPressed)
    }
}

/// Tinted companion to the primary action.
struct TintedActionButtonStyle: ButtonStyle {
    var minHeight: CGFloat = 44
    var fillsWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: minHeight)
            .padding(.horizontal, 14)
            .foregroundStyle(Color.accentColor)
            .background(
                Color.accentColor.opacity(0.12),
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .pressFeedback(configuration.isPressed)
    }
}

private struct PressFeedback: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool

    func body(content: Content) -> some View {
        content
            .contentShape(Rectangle())
            .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
            .opacity(isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.15), value: isPressed)
    }
}

extension View {
    fileprivate func pressFeedback(_ isPressed: Bool) -> some View {
        modifier(PressFeedback(isPressed: isPressed))
    }
}

// MARK: - Filter Chip

/// Selectable pill used by every horizontal filter row.
struct FilterChip: View {
    let title: String
    var icon: Image? = nil
    var count: Int? = nil
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    icon
                        .font(.caption)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.footnote.weight(.semibold))
                if let count {
                    Text("\(count)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(isSelected ? AnyShapeStyle(.white.opacity(0.85)) : AnyShapeStyle(.secondary))
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(isSelected ? .white : .primary)
            .background(
                isSelected ? Color.accentFill : Color(uiColor: .secondarySystemGroupedBackground),
                in: Capsule()
            )
            // Visual height is 36pt; the hit area reaches 44pt.
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .animation(.easeOut(duration: 0.18), value: isSelected)
    }
}

/// "All" plus one chip per garment category.
struct CategoryFilterBar: View {
    let items: [WardrobeItem]
    @Binding var selection: String?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", count: items.count, isSelected: selection == nil) {
                    selection = nil
                }

                ForEach(GarmentCategory.allCases) { category in
                    let count = items.filter { $0.category == category.rawValue }.count
                    if count > 0 || selection == category.rawValue {
                        FilterChip(
                            title: category.rawValue,
                            icon: category.icon,
                            count: count,
                            isSelected: selection == category.rawValue
                        ) {
                            selection = selection == category.rawValue ? nil : category.rawValue
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

// MARK: - Metric

/// Lays metrics out side by side, or stacked at accessibility text sizes so amounts are never cut off.
struct MetricRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder let content: Content

    var body: some View {
        let isStacked = dynamicTypeSize.isAccessibilitySize
        let layout = isStacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))

        layout {
            Group(subviews: content) { metrics in
                ForEach(metrics) { metric in
                    if !isStacked, metric.id != metrics.first?.id {
                        Divider().frame(height: 32)
                    }
                    metric
                }
            }
        }
    }
}

/// Small label over a prominent number.
struct MetricView: View {
    let label: String
    let value: String
    var valueColor: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(.title3, design: .rounded, weight: .bold))
                .foregroundStyle(valueColor)
                .contentTransition(.numericText())
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Garment Rows

/// A garment with its wears as a share of the most worn one in the list.
struct WearRankRow: View {
    let item: WardrobeItem
    let wears: Int
    let maxWears: Int

    var body: some View {
        HStack(spacing: 12) {
            GarmentTile(item: item, height: 40, width: 40, cornerRadius: 8)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline) {
                    Text(item.name)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(2)
                    Spacer(minLength: 8)
                    Text(wears.counted("wear"))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                ShareBar(fraction: Double(wears) / Double(maxWears), color: item.utilityTier.color)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// One finding about a garment, on its own card.
struct InsightRow: View {
    let item: WardrobeItem
    let title: String
    let detail: String

    var body: some View {
        HStack(spacing: 12) {
            GarmentTile(item: item, height: 52, width: 52, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .card(padding: 12)
        .accessibilityElement(children: .combine)
    }
}

/// Horizontal bar showing a share of the largest value in its list.
struct ShareBar: View {
    let fraction: Double
    let color: Color

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(uiColor: .tertiarySystemFill))
                Capsule()
                    .fill(color)
                    .frame(width: fraction > 0 ? max(6, geo.size.width * min(1, fraction)) : 0)
            }
        }
        .frame(height: 6)
        .accessibilityHidden(true)
    }
}

// MARK: - Tier Row

/// A utility tier with its price range, and optionally how many garments are in it.
struct TierRow: View {
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let tier: CPWUtilityTier
    var count: Int?

    init(tier: CPWUtilityTier, count: Int? = nil) {
        self.tier = tier
        self.count = count
    }

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 8))

        HStack(spacing: 10) {
            Circle()
                .fill(tier.color)
                .frame(width: 8, height: 8)
            layout {
                Text(tier.rawValue)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(thresholdManager.thresholdDescription(for: tier))
                    .foregroundStyle(.secondary)
                    .layoutPriority(1)
            }
            if let count {
                Text("\(count)")
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .frame(minWidth: 24, alignment: .trailing)
            }
        }
        .font(.subheadline)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Selection Mark

struct SelectionMark: View {
    let isSelected: Bool

    var body: some View {
        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
            .font(.title3)
            .symbolRenderingMode(.palette)
            .foregroundStyle(
                isSelected ? AnyShapeStyle(.white) : AnyShapeStyle(.tertiary),
                isSelected ? AnyShapeStyle(Color.accentFill) : AnyShapeStyle(.clear)
            )
            .accessibilityHidden(true)
    }
}

// MARK: - Garment Artwork

/// Decodes garment photos once, at display size, instead of on every redraw.
@MainActor
enum GarmentImageCache {
    struct Entry {
        let image: UIImage
        /// Cutouts have transparent corners and are fitted; full photos fill their tile.
        let isCutout: Bool
    }

    private final class Box {
        let entry: Entry
        init(_ entry: Entry) { self.entry = entry }
    }

    private static let cache: NSCache<NSString, Box> = {
        let cache = NSCache<NSString, Box>()
        cache.countLimit = 200
        return cache
    }()

    static func entry(for item: WardrobeItem, maxPixelSize: Int) -> Entry? {
        guard let data = item.imageData else { return nil }

        let key = "\(item.id.uuidString)-\(data.count)-\(maxPixelSize)" as NSString
        if let hit = cache.object(forKey: key) { return hit.entry }

        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }

        let entry = Entry(image: UIImage(cgImage: cgImage), isCutout: hasTransparentCorner(cgImage))
        cache.setObject(Box(entry), forKey: key)
        return entry
    }

    private static func hasTransparentCorner(_ image: CGImage) -> Bool {
        let side = 8
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress,
                width: side,
                height: side,
                bitsPerComponent: 8,
                bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return false }

        let last = side - 1
        return [(0, 0), (last, 0), (0, last), (last, last)].contains { x, y in
            pixels[(y * side + x) * 4 + 3] < 200
        }
    }
}

/// Garment photo on a quiet tile, falling back to the category symbol.
struct GarmentTile: View {
    let item: WardrobeItem
    var height: CGFloat
    var width: CGFloat? = nil
    var cornerRadius: CGFloat = 12

    var body: some View {
        let entry = GarmentImageCache.entry(for: item, maxPixelSize: height > 200 ? 1200 : 480)
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)

        ZStack {
            if let entry {
                Color(uiColor: .tertiarySystemGroupedBackground)
                    .overlay {
                        if entry.isCutout {
                            Image(uiImage: entry.image)
                                .resizable()
                                .scaledToFit()
                                .padding(height * 0.08)
                        } else {
                            Image(uiImage: entry.image)
                                .resizable()
                                .scaledToFill()
                        }
                    }
            } else {
                item.garmentCategory.color.opacity(0.12)
                    .overlay {
                        item.garmentCategory.icon
                            .font(.system(size: height * 0.36))
                            .foregroundStyle(item.garmentCategory.color)
                    }
            }
        }
        .frame(width: width, height: height)
        .frame(maxWidth: width == nil ? .infinity : nil)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// Garment tile with a checkmark, used wherever pieces are picked for an outfit.
struct GarmentSelectCard: View {
    @ObservedObject private var currencyManager = CurrencyManager.shared
    let item: WardrobeItem
    let isSelected: Bool
    var isScanned = false
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                GarmentTile(item: item, height: 104)
                    .overlay(alignment: .topTrailing) {
                        SelectionMark(isSelected: isSelected)
                            .padding(6)
                    }
                    .overlay(alignment: .topLeading) {
                        if isScanned {
                            Image(systemName: "sparkles")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.accentColor)
                                .padding(6)
                                .background(.regularMaterial, in: Circle())
                                .padding(6)
                        }
                    }

                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text(currencyManager.format(item.costPerWear))
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(item.utilityTier.color)
                }
                .lineLimit(1)
                .padding(.horizontal, 2)
            }
            .padding(8)
            .background(
                Color(uiColor: .secondarySystemGroupedBackground),
                in: RoundedRectangle(cornerRadius: 18, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.easeOut(duration: 0.15), value: isSelected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(item.name), \(currencyManager.format(item.costPerWear)) per wear\(isScanned ? ", found in photo" : "")")
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: - Weather Credit

/// Open-Meteo's licence asks for this wherever its forecast is shown.
struct WeatherCredit: View {
    var body: some View {
        Link("Weather data by Open-Meteo.com", destination: OpenMeteo.creditURL)
            .font(.caption)
            // Not the hierarchical style, which fades twice in a form footer.
            .foregroundStyle(Color.secondary)
            // Reaches a 44pt hit area without pushing the text around it apart.
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .padding(.vertical, -14)
    }
}

// MARK: - Input Parsing

enum PriceInput {
    /// Parses what the decimal pad produces in the user's locale, also accepting "." and "," interchangeably.
    static func parse(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        let value = formatter.number(from: trimmed)?.doubleValue
            ?? Double(trimmed.replacingOccurrences(of: ",", with: "."))

        guard let value, value.isFinite, value >= 0 else { return nil }
        return value
    }
}

extension Int {
    /// "1 piece", "3 pieces"
    func counted(_ singular: String, plural: String? = nil) -> String {
        "\(self) \(self == 1 ? singular : plural ?? singular + "s")"
    }
}
