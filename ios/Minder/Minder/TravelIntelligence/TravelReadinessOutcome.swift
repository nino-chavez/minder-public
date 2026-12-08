enum TravelReadinessOutcome: Equatable, Sendable {
    case ready(TravelReadinessTarget)
    case needsReview(Set<TravelReadinessAssumption>)
    case blocked(Set<TravelReadinessBlocker>)
}
