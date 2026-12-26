import SwiftUI
import SwiftData

struct CreateOutfitSheetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared

    @Query(filter: WardrobeItem.inWardrobe, sort: \WardrobeItem.name) private var allItems: [WardrobeItem]

    @State private var outfitName: String = ""
    @State private var occasion: String = "Casual"
    @State private var notes: String = ""
    @State private var selectedItemIDs: Set<UUID> = []
    @State private var selectedCategoryFilter: String? = nil

    private let occasions = ["Casual", "Work", "Formal", "Weekend", "Evening", "Travel", "Cold Weather"]

    private let columns = [
        GridItem(.adaptive(minimum: 104, maximum: 160), spacing: 12)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Outfit Details Card
                    detailsSection

                    // Live Cost & CPW Summary
                    if !selectedItems.isEmpty {
                        outfitMetricsSection
                    }

                    // Category Filter Pills
                    CategoryFilterBar(items: allItems, selection: $selectedCategoryFilter)

                    // Garment Selector Grid
                    garmentsSelectionGrid
                }
                .padding(.vertical, 16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("New Outfit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveOutfit()
                    }
                    .disabled(outfitName.trimmingCharacters(in: .whitespaces).isEmpty || selectedItemIDs.isEmpty)
                    .fontWeight(.semibold)
                }
            }
        }
    }

    // MARK: - Details Section
    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Outfit name", text: $outfitName)
                .font(.headline)
                .padding(14)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

            // Quick Occasion Tags
            VStack(alignment: .leading, spacing: 6) {
                Text("Occasion")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(occasions, id: \.self) { occ in
                            FilterChip(title: occ, isSelected: occasion == occ) {
                                occasion = occ
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.horizontal, -16)
            }

            TextField("Notes (optional)", text: $notes, axis: .vertical)
                .lineLimit(1...4)
                .font(.subheadline)
                .padding(14)
                .background(Color(uiColor: .secondarySystemGroupedBackground))
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .padding(.horizontal, 16)
    }

    // MARK: - Metrics Summary
    private var outfitMetricsSection: some View {
        let totalCost = selectedItems.reduce(0.0) { $0 + $1.netCost }
        let averageCPW = selectedItems.reduce(0.0) { $0 + $1.costPerWear } / Double(max(1, selectedItems.count))

        return MetricRow {
            MetricView(label: "Pieces", value: selectedItems.count.formatted())
            MetricView(label: "Total value", value: currencyManager.formatCompact(totalCost))
            MetricView(
                label: "Avg. per wear",
                value: currencyManager.format(averageCPW),
                valueColor: ThresholdManager.shared.tier(for: averageCPW).color
            )
        }
        .card(padding: 14)
        .padding(.horizontal, 16)
    }

    // MARK: - Garments Grid
    private var garmentsSelectionGrid: some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(displayedItems) { item in
                GarmentSelectCard(item: item, isSelected: selectedItemIDs.contains(item.id)) {
                    toggleItem(item)
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private var displayedItems: [WardrobeItem] {
        if let filter = selectedCategoryFilter {
            return allItems.filter { $0.category == filter }
        }
        return allItems
    }

    private var selectedItems: [WardrobeItem] {
        allItems.filter { selectedItemIDs.contains($0.id) }
    }

    private func toggleItem(_ item: WardrobeItem) {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()

        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    private func saveOutfit() {
        let trimmedName = outfitName.trimmingCharacters(in: .whitespaces)
        guard !trimmedName.isEmpty, !selectedItemIDs.isEmpty else { return }

        let outfit = SavedOutfit(
            name: trimmedName,
            occasion: occasion,
            createdAt: Date(),
            lastWorn: nil,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes.trimmingCharacters(in: .whitespacesAndNewlines),
            items: selectedItems
        )

        modelContext.insert(outfit)
        try? modelContext.save()

        let haptic = UINotificationFeedbackGenerator()
        haptic.notificationOccurred(.success)

        dismiss()
    }
}
