import SwiftUI
import SwiftData

extension WardrobeItem {
    /// "Sold for ₹500 on 12 Dec 2026"
    @MainActor
    var exitSummary: String {
        guard let exit else { return "" }
        let day = exitDate.map { " on \($0.formatted(date: .abbreviated, time: .omitted))" } ?? ""
        let price = salePrice.map { " for \(CurrencyManager.shared.formatShort($0))" } ?? ""
        return exit.rawValue + price + day
    }
}

/// Garments that were sold or donated, newest first.
struct PastGarmentsView: View {
    @Query(filter: WardrobeItem.pastGarments, sort: \WardrobeItem.exitDate, order: .reverse)
    private var items: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        List {
            if !items.isEmpty {
                Section {
                    summary
                }
            }

            Section {
                ForEach(items) { item in
                    NavigationLink {
                        ItemDetailView(item: item)
                    } label: {
                        row(item)
                    }
                    .swipeActions {
                        Button("Return", systemImage: "arrow.uturn.backward") {
                            item.returnToWardrobe()
                            try? modelContext.save()
                        }
                        .tint(Color.accentFill)
                    }
                }
            }
        }
        .overlay {
            if items.isEmpty {
                ContentUnavailableView {
                    Label("No past garments", systemImage: "tag")
                } description: {
                    Text("Garments you mark as sold or donated appear here with their final cost per wear.")
                }
            }
        }
        .navigationTitle("Past Garments")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var summary: some View {
        let wears = items.reduce(0) { $0 + $1.totalWears }
        let average = items.reduce(0.0) { $0 + $1.netCost } / Double(max(1, wears))

        return MetricRow {
            MetricView(label: "Garments", value: items.count.formatted())
            MetricView(label: "Money back", value: currencyManager.formatCompact(PastGarmentsLink.recovered(items)))
            MetricView(
                label: "Avg. per wear",
                value: currencyManager.format(average),
                valueColor: thresholdManager.tier(for: average).color
            )
        }
        .padding(.vertical, 4)
    }

    private func row(_ item: WardrobeItem) -> some View {
        HStack(spacing: 12) {
            GarmentTile(item: item, height: 52, width: 52, cornerRadius: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                Text(item.exitSummary)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("\(currencyManager.format(item.costPerWear)) per wear, \(item.totalWears.counted("wear"))")
                    .font(.footnote)
                    .foregroundStyle(item.utilityTier.color)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Way into Past Garments from the Wardrobe and Analytics.
struct PastGarmentsLink: View {
    @ObservedObject private var currencyManager = CurrencyManager.shared
    let items: [WardrobeItem]

    static func recovered(_ items: [WardrobeItem]) -> Double {
        items.reduce(0.0) { $0 + ($1.salePrice ?? 0) }
    }

    var body: some View {
        let recovered = Self.recovered(items)

        DisclosureCard(
            icon: "tag",
            title: "Past Garments",
            detail: recovered > 0
                ? "\(items.count.counted("piece")) sold or donated, \(currencyManager.formatCompact(recovered)) back"
                : "\(items.count.counted("piece")) sold or donated"
        ) {
            PastGarmentsView()
        }
    }
}
