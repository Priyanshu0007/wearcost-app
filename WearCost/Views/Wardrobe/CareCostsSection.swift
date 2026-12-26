import SwiftUI
import SwiftData

/// What a garment has cost to clean, repair and alter, on its detail screen.
struct CareCostsSection: View {
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var currencyManager = CurrencyManager.shared
    let item: WardrobeItem

    @State private var showingAddSheet = false

    private var expenses: [CareExpense] {
        (item.careExpenses ?? []).sorted { $0.date > $1.date }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Care Costs")
                    .font(.headline)
                Spacer()
                if item.careCost > 0 {
                    Text(currencyManager.formatShort(item.careCost))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if expenses.isEmpty {
                    Text("Cleaning, repairs and alterations count towards the cost per wear.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                } else {
                    ForEach(expenses) { expense in
                        row(expense)
                        Divider().padding(.leading, 16)
                    }
                }

                Button {
                    showingAddSheet = true
                } label: {
                    Label("Add Care Cost", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
            }
            .card(padding: 0)
        }
        .padding(.top, 8)
        .sheet(isPresented: $showingAddSheet) {
            AddCareExpenseSheet(item: item)
        }
    }

    private func row(_ expense: CareExpense) -> some View {
        HStack(spacing: 12) {
            Image(systemName: expense.careKind.iconName)
                .foregroundStyle(.secondary)
                .frame(width: 24)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(expense.note ?? expense.careKind.rawValue)
                    .font(.subheadline.weight(.medium))
                Text(subtitle(for: expense))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Text(currencyManager.formatShort(expense.amount))
                .font(.subheadline.weight(.semibold).monospacedDigit())

            Button(role: .destructive) {
                delete(expense)
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Delete \(expense.note ?? expense.careKind.rawValue), \(currencyManager.formatShort(expense.amount))")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
    }

    /// The kind moves here when a note takes the title.
    private func subtitle(for expense: CareExpense) -> String {
        let day = expense.date.formatted(date: .abbreviated, time: .omitted)
        return expense.note == nil ? day : "\(expense.careKind.rawValue), \(day)"
    }

    private func delete(_ expense: CareExpense) {
        withAnimation(.snappy) {
            modelContext.delete(expense)
            try? modelContext.save()
        }
    }
}

struct AddCareExpenseSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var currencyManager = CurrencyManager.shared
    @ObservedObject private var thresholdManager = ThresholdManager.shared
    @FocusState private var isAmountFocused: Bool

    let item: WardrobeItem

    @State private var kind: CareKind = .cleaning
    @State private var amountText = ""
    @State private var date: Date = .now
    @State private var note = ""

    private var amount: Double? {
        PriceInput.parse(amountText).flatMap { $0 > 0 ? $0 : nil }
    }

    var body: some View {
        let newCost = (item.netCost + (amount ?? 0)) / Double(max(1, item.totalWears))

        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Amount")
                        Spacer()
                        TextField("0", text: $amountText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .focused($isAmountFocused)
                            .accessibilityLabel("Amount")
                        Text(currencyManager.symbol)
                            .foregroundStyle(.secondary)
                    }
                    Picker("Type", selection: $kind) {
                        ForEach(CareKind.allCases) { kind in
                            Label(kind.rawValue, systemImage: kind.iconName).tag(kind)
                        }
                    }
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                    TextField("Note, e.g. New soles (optional)", text: $note)
                }

                Section {
                    LabeledContent("Cost per wear") {
                        HStack(spacing: 6) {
                            if amount != nil {
                                Text(currencyManager.format(item.costPerWear))
                                    .foregroundStyle(.secondary)
                                Image(systemName: "arrow.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .accessibilityLabel("rises to")
                            }
                            Text(currencyManager.format(newCost))
                                .foregroundStyle(thresholdManager.tier(for: newCost).color)
                                .contentTransition(.numericText())
                        }
                        .font(.system(.body, design: .rounded, weight: .semibold))
                        .animation(.snappy, value: newCost)
                    }
                }
            }
            .navigationTitle("Add Care Cost")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { save() }
                        .disabled(amount == nil)
                }
            }
            .onAppear { isAmountFocused = true }
        }
    }

    private func save() {
        guard let amount else { return }
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        withAnimation(.snappy) {
            modelContext.insert(CareExpense(
                kind: kind,
                amount: amount,
                date: date,
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                item: item
            ))
            try? modelContext.save()
        }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        dismiss()
    }
}
