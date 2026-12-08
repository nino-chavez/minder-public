import Foundation

struct ReviewedAirportDestination: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity
    let destination: ExactDestination
    let evidence: FieldEvidence
    let reviewedAt: Date

    init?(
        exactTarget: ExactTargetIdentity,
        destination: ExactDestination,
        evidence: FieldEvidence,
        reviewedAt: Date
    ) {
        guard evidence.meaning == .location,
              evidence.kind == .reviewedValue || evidence.kind == .userSelectedRange,
              case .text = evidence.value else {
            return nil
        }

        self.exactTarget = exactTarget
        self.destination = destination
        self.evidence = evidence
        self.reviewedAt = reviewedAt
    }

    var evidenceSignature: String {
        [
            exactTarget.kind.rawValue,
            exactTarget.opaqueID,
            destination.fingerprintSource,
            evidence.valueFingerprint,
            evidence.sourceVersion,
            String(Int(reviewedAt.timeIntervalSince1970))
        ].joined(separator: "|")
    }
}
