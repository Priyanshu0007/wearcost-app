import SwiftUI

/// Sheet allowing the user to configure custom formula thresholds for High, Moderate, and Low CPW tiers.
struct EditThresholdsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared

    @State private var highText: String = ""
    @State private var moderateText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                // Section 1: Overview Explanation
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("What counts as good value?")
                            .font(.headline)

                        Text("Set the cost per wear at which a garment moves between high, moderate and low utility.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }

                // Section 2: Input Thresholds
                Section {
                    // High Utility Cutoff
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Circle()
                                .fill(Color.tierHigh)
                                .frame(width: 10, height: 10)
                            Text("High utility below")
                                .font(.subheadline.weight(.semibold))
                        }

                        HStack {
                            Text(currencyManager.symbol)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.secondary)

                            TextField("0.00", text: $highText)
                                .keyboardType(.decimalPad)
                                .font(.body.monospacedDigit())

                            // Quick adjust buttons
                            HStack(spacing: 8) {
                                Button {
                                    adjustHigh(by: -stepAmount)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title2)
                                        .frame(width: 40, height: 44)
                                        .accessibilityLabel("Lower cutoff")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    adjustHigh(by: stepAmount)
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .frame(width: 40, height: 44)
                                        .accessibilityLabel("Raise cutoff")
                                        .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("Garments under this cost per wear are high utility.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    // Moderate Utility Cutoff
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Circle()
                                .fill(Color.tierModerate)
                                .frame(width: 10, height: 10)
                            Text("Moderate utility up to")
                                .font(.subheadline.weight(.semibold))
                        }

                        HStack {
                            Text(currencyManager.symbol)
                                .font(.body.weight(.medium))
                                .foregroundStyle(.secondary)

                            TextField("0.00", text: $moderateText)
                                .keyboardType(.decimalPad)
                                .font(.body.monospacedDigit())

                            // Quick adjust buttons
                            HStack(spacing: 8) {
                                Button {
                                    adjustModerate(by: -stepAmount)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .font(.title2)
                                        .frame(width: 40, height: 44)
                                        .accessibilityLabel("Lower cutoff")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    adjustModerate(by: stepAmount)
                                } label: {
                                    Image(systemName: "plus.circle.fill")
                                        .font(.title2)
                                        .frame(width: 40, height: 44)
                                        .accessibilityLabel("Raise cutoff")
                                        .foregroundStyle(Color.accentColor)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        Text("Garments above this are low utility.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("Cutoffs")
                } footer: {
                    if !isValid {
                        Text("The moderate cutoff has to be higher than the high cutoff, and both above zero.")
                            .foregroundStyle(Color.tierLow)
                    }
                }

                // Section 3: Live Preview
                Section("Preview") {
                    let highVal = parsedHigh ?? thresholdManager.highThreshold
                    let modVal = parsedModerate ?? thresholdManager.moderateThreshold

                    HStack {
                        Circle().fill(Color.tierHigh).frame(width: 10, height: 10)
                        Text("High Utility")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("< \(currencyManager.format(highVal)) / wear")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.tierHigh)
                    }

                    HStack {
                        Circle().fill(Color.tierModerate).frame(width: 10, height: 10)
                        Text("Moderate Utility")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("\(currencyManager.format(highVal)) – \(currencyManager.format(modVal)) / wear")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.tierModerate)
                    }

                    HStack {
                        Circle().fill(Color.tierLow).frame(width: 10, height: 10)
                        Text("Low Utility")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Text("> \(currencyManager.format(modVal)) / wear")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.tierLow)
                    }
                }

                // Section 4: Presets & Defaults
                Section("Suggested") {
                    let recommended = ThresholdManager.recommendedDefaults(for: currencyManager.selectedCurrencyCode)
                    Button {
                        applyValues(high: recommended.high, moderate: recommended.moderate)
                    } label: {
                        HStack {
                            Image(systemName: "wand.and.stars")
                                .foregroundStyle(Color.accentColor)
                            Text("Recommended for \(currencyManager.selectedCurrencyCode)")
                            Spacer()
                            Text("\(currencyManager.formatShort(recommended.high)) and \(currencyManager.formatShort(recommended.moderate))")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Edit Tiers")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        saveChanges()
                    }
                    .disabled(!isValid)
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                highText = formatForInput(thresholdManager.highThreshold)
                moderateText = formatForInput(thresholdManager.moderateThreshold)
            }
        }
    }

    private var parsedHigh: Double? {
        PriceInput.parse(highText)
    }

    private var parsedModerate: Double? {
        PriceInput.parse(moderateText)
    }

    private var isValid: Bool {
        guard let h = parsedHigh, let m = parsedModerate else { return false }
        return h > 0 && m > h
    }

    private var stepAmount: Double {
        let currentHigh = parsedHigh ?? thresholdManager.highThreshold
        if currentHigh >= 1000 {
            return 100
        } else if currentHigh >= 100 {
            return 10
        } else if currentHigh >= 10 {
            return 1
        } else {
            return 0.5
        }
    }

    private func adjustHigh(by delta: Double) {
        let current = parsedHigh ?? thresholdManager.highThreshold
        let newHigh = max(0.5, current + delta)
        highText = formatForInput(newHigh)
    }

    private func adjustModerate(by delta: Double) {
        let current = parsedModerate ?? thresholdManager.moderateThreshold
        let newMod = max(1.0, current + delta)
        moderateText = formatForInput(newMod)
    }

    private func applyValues(high: Double, moderate: Double) {
        let generator = UIImpactFeedbackGenerator(style: .light)
        generator.impactOccurred()

        withAnimation {
            highText = formatForInput(high)
            moderateText = formatForInput(moderate)
        }
    }

    private func formatForInput(_ value: Double) -> String {
        if value.truncatingRemainder(dividingBy: 1) == 0 {
            return String(format: "%.0f", value)
        } else {
            return value.formatted(.number.precision(.fractionLength(2)).grouping(.never))
        }
    }

    private func saveChanges() {
        guard let h = parsedHigh, let m = parsedModerate, isValid else { return }

        thresholdManager.setCustomThresholds(high: h, moderate: m)

        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)

        dismiss()
    }
}
