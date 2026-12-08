import Foundation
import SwiftData

enum TravelUpdateDecision: String, Codable, Equatable {
    case accepted
    case rejected
}

/// A privacy-minimized, durable receipt for one reviewed Trip update.
///
/// It retains stable identifiers and one-way fingerprints only. Parsed source
/// text, candidate values, URLs, mailbox content, and provider credentials are
/// deliberately excluded.
@Model
final class TravelUpdateDecisionRecord {
    @Attribute(.unique) var id: UUID
    @Attribute(.unique) var decisionIdentity: String
    var proposalID: UUID
    var targetTripID: UUID
    var targetSegmentID: UUID
    var targetSegmentVersion: Int
    var resultSegmentVersion: Int?
    var sourceInputFingerprint: String
    var dedupeIdentity: String
    var decisionRaw: String
    var decidedAt: Date

    init(
        id: UUID = UUID(),
        decisionIdentity: String,
        proposalID: UUID,
        targetTripID: UUID,
        targetSegmentID: UUID,
        targetSegmentVersion: Int,
        resultSegmentVersion: Int?,
        sourceInputFingerprint: String,
        dedupeIdentity: String,
        decision: TravelUpdateDecision,
        decidedAt: Date
    ) {
        self.id = id
        self.decisionIdentity = decisionIdentity
        self.proposalID = proposalID
        self.targetTripID = targetTripID
        self.targetSegmentID = targetSegmentID
        self.targetSegmentVersion = targetSegmentVersion
        self.resultSegmentVersion = resultSegmentVersion
        self.sourceInputFingerprint = sourceInputFingerprint
        self.dedupeIdentity = dedupeIdentity
        decisionRaw = decision.rawValue
        self.decidedAt = decidedAt
    }

    var decision: TravelUpdateDecision {
        TravelUpdateDecision(rawValue: decisionRaw) ?? .rejected
    }
}
