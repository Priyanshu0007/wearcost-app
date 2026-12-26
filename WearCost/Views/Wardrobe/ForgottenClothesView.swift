import SwiftUI
import SwiftData

/// Pieces that haven't been worn for a while, each with the two things worth doing about it.
struct ForgottenClothesView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(filter: WardrobeItem.inWardrobe) private var items: [WardrobeItem]
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @AppStorage(ForgottenClothes.daysKey) private var days = ForgottenClothes.defaultDays

    var body: some View {
        let forgotten = ForgottenClothes.find(in: items, days: days)
        let snoozed = items.filter { $0.isSnoozed() }.sorted { $0.name < $1.name }

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                daysPicker

                if forgotten.isEmpty {
                    ContentUnavailableView {
                        Label("Nothing forgotten", systemImage: "checkmark.circle")
                    } description: {
                        Text("You've worn everything in the last \(days) days.")
                    }
                    .padding(.vertical, 32)
                } else {
                    LazyVStack(spacing: 14) {
                        ForEach(forgotten) { item in
                            card(item)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                if !snoozed.isEmpty {
                    snoozedSection(snoozed)
                }
            }
            .padding(.vertical, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("Forgotten Clothes")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var daysPicker: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Not worn for")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ForgottenClothes.dayOptions, id: \.self) { option in
                        FilterChip(title: "\(option) days", isSelected: days == option) {
                            withAnimation(.snappy) { days = option }
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private func card(_ item: WardrobeItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NavigationLink {
                ItemDetailView(item: item)
            } label: {
                HStack(spacing: 12) {
                    GarmentTile(item: item, height: 64, width: 64)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.semibold))
                        Text(item.unwornSummary)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Text("\(currencyManager.format(item.costPerWear)) per wear")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(item.utilityTier.color)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.tertiary)
                        .accessibilityHidden(true)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)

            HStack(spacing: 10) {
                Button("Wear Today") { wear(item) }
                    .accessibilityLabel("Log a wear for \(item.name)")
                Button("Not This Season") { snooze(item) }
                    .accessibilityLabel("Hide \(item.name) for \(ForgottenClothes.snoozeDays) days")
            }
            .buttonStyle(TintedActionButtonStyle())
        }
        .card(padding: 12)
        .transition(.opacity)
    }

    private func snoozedSection(_ snoozed: [WardrobeItem]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Not This Season")
                .font(.headline)
                .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(snoozed) { item in
                    HStack(spacing: 12) {
                        GarmentTile(item: item, height: 40, width: 40, cornerRadius: 8)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.name)
                                .font(.subheadline.weight(.medium))
                            if let date = item.snoozedUntil {
                                Text("Hidden until \(date.formatted(date: .abbreviated, time: .omitted))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Spacer(minLength: 8)
                        Button("Show") {
                            update { item.snoozedUntil = nil }
                        }
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityLabel("Show \(item.name) again")
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)

                    if item.id != snoozed.last?.id {
                        Divider().padding(.leading, 68)
                    }
                }
            }
            .card(padding: 0)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func wear(_ item: WardrobeItem) {
        update { modelContext.insert(WearLog(loggedAt: .now, item: item)) }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func snooze(_ item: WardrobeItem) {
        update {
            item.snoozedUntil = Calendar.current.date(byAdding: .day, value: ForgottenClothes.snoozeDays, to: .now)
        }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    private func update(_ change: () -> Void) {
        withAnimation(.snappy) {
            change()
            try? modelContext.save()
        }
    }
}

/// Shown in the Wardrobe only when something has been forgotten.
struct ForgottenClothesLink: View {
    @AppStorage(ForgottenClothes.daysKey) private var days = ForgottenClothes.defaultDays
    let items: [WardrobeItem]

    var body: some View {
        let count = ForgottenClothes.find(in: items, days: days).count
        if count > 0 {
            DisclosureCard(
                icon: "moon.zzz",
                title: "Forgotten Clothes",
                detail: "\(count.counted("piece")) not worn for \(days) days"
            ) {
                ForgottenClothesView()
            }
        }
    }
}

#Preview {
    NavigationStack {
        ForgottenClothesView()
    }
    .modelContainer(SampleData.createSampleContainer())
}
