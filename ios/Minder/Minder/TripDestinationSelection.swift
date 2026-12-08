import Foundation

enum TripDestinationSelection: Hashable {
    case newTrip
    case existingTrip(UUID)

    var tripID: UUID? {
        guard case .existingTrip(let id) = self else { return nil }
        return id
    }
}
