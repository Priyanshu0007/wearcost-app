import SwiftUI
import SwiftData

struct ItemDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    @Bindable var item: WardrobeItem
    @State private var showingDeleteConfirmation = false
    @State private var showingEditSheet = false
    @State private var showingExitSheet = false
    @State private var showingAllLogs = false

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Cutout Hero Display
                imageHeroSection

                // Key CPW & Stats Grid
                statsMetricsSection

                if item.isInWardrobe {
                    // Quick Log Wear Button
                    quickLogButton

                    // Target Milestones Card
                    milestoneSection
                } else {
                    exitSection
                }

                CareCostsSection(item: item)

                // Wear History Section
                wearHistorySection
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(item.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Label("Edit Details", systemImage: "pencil")
                    }

                    if item.isInWardrobe {
                        Button {
                            showingExitSheet = true
                        } label: {
                            Label("Sold or Donated", systemImage: "tag")
                        }
                    } else {
                        Button {
                            returnToWardrobe()
                        } label: {
                            Label("Return to Wardrobe", systemImage: "arrow.uturn.backward")
                        }
                    }

                    Divider()

                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete Garment", systemImage: "trash")
                    }
                } label: {
                    Label("More", systemImage: "ellipsis")
                }
                .confirmationDialog(
                    "Delete \(item.name)?",
                    isPresented: $showingDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete Garment", role: .destructive) {
                        deleteItem()
                    }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("Its wear history is deleted too. This can't be undone.")
                }
            }
        }
        .sheet(isPresented: $showingEditSheet) {
            EditItemSheet(item: item)
        }
        .sheet(isPresented: $showingExitSheet) {
            GarmentExitSheet(item: item)
        }
    }

    // MARK: - Hero Image Section
    private var imageHeroSection: some View {
        VStack(spacing: 12) {
            GarmentTile(item: item, height: 280, cornerRadius: 20)

            HStack(spacing: 6) {
                item.garmentCategory.icon
                    .foregroundStyle(item.garmentCategory.color)
                    .accessibilityHidden(true)
                Text(item.category)
                Spacer()
                Text("Bought \(item.datePurchased.formatted(date: .abbreviated, time: .omitted)), \(ownershipText)")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        }
    }

    private var ownershipText: String {
        let days = Calendar.current.dateComponents([.day], from: item.datePurchased, to: Date()).day ?? 0
        return days <= 0 ? "new today" : "\(days.counted("day")) ago"
    }

    // MARK: - Stats Section
    private var statsMetricsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(currencyManager.format(item.costPerWear))
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                        .foregroundStyle(item.utilityTier.color)
                        .contentTransition(.numericText(countsDown: true))
                    Text("per wear")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)

                Label(item.utilityTier.rawValue, systemImage: item.utilityTier.iconName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(item.utilityTier.color)
            }
            .accessibilityElement(children: .combine)

            Divider()

            MetricRow {
                MetricView(
                    label: item.careCost > 0 ? "Price + care" : "Price paid",
                    value: currencyManager.formatShort(item.purchasePrice + item.careCost)
                )
                MetricView(label: "Total wears", value: item.totalWears.formatted())
                if let salePrice = item.salePrice {
                    MetricView(label: "Sold for", value: currencyManager.formatShort(salePrice))
                } else if item.isInWardrobe, item.totalWears > 0 {
                    MetricView(label: "After next wear", value: currencyManager.format(item.nextCostPerWear))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Milestones Section
    private var milestoneSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let milestone = item.nextMilestone {
                HStack(alignment: .firstTextBaseline) {
                    Text("Next goal")
                        .font(.headline)
                    Spacer()
                    Text("\(currencyManager.formatShort(milestone.targetCPW)) per wear")
                        .font(.subheadline.weight(.semibold))
                }

                ProgressView(value: milestone.progress)
                    .tint(Color.accentColor)
                    .animation(.snappy, value: milestone.progress)

                Text("\(milestone.wearsNeeded.counted("more wear")) to get there.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Label {
                    Text("Every goal reached. This one has earned its place.")
                } icon: {
                    Image(systemName: "star.fill")
                        .foregroundStyle(.yellow)
                }
                .font(.subheadline.weight(.medium))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    // MARK: - Sold or Donated
    private var exitSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.exitSummary)
                    .font(.headline)
                Text("It's out of your wardrobe, outfits and suggestions. Its wear history stays here.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 10) {
                Button("Change") { showingExitSheet = true }
                Button("Return to Wardrobe") { returnToWardrobe() }
            }
            .buttonStyle(TintedActionButtonStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func returnToWardrobe() {
        withAnimation(.snappy) {
            item.returnToWardrobe()
            try? modelContext.save()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    // MARK: - Quick Log Button
    private var quickLogButton: some View {
        Button {
            logSingleWear()
        } label: {
            Label("Log Wear Today", systemImage: "plus")
        }
        .buttonStyle(PrimaryActionButtonStyle())
    }

    // MARK: - Wear History Section
    private var wearHistorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Wear History")
                    .font(.headline)
                Spacer()
                if !sortedLogs.isEmpty {
                    Text(sortedLogs.count.counted("wear"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if sortedLogs.isEmpty {
                Text("No wears yet. The first one starts the count.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                let logs = showingAllLogs ? sortedLogs : Array(sortedLogs.prefix(logPreviewCount))

                LazyVStack(spacing: 0) {
                    ForEach(Array(logs.enumerated()), id: \.element.id) { index, log in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(log.loggedAt.formatted(date: .abbreviated, time: .omitted))
                                    .font(.subheadline.weight(.medium))
                                Text("Wear \(sortedLogs.count - index)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()

                            Button(role: .destructive) {
                                deleteLog(log)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .frame(width: 44, height: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Delete wear on \(log.loggedAt.formatted(date: .abbreviated, time: .omitted))")
                        }
                        .padding(.leading, 16)
                        .padding(.trailing, 6)
                        .padding(.vertical, 6)

                        if index < logs.count - 1 {
                            Divider()
                                .padding(.leading, 16)
                        }
                    }

                    if sortedLogs.count > logPreviewCount {
                        Divider()
                        Button(showingAllLogs ? "Show Less" : "Show All \(sortedLogs.count)") {
                            withAnimation(.snappy) { showingAllLogs.toggle() }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                }
                .card(padding: 0)
            }
        }
        .padding(.top, 8)
    }

    private let logPreviewCount = 5

    private var sortedLogs: [WearLog] {
        (item.wearLogs ?? []).sorted(by: { $0.loggedAt > $1.loggedAt })
    }

    private func logSingleWear() {
        withAnimation(.snappy) {
            modelContext.insert(WearLog(loggedAt: Date(), item: item))
            try? modelContext.save()
        }

        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    private func deleteLog(_ log: WearLog) {
        withAnimation {
            modelContext.delete(log)
            try? modelContext.save()
        }
    }

    private func deleteItem() {
        modelContext.delete(item)
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - Edit Item Sheet
struct EditItemSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @Bindable var item: WardrobeItem

    @State private var name: String = ""
    @State private var category: GarmentCategory = .tops
    @State private var purchasePrice: Double = 0.0
    @State private var datePurchased: Date = Date()

    var body: some View {
        NavigationStack {
            Form {
                Section("Item Details") {
                    TextField("Name", text: $name)
                    Picker("Category", selection: $category) {
                        ForEach(GarmentCategory.allCases) { cat in
                            Label { Text(cat.rawValue) } icon: { cat.icon }.tag(cat)
                        }
                    }
                }

                Section("Purchase Info") {
                    HStack {
                        Text("Price")
                        Spacer()
                        TextField("0.00", value: $purchasePrice, format: .currency(code: currencyManager.selectedCurrencyCode))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }

                    DatePicker("Purchase Date", selection: $datePurchased, in: ...Date(), displayedComponents: .date)
                }
            }
            .navigationTitle("Edit Garment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        item.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        item.category = category.rawValue
                        item.purchasePrice = purchasePrice
                        item.datePurchased = datePurchased
                        try? item.modelContext?.save()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || purchasePrice < 0)
                }
            }
            .onAppear {
                name = item.name
                category = item.garmentCategory
                purchasePrice = item.purchasePrice
                datePurchased = item.datePurchased
            }
        }
    }
}
