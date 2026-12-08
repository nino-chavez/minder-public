import Foundation

public enum IntelligenceCandidateKind: String, Codable, CaseIterable, Equatable, Sendable {
    case relationship
    case travelReadiness
    case preparation
    case sourceHealth
}

public enum DeterministicSignal: String, Codable, CaseIterable, Equatable, Sendable {
    case exactSourceIdentity
    case exactOccurrenceIdentity
    case reviewedRelationship
    case matchingTimeWindow
    case changedEvidenceSignature
    case explicitKeepSeparate
    case conflictingField
}

public enum ModelSignalKind: String, Codable, CaseIterable, Equatable, Sendable {
    case labelSimilarity
    case commitmentRole
    case boundedTravelFact
}

public struct ModelSignal: Codable, Equatable, Sendable {
    public let kind: ModelSignalKind
    public let modelVersion: String
    public let outputFingerprint: String

    public init(kind: ModelSignalKind, modelVersion: String, outputFingerprint: String) {
        self.kind = kind
        self.modelVersion = modelVersion
        self.outputFingerprint = outputFingerprint
    }
}

public enum ConfidenceBand: String, Codable, CaseIterable, Equatable, Sendable {
    case exact
    case likely
    case ambiguous
    case conflicting
    case rejected
}

public enum HardExclusion: String, Codable, CaseIterable, Equatable, Sendable {
    case sourceUnavailable
    case permissionDenied
    case exactTargetMissing
    case changedEvidence
    case conflictingField
    case userKeptSeparate
    case privacyBoundary
    case sourceWriteRequired
    case expiredEvidence
}

public enum RelationshipKind: String, Codable, CaseIterable, Equatable, Sendable {
    case sameCommitment
    case related
    case separate
    case conflict
    case unresolved
}

public struct IntelligenceCandidate: Codable, Equatable, Sendable {
    public let id: IntelligenceCandidateID
    public let kind: IntelligenceCandidateKind
    public let proposedRelationship: RelationshipKind?
    public let evidenceIDs: [SourceEvidenceID]
    public let exactTargets: [ExactTargetIdentity]
    public let deterministicSignals: [DeterministicSignal]
    public let modelSignals: [ModelSignal]
    public let hardExclusions: [HardExclusion]
    public let confidenceBand: ConfidenceBand
    public let createdAt: Date
    public let expiresAt: Date?
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: IntelligenceCandidateID,
        kind: IntelligenceCandidateKind,
        proposedRelationship: RelationshipKind?,
        evidenceIDs: [SourceEvidenceID],
        exactTargets: [ExactTargetIdentity],
        deterministicSignals: [DeterministicSignal],
        modelSignals: [ModelSignal] = [],
        hardExclusions: [HardExclusion] = [],
        confidenceBand: ConfidenceBand,
        createdAt: Date,
        expiresAt: Date?,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.kind = kind
        self.proposedRelationship = proposedRelationship
        self.evidenceIDs = evidenceIDs
        self.exactTargets = exactTargets
        self.deterministicSignals = deterministicSignals
        self.modelSignals = modelSignals
        self.hardExclusions = hardExclusions
        self.confidenceBand = confidenceBand
        self.createdAt = createdAt
        self.expiresAt = expiresAt
        self.contractVersion = contractVersion
    }
}

public struct ReviewedRelationship: Codable, Equatable, Sendable {
    public let id: UUID
    public let memberEvidenceIDs: [SourceEvidenceID]
    public let relationship: RelationshipKind
    public let evidenceSignature: String
    public let reviewedAt: Date?
    public let invalidatedAt: Date?
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: UUID,
        memberEvidenceIDs: [SourceEvidenceID],
        relationship: RelationshipKind,
        evidenceSignature: String,
        reviewedAt: Date?,
        invalidatedAt: Date?,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.memberEvidenceIDs = memberEvidenceIDs
        self.relationship = relationship
        self.evidenceSignature = evidenceSignature
        self.reviewedAt = reviewedAt
        self.invalidatedAt = invalidatedAt
        self.contractVersion = contractVersion
    }
}
