import SwiftUI
import SwiftData

struct TripsView: View {
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @State private var showingNewTrip = false
    @State private var openTrip: Trip?

    var body: some View {
        let upcoming = trips.filter { !$0.isOver }
        let past = Array(trips.filter(\.isOver).reversed())

        VStack(alignment: .leading, spacing: 14) {
            if trips.isEmpty {
                emptyState
            } else {
                ForEach(upcoming) { trip in
                    card(trip)
                }

                if !past.isEmpty {
                    Text("Past Trips")
                        .font(.headline)
                        .padding(.horizontal, 4)
                        .padding(.top, 10)
                    ForEach(past) { trip in
                        card(trip)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingNewTrip = true
                } label: {
                    Label("New Trip", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showingNewTrip) {
            NewTripSheet { openTrip = $0 }
        }
        .navigationDestination(item: $openTrip) { trip in
            TripDetailView(trip: trip)
        }
    }

    private func card(_ trip: Trip) -> some View {
        Button {
            openTrip = trip
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trip.destination)
                            .font(.headline)
                        Text(trip.dateText)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Image(systemName: trip.weather.symbolName)
                        .symbolRenderingMode(.hierarchical)
                        .font(.title2)
                        .foregroundStyle(trip.weather.report.temperatureBand.color)
                        .accessibilityHidden(true)
                }

                HStack(spacing: -10) {
                    ForEach(trip.garments.prefix(6)) { item in
                        GarmentTile(item: item, height: 40, width: 40, cornerRadius: 20)
                            .background(Color(uiColor: .secondarySystemGroupedBackground), in: Circle())
                            .overlay {
                                Circle().strokeBorder(Color(uiColor: .secondarySystemGroupedBackground), lineWidth: 2)
                            }
                    }
                    Spacer(minLength: 16)
                    Text(trip.packedText)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(trip.isFullyPacked ? AnyShapeStyle(Color.tierHigh) : AnyShapeStyle(.secondary))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No trips planned", systemImage: "suitcase")
        } description: {
            Text("Say where and when, and get a packing list from your own wardrobe that suits the weather.")
        } actions: {
            Button {
                showingNewTrip = true
            } label: {
                Label("Plan a Trip", systemImage: "plus")
            }
            .buttonStyle(PrimaryActionButtonStyle())
            .frame(maxWidth: 240)
        }
        .containerRelativeFrame(.vertical) { height, _ in height * 0.7 }
    }
}

extension Trip {
    /// "2 – 5 Jan 2027, 4 days"
    var dateText: String {
        guard startDate < endDate else {
            return startDate.formatted(date: .abbreviated, time: .omitted)
        }
        let range = (startDate..<endDate).formatted(.interval.day().month(.abbreviated).year())
        return "\(range), \(dayCount.counted("day"))"
    }

    var isFullyPacked: Bool { totalCount > 0 && packedCount == totalCount }

    var packedText: String {
        if totalCount == 0 { return "Nothing to pack yet" }
        return isFullyPacked ? "All packed" : "\(packedCount) of \(totalCount) packed"
    }
}
