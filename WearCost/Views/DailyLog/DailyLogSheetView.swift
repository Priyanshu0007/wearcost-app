import SwiftUI
import SwiftData

struct DailyLogSheetView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \WardrobeItem.name) private var items: [WardrobeItem]
    @Query(sort: \SavedOutfit.createdAt, order: .reverse) private var savedOutfits: [SavedOutfit]

    @State private var selectedItemIDs: Set<UUID> = []
    @State private var aiDetectedItemIDs: Set<UUID> = []
    @State private var loadedOutfit: SavedOutfit? = nil
    @State private var showingAIScanSheet = false
    @State private var commitAfterScan = false
    @State private var logDate: Date = Date()
    @State private var selectedCategoryFilter: String? = nil

    var body: some View {
        NavigationStack {
            Group {
                if items.isEmpty {
                    emptyWardrobePrompt
                } else {
                    pickerContent
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("Log Outfit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .sheet(isPresented: $showingAIScanSheet, onDismiss: finishScan) {
                AIOutfitScanSheet(
                    wardrobeItems: items,
                    selectedItemIDs: $selectedItemIDs,
                    aiDetectedItemIDs: $aiDetectedItemIDs
                ) {
                    commitAfterScan = true
                }
            }
        }
    }

    private var pickerContent: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text("Worn on")
                        .font(.subheadline.weight(.medium))
                    Spacer()
                    DatePicker("Worn on", selection: $logDate, in: ...Date(), displayedComponents: .date)
                        .labelsHidden()
                }
                .card(padding: 12)
                .padding(.horizontal, 16)

                scanButton

                if !savedOutfits.isEmpty {
                    lookbookQuickFillRow
                }

                CategoryFilterBar(items: items, selection: $selectedCategoryFilter)

                LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 160), spacing: 12)], spacing: 12) {
                    ForEach(displayedItems) { item in
                        GarmentSelectCard(
                            item: item,
                            isSelected: selectedItemIDs.contains(item.id),
                            isScanned: aiDetectedItemIDs.contains(item.id)
                        ) {
                            toggleSelection(for: item)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                commitOutfitLog()
            } label: {
                Text(selectedItemIDs.isEmpty ? "Select What You Wore" : "Log \(selectedItemIDs.count.counted("Piece"))")
                    .contentTransition(.numericText())
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .disabled(selectedItemIDs.isEmpty)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.bar)
        }
    }

    // MARK: - Lookbook Quick Fill Row
    private var lookbookQuickFillRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(savedOutfits.filter { $0.itemsCount > 0 }) { outfit in
                    FilterChip(
                        title: outfit.name,
                        icon: Image(systemName: "bookmark.fill"),
                        count: outfit.itemsCount,
                        isSelected: loadedOutfit?.id == outfit.id
                    ) {
                        applyLookbook(outfit)
                    }
                }
            }
            .padding(.horizontal, 16)
        }
    }

    private func applyLookbook(_ outfit: SavedOutfit) {
        UISelectionFeedbackGenerator().selectionChanged()

        if loadedOutfit?.id == outfit.id {
            loadedOutfit = nil
            selectedItemIDs = []
        } else {
            loadedOutfit = outfit
            selectedItemIDs = Set((outfit.items ?? []).map(\.id))
        }
        aiDetectedItemIDs = []
    }

    // MARK: - Photo Scan
    private var scanButton: some View {
        Button {
            showingAIScanSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(Color.accentColor)
                    .frame(width: 40, height: 40)
                    .background(Color.accentColor.opacity(0.12), in: Circle())

                VStack(alignment: .leading, spacing: 2) {
                    Text(aiDetectedItemIDs.isEmpty ? "Fill in from a photo" : "\(aiDetectedItemIDs.count.counted("piece")) found in your photo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(aiDetectedItemIDs.isEmpty ? "Pick a mirror selfie to select what you wore" : "Scan a different photo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)

                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .multilineTextAlignment(.leading)
            .card(padding: 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16)
    }

    // MARK: - Empty Wardrobe Prompt
    private var emptyWardrobePrompt: some View {
        ContentUnavailableView {
            Label("Nothing to log yet", systemImage: "hanger")
        } description: {
            Text("Add garments to your wardrobe, then log what you wear each day.")
        }
    }

    private var displayedItems: [WardrobeItem] {
        if let filter = selectedCategoryFilter {
            return items.filter { $0.category == filter }
        }
        return items
    }

    private func toggleSelection(for item: WardrobeItem) {
        let generator = UISelectionFeedbackGenerator()
        generator.selectionChanged()

        if selectedItemIDs.contains(item.id) {
            selectedItemIDs.remove(item.id)
        } else {
            selectedItemIDs.insert(item.id)
        }
    }

    /// Waits until the scan sheet is gone, so this sheet can close cleanly after logging.
    private func finishScan() {
        guard commitAfterScan else { return }
        commitAfterScan = false
        commitOutfitLog()
    }

    private func commitOutfitLog() {
        guard !selectedItemIDs.isEmpty else { return }

        // Fetched fresh: garments just created by a photo scan may not have reached `items` yet.
        let wardrobe = (try? modelContext.fetch(FetchDescriptor<WardrobeItem>())) ?? items
        for item in wardrobe where selectedItemIDs.contains(item.id) {
            modelContext.insert(WearLog(loggedAt: logDate, item: item))
        }

        if let outfit = loadedOutfit, Set((outfit.items ?? []).map(\.id)).isSubset(of: selectedItemIDs) {
            outfit.lastWorn = max(outfit.lastWorn ?? .distantPast, logDate)
        }

        try? modelContext.save()

        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
