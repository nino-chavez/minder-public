import Foundation

nonisolated public struct DayViewID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

nonisolated public enum DayViewMembership: Codable, Equatable, Sendable {
    case allConfigured
    case exact([ConfiguredSourceScopeID])
}

public enum DayViewKind: String, Codable, CaseIterable, Equatable, Sendable {
    case builtInAllSources
    case saved
}

public struct DayView: Codable, Equatable, Sendable {
    public let id: DayViewID
    public let name: String
    public let kind: DayViewKind
    public let membership: DayViewMembership
    public let sortOrder: Int
    public let createdAt: Date
    public let updatedAt: Date
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: DayViewID,
        name: String,
        kind: DayViewKind,
        membership: DayViewMembership,
        sortOrder: Int,
        createdAt: Date,
        updatedAt: Date,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.membership = membership
        self.sortOrder = sortOrder
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.contractVersion = contractVersion
    }
}

public enum AffectedItemCountState: String, Codable, CaseIterable, Equatable, Sendable {
    case known
    case unknown
}

public struct AffectedItemCount: Codable, Equatable, Sendable {
    public let state: AffectedItemCountState
    public let value: Int?

    public init(state: AffectedItemCountState, value: Int?) {
        self.state = state
        self.value = value
    }
}

public enum ViewCompleteness: String, Codable, CaseIterable, Equatable, Sendable {
    case current
    case partial
}

public enum SafetyCoverage: String, Codable, CaseIterable, Equatable, Sendable {
    case complete
    case limited
}

nonisolated public struct ProjectedSourceStatus: Codable, Equatable, Sendable {
    public let configuredScope: ConfiguredSourceScope
    public let permissionState: SourcePermissionState
    public let refreshState: SourceRefreshState
    public let completeness: SourceCompleteness
    public let lastSuccessfulObservationAt: Date?
    public let retainedEvidencePolicy: RetainedEvidencePolicy
    public let issueReason: SourceIssueReason?
    public let recoveryRoute: SourceRecoveryRoute

    public init(
        configuredScope: ConfiguredSourceScope,
        permissionState: SourcePermissionState,
        refreshState: SourceRefreshState,
        completeness: SourceCompleteness,
        lastSuccessfulObservationAt: Date?,
        retainedEvidencePolicy: RetainedEvidencePolicy,
        issueReason: SourceIssueReason?,
        recoveryRoute: SourceRecoveryRoute
    ) {
        self.configuredScope = configuredScope
        self.permissionState = permissionState
        self.refreshState = refreshState
        self.completeness = completeness
        self.lastSuccessfulObservationAt = lastSuccessfulObservationAt
        self.retainedEvidencePolicy = retainedEvidencePolicy
        self.issueReason = issueReason
        self.recoveryRoute = recoveryRoute
    }
}

public enum ConflictDisclosureReason: String, Codable, CaseIterable, Equatable, Sendable {
    case overlappingTime
    case conflictingScheduleFact
    case unavailableComparisonEvidence
}

public struct PrivacySafeOverlapWindow: Codable, Equatable, Sendable {
    public let start: Date
    public let end: Date

    public init(start: Date, end: Date) {
        self.start = start
        self.end = end
    }
}

/// Deliberately excludes raw source records and excluded-source fields.
public struct PrivacySafeConflictDisclosure: Codable, Equatable, Sendable {
    public let id: UUID
    public let visibleTarget: ExactTargetIdentity
    public let allowedSourceLabel: String?
    public let allowedOverlapWindow: PrivacySafeOverlapWindow?
    public let reason: ConflictDisclosureReason
    public let freshness: SourceRefreshState
    public let reviewRoute: SourceRecoveryRoute

    public init(
        id: UUID,
        visibleTarget: ExactTargetIdentity,
        allowedSourceLabel: String?,
        allowedOverlapWindow: PrivacySafeOverlapWindow?,
        reason: ConflictDisclosureReason,
        freshness: SourceRefreshState,
        reviewRoute: SourceRecoveryRoute
    ) {
        self.id = id
        self.visibleTarget = visibleTarget
        self.allowedSourceLabel = allowedSourceLabel
        self.allowedOverlapWindow = allowedOverlapWindow
        self.reason = reason
        self.freshness = freshness
        self.reviewRoute = reviewRoute
    }
}

