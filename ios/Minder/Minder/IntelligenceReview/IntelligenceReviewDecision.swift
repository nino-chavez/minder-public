import Foundation

enum IntelligenceReviewDecision: Equatable {
    case choose(IntelligenceReviewChoice)
    case deferred
    case dismiss
    case cancel
}

enum IntelligenceReviewDecisionOutcome: Equatable {
    case applied(IntelligenceReviewDecisionReceipt)
    case deferred(IntelligenceReviewDecisionReceipt)
    case dismissed(IntelligenceReviewDecisionReceipt)
    case cancelled
    case rejected(IntelligenceReviewRejection)
}

enum IntelligenceReviewRejection: Error, Equatable {
    case notReady
    case missingEvidenceSignature
    case targetMissing
    case targetChanged
    case evidenceChanged
    case choiceNotOffered
    case missingMinderOwnedEffect
    case effectTargetChanged
    case effectEvidenceChanged
    case effectTargetVersionChanged
    case effectCurrentValueChanged
    case effectChoiceNotAllowed
    case persistenceFailed
    case idempotencyCollision
    case sourceWriteAttempt
}

/// Privacy-minimized receipt. It retains exact opaque identity and signatures,
/// not titles, source text, provider identifiers, or human-entered evidence.
struct IntelligenceReviewDecisionReceipt: Equatable {
    let receiptID: UUID
    let idempotencyKey: UUID
    let proposalID: UUID
    let targetKind: String
    let targetOpaqueID: String
    let targetVersion: String
    let evidenceSignature: String
    let commandFingerprint: String
    let decision: IntelligenceReviewDecisionKind
    let localEffectID: UUID?
    let decidedAt: Date
}

enum IntelligenceReviewDecisionKind: String, Equatable {
    case applied
    case deferred
    case dismissed
    case keptSeparate
    case correctionRequested
}
