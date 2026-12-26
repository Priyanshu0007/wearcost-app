import SwiftUI
import SwiftData

struct LookbookView: View {
    @Query(sort: \SavedOutfit.createdAt, order: .reverse) private var outfits: [SavedOutfit]
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]

    @State private var selectedOccasion: String? = nil
    @State private var showingCreateSheet = false

    var body: some View {
        VStack(spacing: 14) {
            if outfits.isEmpty {
                emptyLookbookView
            } else {
                if occasions.count > 1 {
                    occasionFilterRow
                }

                LazyVStack(spacing: 14) {
                    ForEach(filteredOutfits) { outfit in
                        OutfitCardView(outfit: outfit)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCreateSheet = true
                } label: {
                    Label("New Outfit", systemImage: "plus")
                }
                .disabled(items.isEmpty)
            }
        }
        .sheet(isPresented: $showingCreateSheet) {
            CreateOutfitSheetView()
        }
    }

    /// Built from the outfits themselves, so ones saved from the Stylist can be filtered too.
    private var occasions: [String] {
        Array(Set(outfits.map(\.occasion))).sorted()
    }

    private var filteredOutfits: [SavedOutfit] {
        // Falls back to everything when the last outfit of the selected occasion is deleted.
        guard let selectedOccasion, occasions.contains(selectedOccasion) else { return outfits }
        return outfits.filter { $0.occasion == selectedOccasion }
    }

    private var occasionFilterRow: some View {
        let activeOccasion = occasions.first { $0 == selectedOccasion }

        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", count: outfits.count, isSelected: activeOccasion == nil) {
                    selectedOccasion = nil
                }
                ForEach(occasions, id: \.self) { occasion in
                    FilterChip(
                        title: occasion,
                        count: outfits.filter { $0.occasion == occasion }.count,
                        isSelected: activeOccasion == occasion
                    ) {
                        selectedOccasion = occasion
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private var emptyLookbookView: some View {
        ContentUnavailableView {
            Label("No saved outfits", systemImage: "rectangle.stack")
        } description: {
            Text(items.isEmpty
                 ? "Add garments to your wardrobe first, then group them into outfits here."
                 : "Group pieces you wear together and log them all in one tap.")
        } actions: {
            if !items.isEmpty {
                Button {
                    showingCreateSheet = true
                } label: {
                    Label("Create Outfit", systemImage: "plus")
                }
                .buttonStyle(PrimaryActionButtonStyle())
                .frame(maxWidth: 240)
            }
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
    }
}
