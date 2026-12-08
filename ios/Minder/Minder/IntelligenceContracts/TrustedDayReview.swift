import Foundation

public enum ProposalGenerationKind: String, Codable, CaseIterable, Equatable, Sendable {
    case deterministic
    case onDeviceModel
    case manual
}

public enum ProposalState: String, Codable, CaseIterable, Equatable, Sendable {
    case draft
    case readyForReview
    case deferred
    case accepted
    case rejected
    case dismissed
    case expired
    case invalidated
}

public enum ProposalChoice: String, Codable, CaseIterable, Equatable, Sendable {
    case showTogether
    case linkRelated
    case keepSeparate
    case chooseMinderPresentation
    case reviewSource
    case edit
    case saveMinderDraft
    case applyMinderOwnedChange
    case deferProposal = "defer"
    case dismiss
    case cancel
}

public enum ProposalVisibleEffect: String, Codable, CaseIterable, Equatable, Sendable {
    case showTogetherInMinder
    case linkDistinctMinderRows
    case retainSeparateMinderRows
    case retainConflictWithLocalPresentation
    case createReviewedMinderDraft
    case updateMinderOwnedActivityOrOverlay
    case applyMinderRoutine
    case linkMinderOwnedTask
    case prepareReviewedLeavePlan
    case noChange
}

public enum ProposalScope: String, Codable, CaseIterable, Equatable, Sendable {
    case exactTargetsOnly
    case minderPresentationOnly
    case minderOwnedChangeOnly
}

public struct DeterministicExplanation: Codable, Equatable, Sendable {
    public let templateID: String
    public let evidenceIDs: [SourceEvidenceID]

    public init(templateID: String, evidenceIDs: [SourceEvidenceID]) {
        self.templateID = templateID
        self.evidenceIDs = evidenceIDs
    }
}

public struct ReviewProposal: Codable, Equatable, Sendable {
    public let id: ReviewProposalID
    public let candidateID: IntelligenceCandidateID?
    public let exactTargets: [ExactTargetIdentity]
    public let evidenceSignature: String
    public let deterministicExplanation: DeterministicExplanation
    public let generationKind: ProposalGenerationKind
    public let choices: [ProposalChoice]
    public let visibleEffect: ProposalVisibleEffect
    public let scope: ProposalScope
    public let hardExclusions: [HardExclusion]
    public let assumptions: [String]
    public let uncertainty: ConfidenceBand
    public let state: ProposalState
    public let createdAt: Date
    public let expiresAt: Date?
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: ReviewProposalID,
        candidateID: IntelligenceCandidateID?,
        exactTargets: [ExactTargetIdentity],
        evidenceSignature: String,
        deterministicExplanation: DeterministicExplanation,
        generationKind: ProposalGenerationKind,
        choices: [ProposalChoice],
        visibleEffect: ProposalVisibleEffect,
        scope: ProposalScope,
        hardExclusions: [HardExclusion],
        assumptions: [String],
        uncertainty: ConfidenceBand,
        state: ProposalState,
        createdAt: Date,
        expiresAt: Date?,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.candidateID = candidateID
        self.exactTargets = exactTargets
        self.evidenceSignature = evidenceSignature
        self.deterministicExplanation = deterministicExplanation
        self.generationKind = generationKind
        self.choices = choices
        self.visibleEffect = visibleEffect
        self.scope = scope
        self.hardExclusions = hardExclusions
        self.assumptions = assumptions
        self.uncertainty = uncertainty
        self.state = state
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.contractVersion = contractVersion
    }
}

public enum DecisionResult: String, Codable, CaseIterable, Equatable, Sendable {
    case noChange
    case minderOwnedChangeApplied
    case recoveryAvailable
    case failed
}

public enum RecoveryKind: String, Codable, CaseIterable, Equatable, Sendable {
    case undo
    case openExactReview
    case none
}

public struct UndoRecoveryReceipt: Codable, Equatable, Sendable {
    public let kind: RecoveryKind
    public let opaqueRecoveryID: String?
    public let expiresAt: Date?

    public init(kind: RecoveryKind, opaqueRecoveryID: String?, expiresAt: Date?) {
        self.kind = kind
        self.opaqueRecoveryID = opaqueRecoveryID
        self.expiresAt = expiresAt
    }
}

public struct DecisionReceipt: Codable, Equatable, Sendable {
    public let id: DecisionReceiptID
    public let proposalID: ReviewProposalID
    public let exactTargets: [ExactTargetIdentity]
    public let evidenceSignature: String
    public let selectedChoice: ProposalChoice
    public let scope: ProposalScope
    public let reviewedAt: Date
    public let appliedAt: Date?
    public let recovery: UndoRecoveryReceipt
    public let result: DecisionResult
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: DecisionReceiptID,
        proposalID: ReviewProposalID,
        exactTargets: [ExactTargetIdentity],
        evidenceSignature: String,
        selectedChoice: ProposalChoice,
        scope: ProposalScope,
        reviewedAt: Date,
        appliedAt: Date?,
        recovery: UndoRecoveryReceipt,
        result: DecisionResult,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.proposalID = proposalID
        self.exactTargets = exactTargets
        self.evidenceSignature = evidenceSignature
        self.selectedChoice = selectedChoice
        self.scope = scope
        self.reviewedAt = reviewedAt
        self.appliedAt = appliedAt
        self.recovery = recovery
        self.result = result
        self.contractVersion = contractVersion
    }
}

public extension TrustedDayContractValidator {
    static func validate(_ proposal: ReviewProposal) throws {
        guard !proposal.exactTargets.isEmpty else {
            throw TrustedDayContractValidationError.proposalHasNoTargets
        }
    }

    static func validate(_ receipt: DecisionReceipt, for proposal: ReviewProposal) throws {
        guard receipt.proposalID == proposal.id,
              receipt.exactTargets == proposal.exactTargets,
              receipt.evidenceSignature == proposal.evidenceSignature,
              receipt.scope == proposal.scope else {
            throw TrustedDayContractValidationError.receiptTargetMismatch
        }
        guard proposal.choices.contains(receipt.selectedChoice) else {
            throw TrustedDayContractValidationError.receiptChoiceNotOffered
        }
    }
}
