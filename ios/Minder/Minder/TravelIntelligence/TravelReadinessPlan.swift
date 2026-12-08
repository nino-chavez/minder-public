import Foundation

struct TravelReadinessPlan: Equatable, Sendable {
    let target: TravelReadinessTarget
    let routeEstimate: TravelEstimate
    let leaveBy: Date
    let generatedAt: Date

    init(
        target: TravelReadinessTarget,
        routeEstimate: TravelEstimate,
        generatedAt: Date
    ) throws {
        guard routeEstimate.occurrenceKey == target.exactTarget.opaqueID else {
            throw TravelReadinessPlanError.occurrenceMismatch
        }
        guard routeEstimate.destinationFingerprint == target.destination.fingerprintSource else {
            throw TravelReadinessPlanError.destinationMismatch
        }
        guard routeEstimate.readinessEvidenceSignature == target.evidenceSignature else {
            throw TravelReadinessPlanError.evidenceMismatch
        }
        guard routeEstimate.readinessMilestone == target.milestone else {
            throw TravelReadinessPlanError.milestoneMismatch
        }
        guard !target.sourceEvidenceIDs.isEmpty else {
            throw TravelReadinessPlanError.missingSourceEvidence
        }
        guard target.sourceEvidenceIDs.count == Set(target.sourceEvidenceIDs).count else {
            throw TravelReadinessPlanError.duplicateSourceEvidence
        }
        guard target.hasCurrentSourceEvidence(at: generatedAt) else {
            throw TravelReadinessPlanError.staleReadinessEvidence
        }
        guard abs(routeEstimate.expectedArrivalDate.timeIntervalSince(target.routeArrivalTarget)) < 1 else {
            throw TravelReadinessPlanError.arrivalTargetMismatch
        }
        guard routeEstimate.calculatedAt <= generatedAt,
              !routeEstimate.isStale(at: generatedAt) else {
            throw TravelReadinessPlanError.staleEstimate
        }

        self.target = target
        self.routeEstimate = routeEstimate
        leaveBy = routeEstimate.expectedDepartureDate
        self.generatedAt = generatedAt
    }
}
