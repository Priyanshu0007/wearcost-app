import SwiftUI

struct WardrobeMatchPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared

    let garment: IdentifiedGarment
    let wardrobeItems: [WardrobeItem]
    let currentlyMatchedItemID: UUID?
    /// Mapping of wardrobe item ID to detected garment name (for items already matched to other pieces in the scan)
    let otherMatchedItems: [UUID: String]
    let onSelect: (UUID?) -> Void

    @State private var searchText: String = ""
    @State private var selectedCategory: String? = nil

    private var filteredItems: [WardrobeItem] {
        var items = wardrobeItems

        // Filter by category if selected
        if let category = selectedCategory {
            items = items.filter { $0.category.caseInsensitiveCompare(category) == .orderedSame }
        }

        // Filter by search query
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            items = items.filter {
                $0.name.localizedCaseInsensitiveContains(query) ||
                $0.category.localizedCaseInsensitiveContains(query)
            }
        } else if selectedCategory == nil {
            // Intelligent ordering: items in the same detected category first, then alphabetically
            items.sort { a, b in
                let aMatches = a.category.caseInsensitiveCompare(garment.category.rawValue) == .orderedSame
                let bMatches = b.category.caseInsensitiveCompare(garment.category.rawValue) == .orderedSame
                if aMatches != bMatches {
                    return aMatches && !bMatches
                }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }

        return items
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Detected Piece Header Banner
                detectedPieceHeader
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 8)

                // Search Bar
                searchBar
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)

                // Category Filter Pills
                CategoryFilterBar(items: wardrobeItems, selection: $selectedCategory)
                    .padding(.bottom, 8)

                Divider()

                // Items List
                ScrollView {
                    LazyVStack(spacing: 10) {
                        // "Create as New Item" Option Card
                        createNewItemCard
                            .padding(.top, 12)

                        // Section Header
                        HStack {
                            Text("Your garments")
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 8)

                        // Empty State if no items found
                        if filteredItems.isEmpty {
                            emptySearchResultView
                        } else {
                            ForEach(filteredItems) { item in
                                let isSelected = item.id == currentlyMatchedItemID
                                let otherName = otherMatchedItems[item.id]

                                Button {
                                    selectMatch(item.id)
                                } label: {
                                    WardrobePickerRow(
                                        item: item,
                                        isSelected: isSelected,
                                        otherPieceName: otherName
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Match to Wardrobe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") {
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(24)
    }

    // MARK: - Detected Piece Header

    private var detectedPieceHeader: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(garment.category.color.opacity(0.15))
                    .frame(width: 42, height: 42)
                garment.category.icon
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(garment.category.color)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text("In your photo")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Text(garment.name)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 4) {
                Text(garment.category.rawValue)
                    .font(.caption2.weight(.semibold))
                if !garment.color.isEmpty {
                    Text("• \(garment.color)")
                        .font(.caption2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color(uiColor: .tertiarySystemGroupedBackground), in: Capsule())
            .foregroundStyle(.secondary)
        }
        .padding(12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
    }

    // MARK: - Search Bar

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.subheadline)

            TextField("Search your wardrobe", text: $searchText)
                .font(.subheadline)
                .autocorrectionDisabled()

            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .font(.subheadline)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(Color(uiColor: .tertiarySystemFill), in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Create as New Item Card

    private var createNewItemCard: some View {
        Button {
            selectMatch(nil)
        } label: {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.12))
                        .frame(width: 54, height: 54)

                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 26))
                        .foregroundStyle(Color.accentColor)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text("Add as a new garment")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    Text("It isn't in your wardrobe yet")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }

                Spacer()

                if currentlyMatchedItemID == nil {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(Color.accentColor)
                } else {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1.5)
                        .frame(width: 20, height: 20)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(currentlyMatchedItemID == nil ? Color.accentColor.opacity(0.08) : Color(uiColor: .secondarySystemGroupedBackground))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(currentlyMatchedItemID == nil ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Empty Search State

    private var emptySearchResultView: some View {
        VStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 36))
                .foregroundStyle(.secondary)

            Text("No matching items found")
                .font(.headline)

            Text("Try another word or a different category.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            if !searchText.isEmpty || selectedCategory != nil {
                Button {
                    searchText = ""
                    selectedCategory = nil
                } label: {
                    Text("Reset Filters")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 7)
                        .background(Color.accentColor.opacity(0.12), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                }
                .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    // MARK: - Selection

    private func selectMatch(_ itemID: UUID?) {
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()

        onSelect(itemID)
        dismiss()
    }
}

// MARK: - Wardrobe Picker Row

struct WardrobePickerRow: View {
    let item: WardrobeItem
    let isSelected: Bool
    let otherPieceName: String?
    @ObservedObject private var currencyManager = CurrencyManager.shared

    var body: some View {
        HStack(spacing: 14) {
            // Article Photo with Category Fallback
            GarmentTile(item: item, height: 54, width: 54)

            // Item Details
            VStack(alignment: .leading, spacing: 4) {
                Text(item.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)

                Text(otherPieceName.map { "Already matched to \($0)" }
                     ?? "\(currencyManager.format(item.costPerWear)) per wear, \(item.totalWears.counted("wear"))")
                    .font(.footnote)
                    .foregroundStyle(otherPieceName == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(Color.tierModerate))
            }
            .lineLimit(1)

            Spacer()

            // Selection Indicator
            if isSelected {
                Image(systemName: "checkmark.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
            } else {
                Circle()
                    .strokeBorder(Color.secondary.opacity(0.3), lineWidth: 1.5)
                    .frame(width: 20, height: 20)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isSelected ? Color.accentColor.opacity(0.08) : Color(uiColor: .secondarySystemGroupedBackground))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isSelected ? Color.accentColor.opacity(0.35) : Color.clear, lineWidth: 1.5)
        )
    }
}
