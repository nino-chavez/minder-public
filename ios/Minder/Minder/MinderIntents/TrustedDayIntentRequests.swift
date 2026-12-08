import Foundation

/// Typed, app-owned requests that a future App Intent, Shortcut, widget, or
/// control may hand to Minder's normal navigation and review shell. They carry
/// no persistence or action authority.
public nonisolated enum TrustedDayIntentRequest: Codable, Equatable, Sendable {
    case openToday
    case openNamedDayView(TrustedDayNamedDayViewTarget)
    case startReviewedDraft(TrustedDayReviewedDraftTarget)
    case openNextExactReview(TrustedDayExactReviewTarget)
    case showCurrentLeavePlan(TrustedDayCurrentLeavePlan)
    case returnToAllSources
}

/// Opaque identity for an app-owned leave plan. A system surface can ask to
/// open this identity, but it cannot provide or replace the plan's facts.
public nonisolated struct TrustedDayLeavePlanID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

/// A Day view is addressed by its exact identity, displayed name, membership,
/// and creation/update incarnation. A name alone can never select a view.
public nonisolated struct TrustedDayNamedDayViewTarget: Codable, Equatable, Sendable {
    public let id: DayViewID
    public let name: String
    public let membership: DayViewMembership
    public let createdAt: Date
    public let updatedAt: Date
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: DayViewID,
        name: String,
        membership: DayViewMembership,
        createdAt: Date,
        updatedAt: Date,
        contractVersion: TrustedDayContractVersion = .v1
    ) {
        self.id = id
        self.name = name
        self.membership = membership
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.contractVersion = contractVersion
    }
}

/// Opens review for a single exact source or Minder-owned target. It never
/// represents a decision or a permission to save a draft.
public nonisolated struct TrustedDayExactReviewTarget: Codable, Equatable, Sendable {
    public let proposalID: ReviewProposalID
    public let exactTarget: ExactTargetIdentity
    public let evidenceSignature: String
    public let contractVersion: TrustedDayContractVersion

    public init(
        proposalID: ReviewProposalID,
        exactTarget: ExactTargetIdentity,
        evidenceSignature: String,
        contractVersion: TrustedDayContractVersion = .v1
    ) {
        self.proposalID = proposalID
        self.exactTarget = exactTarget
        self.evidenceSignature = evidenceSignature
        self.contractVersion = contractVersion
    }
}

/// A draft request is still only a request to open normal in-app review. The
/// person must explicitly choose Save in that review before any Minder-owned
/// data may change.
public nonisolated struct TrustedDayReviewedDraftTarget: Codable, Equatable, Sendable {
    public let review: TrustedDayExactReviewTarget

    public init(review: TrustedDayExactReviewTarget) {
        self.review = review
    }
}

/// The only leave-plan input accepted from a system surface. The app resolves
/// this opaque ID and exact target against its authoritative current plans.
public nonisolated struct TrustedDayLeavePlanTarget: Codable, Equatable, Sendable {
    public let id: TrustedDayLeavePlanID
    public let exactTarget: ExactTargetIdentity
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: TrustedDayLeavePlanID,
        exactTarget: ExactTargetIdentity,
        contractVersion: TrustedDayContractVersion = .v1
    ) {
        self.id = id
        self.exactTarget = exactTarget
        self.contractVersion = contractVersion
    }
}

/// Bounded, app-owned current leave-plan display data. It is resolved by the
/// intent router and deliberately contains no route, source record, alert, or
/// mutation command.
public nonisolated struct TrustedDayCurrentLeavePlan: Codable, Equatable, Sendable {
    public let id: TrustedDayLeavePlanID
    public let exactTarget: ExactTargetIdentity
    public let leaveBy: Date
    public let evidenceSignature: String
    public let evidenceIDs: [SourceEvidenceID]
    public let generatedAt: Date
    public let expiresAt: Date
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: TrustedDayLeavePlanID,
        exactTarget: ExactTargetIdentity,
        leaveBy: Date,
        evidenceSignature: String,
        evidenceIDs: [SourceEvidenceID],
        generatedAt: Date,
        expiresAt: Date,
        contractVersion: TrustedDayContractVersion = .v1
    ) {
        self.id = id
        self.exactTarget = exactTarget
        self.leaveBy = leaveBy
        self.evidenceSignature = evidenceSignature
        self.evidenceIDs = evidenceIDs
        self.generatedAt = generatedAt
        self.expiresAt = expiresAt
        self.contractVersion = contractVersion
    }
}

public nonisolated enum TrustedDayIntentRejection: Error, Equatable, Sendable {
    case featureDisabled
    case missingDayView
    case ambiguousDayViewName
    case dayViewDoesNotMatchExactTarget
    case invalidDayView
    case missingReviewProposal
    case reviewProposalIsNotCurrent
    case reviewProposalTargetMismatch
    case reviewedDraftIsNotOffered
    case missingLeavePlan
    case ambiguousLeavePlan
    case leavePlanTargetMismatch
    case leavePlanMissingEvidence
    case leavePlanIsStale
}
