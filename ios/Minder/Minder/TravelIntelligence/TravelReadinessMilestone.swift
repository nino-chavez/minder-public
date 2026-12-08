enum TravelReadinessMilestone: String, Codable, CaseIterable, Equatable, Sendable {
    case explicitAirportReady
    case checkInDeadline
    case bagDropDeadline
    case gateReady
    case boarding
    case reviewedDepartureLead

    var title: String {
        switch self {
        case .explicitAirportReady: "reviewed airport-arrival target"
        case .checkInDeadline: "check-in deadline"
        case .bagDropDeadline: "bag-drop deadline"
        case .gateReady: "gate-ready deadline"
        case .boarding: "boarding time"
        case .reviewedDepartureLead: "reviewed departure-based target"
        }
    }
}
