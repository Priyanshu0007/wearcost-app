import SwiftUI
import SwiftData

struct WardrobeItemCardView: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.modelContext) private var modelContext
    @Bindable var item: WardrobeItem
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            GarmentTile(item: item, height: 148)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(currencyManager.format(item.costPerWear))
                        .font(.system(.body, design: .rounded, weight: .bold))
                        .foregroundStyle(item.utilityTier.color)
                        .contentTransition(.numericText(countsDown: true))
                    Text("/ wear")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .minimumScaleFactor(0.75)

                Text(item.totalWears == 0 ? "Not worn yet" : item.totalWears.counted("wear"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
            .padding(.horizontal, 4)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                "\(item.name), \(currencyManager.format(item.costPerWear)) per wear, \(item.totalWears.counted("wear")), \(item.utilityTier.rawValue)"
            )

            Button {
                logWear()
            } label: {
                Label("Wear", systemImage: "plus")
            }
            .buttonStyle(TintedActionButtonStyle())
            .accessibilityLabel("Log a wear for \(item.name)")
        }
        .padding(8)
        .background(
            Color(uiColor: .secondarySystemGroupedBackground),
            in: RoundedRectangle(cornerRadius: 20, style: .continuous)
        )
    }

    private func logWear() {
        withAnimation(.snappy) {
            modelContext.insert(WearLog(loggedAt: Date(), item: item))
            try? modelContext.save()
        }

        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }
}
