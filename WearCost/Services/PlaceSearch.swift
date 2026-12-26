import Combine
import Foundation
import MapKit

/// City suggestions while a destination is typed.
@MainActor
final class PlaceSearch: NSObject, ObservableObject, MKLocalSearchCompleterDelegate {
    struct Place: Equatable {
        var name: String
        var latitude: Double
        var longitude: Double
    }

    @Published private(set) var suggestions: [MKLocalSearchCompletion] = []

    private let completer = MKLocalSearchCompleter()

    override init() {
        super.init()
        completer.delegate = self
        completer.resultTypes = .address
        completer.addressFilter = MKAddressFilter(including: [.locality, .administrativeArea, .country])
    }

    func update(query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespaces)
        if trimmed.count < 2 {
            completer.cancel()
            suggestions = []
        } else {
            completer.queryFragment = trimmed
        }
    }

    func clear() {
        completer.cancel()
        suggestions = []
    }

    func place(for suggestion: MKLocalSearchCompletion) async -> Place? {
        let response = try? await MKLocalSearch(request: MKLocalSearch.Request(completion: suggestion)).start()
        guard let coordinate = response?.mapItems.first?.location.coordinate else { return nil }
        return Place(name: suggestion.title, latitude: coordinate.latitude, longitude: coordinate.longitude)
    }

    func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) {
        suggestions = Array(completer.results.prefix(4))
    }

    func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: Error) {
        // Typing the name still works without suggestions.
        suggestions = []
    }
}
