import SwiftUI
import SwiftData

struct OutfitCardView: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    let outfit: SavedOutfit

    @State private var recentlyLogged = false
    @State private var showingDeleteConfirmation = false

    var body: some View {
        let pieces = outfit.wearableItems

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(outfit.name)
                        .font(.headline)
                    Text("\(outfit.occasion), \(lastWornText)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()

                Menu {
                    Button(role: .destructive) {
                        showingDeleteConfirmation = true
                    } label: {
                        Label("Delete Outfit", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Color.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More options for \(outfit.name)")
                .padding(.top, -10)
                .padding(.trailing, -12)
                .confirmationDialog(
                    "Delete \(outfit.name)?",
                    isPresented: $showingDeleteConfirmation,
                    titleVisibility: .visible
                ) {
                    Button("Delete Outfit", role: .destructive) { deleteOutfit() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text("The garments and their wear history stay in your wardrobe.")
                }
            }

            if pieces.isEmpty {
                Text("None of these garments are in your wardrobe any more.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(pieces) { item in
                            VStack(spacing: 4) {
                                GarmentTile(item: item, height: 68, width: 68, cornerRadius: 10)
                                Text(item.name)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.center)
                                    .frame(width: 68)
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                }
                .padding(.horizontal, -16)

                HStack(alignment: .center, spacing: 12) {
                    MetricView(
                        label: "Avg. per wear",
                        value: currencyManager.format(outfit.averageCPW),
                        valueColor: thresholdManager.tier(for: outfit.averageCPW).color
                    )

                    Button {
                        logOutfitWear()
                    } label: {
                        Label(
                            recentlyLogged ? "Logged" : "Log Outfit",
                            systemImage: recentlyLogged ? "checkmark" : "plus"
                        )
                        .contentTransition(.symbolEffect(.replace))
                    }
                    .buttonStyle(TintedActionButtonStyle(fillsWidth: false))
                    .disabled(recentlyLogged)
                }
            }
        }
        .card()
    }

    private var lastWornText: String {
        guard let lastWorn = outfit.lastWorn else { return "not worn yet" }
        if Calendar.current.isDateInToday(lastWorn) { return "worn today" }
        return "worn \(lastWorn.formatted(.relative(presentation: .named)))"
    }

    private func logOutfitWear() {
        guard !recentlyLogged else { return }

        withAnimation(.snappy) {
            guard outfit.logWear(in: modelContext) > 0 else { return }
            recentlyLogged = true
        }
        guard recentlyLogged else { return }

        UINotificationFeedbackGenerator().notificationOccurred(.success)

        Task {
            try? await Task.sleep(for: .seconds(2.5))
            withAnimation(.snappy) { recentlyLogged = false }
        }
    }

    private func deleteOutfit() {
        withAnimation(.snappy) {
            modelContext.delete(outfit)
            try? modelContext.save()
        }
    }
}
