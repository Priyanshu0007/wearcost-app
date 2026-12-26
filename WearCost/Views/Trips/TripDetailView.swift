import SwiftUI
import SwiftData

/// A trip's packing list, ticked off as things go in the bag.
struct TripDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: WardrobeItem.inWardrobe, sort: \WardrobeItem.name) private var wardrobe: [WardrobeItem]

    let trip: Trip

    @State private var showingPicker = false
    @State private var showingDeleteConfirmation = false
    @State private var newExtra = ""
    @FocusState private var isAddingExtra: Bool

    var body: some View {
        ScrollViewReader { proxy in
            list
                .onChange(of: trip.extras.count) {
                    // Keeps the field above the keyboard while adding one thing after another.
                    if isAddingExtra { withAnimation { proxy.scrollTo(Self.newItemID, anchor: .center) } }
                }
        }
    }

    private static let newItemID = "newItem"

    private var list: some View {
        List {
            Section {
                overview
            }

            ForEach(GarmentCategory.allCases) { category in
                let items = trip.garments.filter { $0.garmentCategory == category }.sorted { $0.name < $1.name }
                if !items.isEmpty {
                    Section(category.rawValue) {
                        ForEach(items) { item in
                            garmentRow(item)
                        }
                        .onDelete { offsets in
                            remove(offsets.map { items[$0] })
                        }
                    }
                }
            }

            Section {
                Button {
                    showingPicker = true
                } label: {
                    Label(trip.garments.isEmpty ? "Choose Garments" : "Change Garments", systemImage: "hanger")
                }
                .disabled(wardrobe.isEmpty)
            }

            extrasSection
        }
        .navigationTitle(trip.destination)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        suggestAgain()
                    } label: {
                        Label("Suggest Again", systemImage: "sparkles")
                    }
                    .disabled(wardrobe.isEmpty)

                    Button {
                        unpackAll()
                    } label: {
                        Label("Untick Everything", systemImage: "arrow.counterclockwise")
                    }
                    .disabled(trip.packedCount == 0)

                    Divider()

                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete Trip", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .confirmationDialog(
                    "Delete this trip?",
                    isPresented: $showingDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete Trip", role: .destructive) { deleteTrip() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Your garments stay in your wardrobe.")
                }
            }
        }
        .sheet(isPresented: $showingPicker) {
            GarmentPickerSheet(items: wardrobe, selection: Set(trip.garments.map(\.id))) { selection in
                update { trip.items = wardrobe.filter { selection.contains($0.id) } }
            }
        }
        .task { await refreshForecast() }
        .onDisappear { addExtra() }
    }

    // MARK: - Overview
    private var overview: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                Text(trip.dateText)
                    .font(.headline)

                Label {
                    Text(trip.weather.summary)
                } icon: {
                    Image(systemName: trip.weather.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(trip.weather.report.temperatureBand.color)
                }
                .font(.subheadline)
                .foregroundStyle(.secondary)

                if trip.isForecast {
                    WeatherCredit()
                }
            }

            if trip.totalCount > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    ProgressView(value: Double(trip.packedCount), total: Double(trip.totalCount))
                        .tint(trip.isFullyPacked ? Color.tierHigh : Color.accentColor)
                        .accessibilityHidden(true)
                    Text(trip.packedText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(trip.isFullyPacked ? AnyShapeStyle(Color.tierHigh) : AnyShapeStyle(.secondary))
                        .contentTransition(.numericText())
                }
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - Garments
    private func garmentRow(_ item: WardrobeItem) -> some View {
        let isPacked = trip.packedItemIDs.contains(item.id)

        return PackingRow(title: item.name, isPacked: isPacked) {
            update {
                if isPacked {
                    trip.packedItemIDs.removeAll { $0 == item.id }
                } else {
                    trip.packedItemIDs.append(item.id)
                }
            }
        } leading: {
            GarmentTile(item: item, height: 44, width: 44, cornerRadius: 10)
        }
    }

    // MARK: - Extras
    private var extrasSection: some View {
        Section {
            ForEach(trip.extras) { extra in
                PackingRow(title: extra.name, isPacked: extra.isPacked) {
                    update {
                        guard let index = trip.extras.firstIndex(where: { $0.id == extra.id }) else { return }
                        trip.extras[index].isPacked.toggle()
                    }
                } leading: {
                    EmptyView()
                }
            }
            .onDelete { offsets in
                update { trip.extras.remove(atOffsets: offsets) }
            }

            TextField("Add something, e.g. Charger", text: $newExtra)
                .submitLabel(.next)
                .focused($isAddingExtra)
                .onSubmit {
                    isAddingExtra = addExtra()
                }
                .onChange(of: isAddingExtra) { _, isFocused in
                    // Leaving the field keeps what was typed.
                    if !isFocused { addExtra() }
                }
                .id(Self.newItemID)
                .accessibilityLabel("New item")
        } header: {
            Text("Everything Else")
        } footer: {
            Text("Swipe left on anything to take it off the list.")
        }
    }

    /// False when there was nothing to add.
    @discardableResult
    private func addExtra() -> Bool {
        let name = newExtra.trimmingCharacters(in: .whitespacesAndNewlines)
        newExtra = ""
        guard !name.isEmpty, trip.modelContext != nil else { return false }
        update { trip.extras.append(PackingExtra(name: name)) }
        return true
    }

    // MARK: - Changes
    private func remove(_ items: [WardrobeItem]) {
        let ids = Set(items.map(\.id))
        update {
            trip.items = (trip.items ?? []).filter { !ids.contains($0.id) }
            trip.packedItemIDs.removeAll { ids.contains($0) }
        }
    }

    /// Keeps what's already in the bag and plans the rest afresh.
    private func suggestAgain() {
        let packed = trip.garments.filter { trip.packedItemIDs.contains($0.id) }
        let planned = PackingPlanner.plan(from: wardrobe, days: trip.dayCount, weather: trip.weather)
        let packedCounts = Dictionary(grouping: packed, by: \.garmentCategory).mapValues(\.count)

        update {
            trip.items = packed + GarmentCategory.allCases.flatMap { category -> [WardrobeItem] in
                let candidates = planned.filter { $0.garmentCategory == category }
                let open = candidates.filter { !trip.packedItemIDs.contains($0.id) }
                return Array(open.prefix(max(0, candidates.count - packedCounts[category, default: 0])))
            }
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func unpackAll() {
        update {
            trip.packedItemIDs = []
            for index in trip.extras.indices { trip.extras[index].isPacked = false }
        }
    }

    private func deleteTrip() {
        modelContext.delete(trip)
        try? modelContext.save()
        dismiss()
    }

    private func update(_ change: () -> Void) {
        withAnimation(.snappy) {
            change()
            try? modelContext.save()
        }
    }

    /// Forecasts sharpen as a trip gets closer. The list itself only changes when asked to.
    private func refreshForecast() async {
        guard trip.followsForecast, !trip.isOver,
              let latitude = trip.latitude, let longitude = trip.longitude,
              let forecast = try? await OpenMeteo.forecast(latitude: latitude, longitude: longitude),
              !trip.isDeleted, trip.modelContext != nil,
              let weather = TripWeather(forecast: forecast, from: trip.startDate, to: trip.endDate),
              weather != trip.weather else { return }
        update { trip.weather = weather }
    }
}

/// Checklist row: the whole row ticks.
private struct PackingRow<Leading: View>: View {
    let title: String
    let isPacked: Bool
    let toggle: () -> Void
    @ViewBuilder let leading: () -> Leading

    var body: some View {
        Button {
            UISelectionFeedbackGenerator().selectionChanged()
            toggle()
        } label: {
            HStack(spacing: 12) {
                leading()
                    .opacity(isPacked ? 0.5 : 1)
                Text(title)
                    .foregroundStyle(isPacked ? .secondary : .primary)
                    .strikethrough(isPacked, color: .secondary)
                Spacer(minLength: 8)
                SelectionMark(isSelected: isPacked)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(isPacked ? "Packed" : "Not packed")
        .accessibilityAddTraits(.isButton)
    }
}

/// Choose any number of garments from a grid.
struct GarmentPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let items: [WardrobeItem]
    let onDone: (Set<UUID>) -> Void

    @State private var selection: Set<UUID>
    @State private var category: String?

    init(items: [WardrobeItem], selection: Set<UUID>, onDone: @escaping (Set<UUID>) -> Void) {
        self.items = items
        self.onDone = onDone
        _selection = State(initialValue: selection)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    CategoryFilterBar(items: items, selection: $category)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 104, maximum: 160), spacing: 12)], spacing: 12) {
                        ForEach(items.filter { category == nil || $0.category == category }) { item in
                            GarmentSelectCard(item: item, isSelected: selection.contains(item.id)) {
                                UISelectionFeedbackGenerator().selectionChanged()
                                selection.formSymmetricDifference([item.id])
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.vertical, 8)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(selection.isEmpty ? "Choose Garments" : selection.count.counted("piece"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        onDone(selection)
                        dismiss()
                    }
                }
            }
        }
    }
}
