import Foundation

struct TravelReadinessTarget: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity
    let milestone: TravelReadinessMilestone
    let airportReadyAt: Date
    let routeArrivalTarget: Date
    let destination: ExactDestination
    let departureAt: Date?
    let boardingAt: Date?
    let checkInDeadlineAt: Date?
    let bagDropDeadlineAt: Date?
    let securityCheckInBufferSeconds: TimeInterval
    let parkingTransitBufferSeconds: TimeInterval
    let personalBufferSeconds: TimeInterval
    let isDepartureFallback: Bool
    let sourceEvidenceIDs: [SourceEvidenceID]
    let evidenceSignature: String
    let oldestSourceObservationAt: Date
    let sourceEvidenceFreshThrough: Date

    func hasCurrentSourceEvidence(at date: Date) -> Bool {
        date < sourceEvidenceFreshThrough
    }
}
