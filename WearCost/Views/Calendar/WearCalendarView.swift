import SwiftUI
import SwiftData

/// A diary of what was worn: a month at a glance, and the pieces of the selected day.
struct WearCalendarView: View {
    @State private var month: Date = .now
    @State private var selectedDay: Date = Calendar.current.startOfDay(for: .now)

    private var isShowingToday: Bool {
        Calendar.current.isDateInToday(selectedDay) && isCurrentMonth
    }

    private var isCurrentMonth: Bool {
        Calendar.current.isDate(month, equalTo: .now, toGranularity: .month)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                WearMonthView(month: month, selectedDay: $selectedDay, canMoveForward: !isCurrentMonth, move: move)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 640)
                    .frame(maxWidth: .infinity)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("Calendar")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Today") {
                        withAnimation(.snappy) {
                            month = .now
                            selectedDay = Calendar.current.startOfDay(for: .now)
                        }
                    }
                    .disabled(isShowingToday)
                }
            }
        }
    }

    private func move(by months: Int) {
        let calendar = Calendar.current
        guard let target = calendar.date(byAdding: .month, value: months, to: month),
              target <= .now || calendar.isDate(target, equalTo: .now, toGranularity: .month),
              let start = calendar.dateInterval(of: .month, for: target)?.start else { return }

        withAnimation(.snappy) {
            month = target
            let isThisMonth = calendar.isDate(target, equalTo: .now, toGranularity: .month)
            selectedDay = isThisMonth ? calendar.startOfDay(for: .now) : start
        }
    }
}

/// Reads one month of wears at a time, so a long history doesn't slow the calendar down.
private struct WearMonthView: View {
    @Environment(\.modelContext) private var modelContext
    @Query private var logs: [WearLog]

    let month: Date
    @Binding var selectedDay: Date
    let canMoveForward: Bool
    let move: (Int) -> Void

    @State private var showingLogSheet = false

    init(month: Date, selectedDay: Binding<Date>, canMoveForward: Bool, move: @escaping (Int) -> Void) {
        self.month = month
        _selectedDay = selectedDay
        self.canMoveForward = canMoveForward
        self.move = move

        let interval = Calendar.current.dateInterval(of: .month, for: month) ?? DateInterval(start: month, duration: 0)
        let start = interval.start
        let end = interval.end
        _logs = Query(
            filter: #Predicate<WearLog> { $0.loggedAt >= start && $0.loggedAt < end },
            sort: \WearLog.loggedAt
        )
    }

    var body: some View {
        let days = WearDiary.byDay(logs, date: \.loggedAt)

        VStack(spacing: 14) {
            VStack(spacing: 12) {
                monthHeader
                grid(days)
            }
            .card(padding: 12)
            .simultaneousGesture(
                DragGesture(minimumDistance: 40).onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) * 1.5 else { return }
                    move(drag.translation.width < 0 ? 1 : -1)
                }
            )

            if !logs.isEmpty {
                MetricRow {
                    MetricView(label: "Days logged", value: days.count.formatted())
                    MetricView(label: "Wears", value: logs.count.formatted())
                    MetricView(label: "Different pieces", value: Set(logs.compactMap(\.item?.id)).count.formatted())
                }
                .card(padding: 14)
            }

            daySection(days[selectedDay] ?? [])
        }
        .sheet(isPresented: $showingLogSheet) {
            DailyLogSheetView(date: selectedDay)
        }
    }

    // MARK: - Month
    private var monthHeader: some View {
        HStack(spacing: 0) {
            Text(month.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .contentTransition(.numericText())
                .padding(.leading, 6)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            monthButton("Previous Month", systemImage: "chevron.left") { move(-1) }
            monthButton("Next Month", systemImage: "chevron.right") { move(1) }
                .disabled(!canMoveForward)
        }
    }

    private func monthButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: systemImage)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
    }

    private func grid(_ days: [Date: [WearLog]]) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)

        return LazyVGrid(columns: columns, spacing: 4) {
            ForEach(Array(WearDiary.weekdaySymbols().enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            ForEach(Array(WearDiary.grid(for: month).enumerated()), id: \.offset) { _, day in
                if let day {
                    DayCell(
                        day: day,
                        logs: days[day] ?? [],
                        isSelected: day == selectedDay
                    ) {
                        UISelectionFeedbackGenerator().selectionChanged()
                        withAnimation(.snappy) { selectedDay = day }
                    }
                } else {
                    Color.clear.accessibilityHidden(true)
                }
            }
        }
        // Seven columns can't grow past this; the selected day below follows the full text size.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    // MARK: - Selected Day
    private func daySection(_ logs: [WearLog]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text(selectedDay.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                if !logs.isEmpty {
                    Text(logs.count.counted("piece"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                if logs.isEmpty {
                    Text("Nothing logged for this day.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                } else {
                    ForEach(logs) { log in
                        if let item = log.item {
                            row(item, log: log)
                            Divider().padding(.leading, 76)
                        }
                    }
                }

                Button {
                    showingLogSheet = true
                } label: {
                    Label(logs.isEmpty ? "Log Outfit" : "Add More", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(Rectangle())
                }
            }
            .card(padding: 0)
        }
        .padding(.top, 8)
    }

    private func row(_ item: WardrobeItem, log: WearLog) -> some View {
        HStack(spacing: 0) {
            NavigationLink {
                ItemDetailView(item: item)
            } label: {
                HStack(spacing: 12) {
                    GarmentTile(item: item, height: 48, width: 48, cornerRadius: 10)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name)
                            .font(.subheadline.weight(.medium))
                        Text(item.exit.map { "\(item.category), since \($0.rawValue.lowercased())" } ?? item.category)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)

            Button(role: .destructive) {
                delete(log)
            } label: {
                Image(systemName: "trash")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(item.name) from this day")
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .padding(.vertical, 8)
    }

    private func delete(_ log: WearLog) {
        withAnimation(.snappy) {
            modelContext.delete(log)
            try? modelContext.save()
        }
    }
}

private struct DayCell: View {
    let day: Date
    let logs: [WearLog]
    let isSelected: Bool
    let onTap: () -> Void

    private var isToday: Bool { Calendar.current.isDateInToday(day) }
    private var isFuture: Bool { day > .now }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.day()))
                    .font(.footnote.weight(isToday || isSelected ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(numberStyle)
                    .frame(minWidth: 24, minHeight: 24)
                    .background {
                        if isSelected { Circle().fill(Color.accentFill) }
                    }

                if let cover = WearDiary.cover(of: logs) {
                    GarmentTile(item: cover, height: 34, width: 34, cornerRadius: 8)
                } else {
                    Color.clear.frame(width: 34, height: 34)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isFuture)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)))
        .accessibilityValue(logs.isEmpty ? "Nothing logged" : logs.count.counted("piece"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var numberStyle: AnyShapeStyle {
        if isSelected { return AnyShapeStyle(.white) }
        if isFuture { return AnyShapeStyle(.tertiary) }
        return isToday ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary)
    }
}

#Preview {
    WearCalendarView()
        .modelContainer(SampleData.createSampleContainer())
}
