enum TravelReadinessBlocker: Equatable, Hashable, Sendable {
    case conflictingFact(SourceFieldMeaning)
    case invalidFact(SourceFieldMeaning)
    case staleFact(SourceFieldMeaning)
    case mismatchedTargetEvidence
    case mismatchedReviewedAirport
    case mismatchedReadinessProfile
    case missingOperationalMilestone
    case missingReviewedDepartureLead
    case missingReviewedAirport
}