public struct TrustedProjection: Codable, Equatable, Sendable {
    public let id: UUID
    public let dayViewID: DayViewID
    public let includedSnapshotIDs: [UUID]
    public let sourceStatuses: [ProjectedSourceStatus]
    public let relationshipIDs: [UUID]
    public let visibleEvidenceIDs: [SourceEvidenceID]
    public let excludedSourceCount: Int
    public let affectedItemCount: AffectedItemCount
    public let crossViewConflictDisclosures: [PrivacySafeConflictDisclosure]
    public let unresolvedRelationshipIDs: [UUID]
    public let viewCompleteness: ViewCompleteness
    public let safetyCoverage: SafetyCoverage
    public let generatedAt: Date
    public let expiresAt: Date?
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: UUID,
        dayViewID: DayViewID,
        includedSnapshotIDs: [UUID],
        sourceStatuses: [ProjectedSourceStatus],
        relationshipIDs: [UUID],
        visibleEvidenceIDs: [SourceEvidenceID],
        excludedSourceCount: Int,
        affectedItemCount: AffectedItemCount,
        crossViewConflictDisclosures: [PrivacySafeConflictDisclosure],
        unresolvedRelationshipIDs: [UUID],
        viewCompleteness: ViewCompleteness,
        safetyCoverage: SafetyCoverage,
        generatedAt: Date,
        expiresAt: Date?,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.dayViewID = dayViewID
        self.includedSnapshotIDs = includedSnapshotIDs
        self.sourceStatuses = sourceStatuses
        self.relationshipIDs = relationshipIDs
        self.visibleEvidenceIDs = visibleEvidenceIDs
        self.excludedSourceCount = excludedSourceCount
        self.affectedItemCount = affectedItemCount
        self.crossViewConflictDisclosures = crossViewConflictDisclosures
        self.unresolvedRelationshipIDs = unresolvedRelationshipIDs
        self.viewCompleteness = viewCompleteness
        self.safetyCoverage = safetyCoverage
        self.generatedAt = generatedAt
        self.expiresAt = expiresAt
        self.contractVersion = contractVersion
    }
}

public enum TrustedDayContractValidationError: Error, Equatable, Sendable {
    case exactDayViewHasNoSources
    case dayViewHasDuplicateSourceScope
    case invalidDayViewKindMembership
    case knownAffectedItemCountMissingValue
    case unknownAffectedItemCountHasValue
    case negativeAffectedItemCount
    case proposalHasNoTargets
    case receiptTargetMismatch
    case receiptChoiceNotOffered
}

public enum TrustedDayContractValidator {
    public static func validate(_ dayView: DayView) throws {
        switch (dayView.kind, dayView.membership) {
        case (.builtInAllSources, .allConfigured):
            return
        case (.saved, .exact):
            try validate(dayView.membership)
        default:
            throw TrustedDayContractValidationError.invalidDayViewKindMembership
        }
    }

    public static func validate(_ count: AffectedItemCount) throws {
        switch (count.state, count.value) {
        case (.known, nil):
            throw TrustedDayContractValidationError.knownAffectedItemCountMissingValue
        case (.unknown, .some):
            throw TrustedDayContractValidationError.unknownAffectedItemCountHasValue
        case (.known, let value?) where value < 0:
            throw TrustedDayContractValidationError.negativeAffectedItemCount
        default:
            return
        }
    }

    public static func validate(_ membership: DayViewMembership) throws {
        guard case let .exact(sourceScopeIDs) = membership else { return }
        guard !sourceScopeIDs.isEmpty else {
            throw TrustedDayContractValidationError.exactDayViewHasNoSources
        }
        guard Set(sourceScopeIDs).count == sourceScopeIDs.count else {
            throw TrustedDayContractValidationError.dayViewHasDuplicateSourceScope
        }
    }
}
