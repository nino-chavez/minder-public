enum TravelReadinessAssumption: String, CaseIterable, Equatable, Hashable, Sendable {
    case domesticity
    case bagPlan
    case terminal
    case travelerNeeds

    var title: String {
        switch self {
        case .domesticity: "Domestic or international"
        case .bagPlan: "Checked-bag plan"
        case .terminal: "Airport terminal"
        case .travelerNeeds: "Traveler time needs"
        }
    }
}
