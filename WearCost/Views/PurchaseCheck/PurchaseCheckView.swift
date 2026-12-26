import SwiftUI
import SwiftData

/// What a purchase check hands over when the garment is bought after all.
struct GarmentDraft: Hashable {
    var price: Double
    var category: GarmentCategory
}

/// "Should I buy this?": the wears a price needs, set against how the user really wears clothes like it.
struct PurchaseCheckView: View {
    @Environment(\.dismiss) private var dismiss
    @Query private var allItems: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    @FocusState private var isPriceFocused: Bool

    let onBought: (GarmentDraft) -> Void

    @State private var priceText = ""
    @State private var category: GarmentCategory = .tops
    /// Nil until the user picks one, so the suggestion keeps following the category.
    @State private var chosenFrequency: WearFrequency?

    private var price: Double? {
        PriceInput.parse(priceText).flatMap { $0 > 0 ? $0 : nil }
    }

    private var sameCategory: [WardrobeItem] {
        allItems.filter { $0.category == category.rawValue }
    }

    private var usualFrequency: WearFrequency? {
        PurchaseCheck.usualWearsPerYear(for: sameCategory).map(WearFrequency.closest)
    }

    private var frequency: WearFrequency {
        chosenFrequency ?? usualFrequency ?? .weekly
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Price")
                        Spacer()
                        TextField("0", text: $priceText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($isPriceFocused)
                            .accessibilityLabel("Price")
                        Text(currencyManager.symbol)
                            .foregroundStyle(.secondary)
                    }

                    Picker("Category", selection: $category) {
                        ForEach(GarmentCategory.allCases) { category in
                            Label { Text(category.rawValue) } icon: { category.icon }.tag(category)
                        }
                    }

                    Picker("You'd wear it", selection: Binding(get: { frequency }, set: { chosenFrequency = $0 })) {
                        ForEach(WearFrequency.allCases) { frequency in
                            Text(frequency.label).tag(frequency)
                        }
                    }
                } footer: {
                    Text(frequencyNote)
                }

                if let price {
                    let check = PurchaseCheck(
                        price: price,
                        frequency: frequency,
                        highCutoff: thresholdManager.highThreshold,
                        moderateCutoff: thresholdManager.moderateThreshold
                    )

                    Section {
                        verdict(check)
                        goalRow(.moderate, cutoff: check.moderateCutoff, check: check)
                        goalRow(.high, cutoff: check.highCutoff, check: check)
                    }

                    if !owned.isEmpty {
                        ownedSection
                    }

                    Section {
                        Button {
                            onBought(GarmentDraft(price: price, category: category))
                        } label: {
                            Label("I Bought It", systemImage: "plus")
                        }
                    } footer: {
                        Text("Adds it to your wardrobe with this price and category.")
                    }
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .animation(.snappy, value: price == nil)
            .navigationTitle("Should I Buy This?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear { isPriceFocused = true }
        }
    }

    private var frequencyNote: String {
        guard let usualFrequency else {
            return "Log wears for a month or so and this will suggest how often you really wear things."
        }
        return "Your \(category.rawValue.lowercased()) usually get worn \(usualFrequency.label.lowercased())."
    }

    // MARK: - Verdict
    private func verdict(_ check: PurchaseCheck) -> some View {
        let style = Self.style(for: check.verdict)

        return VStack(alignment: .leading, spacing: 8) {
            Label(style.title, systemImage: style.icon)
                .font(.title3.weight(.semibold))
                .foregroundStyle(style.color)
                .contentTransition(.opacity)

            Text("\(currencyManager.format(check.costPerWearAfterOneYear)) per wear after a year, worn \(frequency.label.lowercased()).")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 6)
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .combine)
    }

    private static func style(for verdict: PurchaseCheck.Verdict) -> (title: String, icon: String, color: Color) {
        switch verdict {
        case .good: ("Likely to pay off", "checkmark.circle.fill", .tierHigh)
        case .unsure: ("Worth thinking over", "questionmark.circle.fill", .tierModerate)
        case .poor: ("Hard to justify", "exclamationmark.triangle.fill", .tierLow)
        }
    }

    private func goalRow(_ tier: CPWUtilityTier, cutoff: Double, check: PurchaseCheck) -> some View {
        LabeledContent {
            VStack(alignment: .trailing, spacing: 2) {
                Text(check.wears(toReach: cutoff).counted("wear"))
                    .foregroundStyle(.primary)
                Text(PurchaseCheck.durationText(months: check.months(toReach: cutoff)))
                    .font(.footnote)
            }
            .contentTransition(.numericText())
        } label: {
            Text("Down to \(currencyManager.formatShort(cutoff))")
            Text(tier.rawValue)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Already Owned

    /// The least worn first: those are the ones a new purchase would compete with.
    private var owned: [WardrobeItem] {
        sameCategory
            .filter(\.isInWardrobe)
            .sorted { $0.costPerWear > $1.costPerWear }
    }

    private var ownedSection: some View {
        let stillExpensive = owned.filter { $0.utilityTier == .low }.count

        return Section {
            ForEach(owned.prefix(3)) { item in
                HStack(spacing: 12) {
                    GarmentTile(item: item, height: 44, width: 44, cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                        Text(item.totalWears == 0 ? "Not worn yet" : item.totalWears.counted("wear"))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(currencyManager.format(item.costPerWear))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(item.utilityTier.color)
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("You already own")
        } footer: {
            if stillExpensive > 0 {
                Text("\(stillExpensive) of your \(owned.count) \(category.rawValue.lowercased()) still \(stillExpensive == 1 ? "costs" : "cost") over \(currencyManager.formatShort(thresholdManager.moderateThreshold)) per wear.")
            }
        }
    }
}

#Preview {
    PurchaseCheckView { _ in }
        .modelContainer(SampleData.createSampleContainer())
}
