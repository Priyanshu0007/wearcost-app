import SwiftUI

/// The picture people share: the year's wears, and its most worn pieces standing on their wear counts.
/// It leaves out what anything cost. Drawn at a fixed size, so it looks the same whatever the device's settings.
struct YearShareCard: View {
    static let size = CGSize(width: 360, height: 450)

    let review: YearInReview

    private let columnWidth: CGFloat = 56

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("My \(String(review.year)) in wear")
                Spacer()
                Text("WearCost")
                    .opacity(0.75)
            }
            .font(.system(size: 17, weight: .semibold, design: .rounded))

            Text(review.wears.formatted())
                .font(.system(size: 92, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .padding(.top, 14)

            Text(caption)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .opacity(0.85)
                .padding(.top, -8)

            Spacer(minLength: 0)

            HStack(alignment: .bottom, spacing: 8) {
                ForEach(review.mostWorn) { piece in
                    column(piece)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .foregroundStyle(.white)
        .padding([.horizontal, .top], 24)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.accentFill)
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }

    private var caption: String {
        let wears = review.wears == 1 ? "wear" : "wears"
        return "\(wears) from \(review.pieces.count.counted("piece")) over \(review.daysLogged.counted("day"))"
    }

    private func column(_ piece: YearInReview.WornPiece) -> some View {
        let share = Double(piece.wears) / Double(max(1, review.mostWorn.first?.wears ?? 1))

        return VStack(spacing: 8) {
            GarmentTile(item: piece.item, height: columnWidth, width: columnWidth, cornerRadius: 14)
                .background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

            Text(piece.wears.formatted())
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 8)
                .frame(width: columnWidth, height: 36 + 104 * share, alignment: .top)
                .background(
                    .white.opacity(0.2),
                    in: UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous)
                )
        }
    }

    /// Three times the design size: 1080 by 1350 pixels.
    func render() -> UIImage? {
        let renderer = ImageRenderer(content: self)
        renderer.scale = 3
        renderer.isOpaque = true
        return renderer.uiImage
    }
}
