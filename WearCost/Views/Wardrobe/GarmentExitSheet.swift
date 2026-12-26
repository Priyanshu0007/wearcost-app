import SwiftUI
import SwiftData

/// Records that a garment was sold or donated, and shows what each wear cost in the end.
struct GarmentExitSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    let item: WardrobeItem

    @State private var exit: GarmentExit
    @State private var priceText: String
    @State private var date: Date

    init(item: WardrobeItem) {
        self.item = item
        _exit = State(initialValue: item.exit ?? .sold)
        _priceText = State(initialValue: item.salePrice.map { $0.formatted(.number.grouping(.never)) } ?? "")
        _date = State(initialValue: item.exitDate ?? .now)
    }

    private var salePrice: Double? { PriceInput.parse(priceText) }
    private var canSave: Bool { exit == .donated || salePrice != nil }

    private var finalCostPerWear: Double {
        let recovered = exit == .sold ? salePrice ?? 0 : 0
        return max(0, item.netCost + (item.salePrice ?? 0) - recovered) / Double(max(1, item.totalWears))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("What happened", selection: $exit.animation(.snappy)) {
                        ForEach(GarmentExit.allCases) { option in
                            Text(option.rawValue).tag(option)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }

                Section {
                    if exit == .sold {
                        HStack {
                            Text("Sold for")
                            Spacer()
                            TextField("0", text: $priceText)
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .accessibilityLabel("Sold for")
                            Text(currencyManager.symbol)
                                .foregroundStyle(.secondary)
                        }
                    }
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                }

                Section {
                    LabeledContent {
                        Text(currencyManager.format(finalCostPerWear))
                            .font(.system(.title3, design: .rounded, weight: .bold))
                            .foregroundStyle(thresholdManager.tier(for: finalCostPerWear).color)
                            .contentTransition(.numericText())
                            .animation(.snappy, value: finalCostPerWear)
                    } label: {
                        Text("Final cost per wear")
                        Text(item.totalWears.counted("wear"))
                    }
                } footer: {
                    Text("\(item.name) moves to Past Garments. You can bring it back any time.")
                }
            }
            .navigationTitle("Sold or Donated")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(!canSave)
                }
            }
        }
        .presentationDetents([.medium, .large])
        // The default half-sheet glass lets the teal log button show through the form.
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }

    private func save() {
        withAnimation(.snappy) {
            item.leaveWardrobe(exit, on: date, salePrice: salePrice)
            try? modelContext.save()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
