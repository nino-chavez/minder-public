import Foundation

public enum FieldEvidenceKind: String, Codable, CaseIterable, Equatable, Sendable {
    case sourceField
    case reviewedValue
    case deterministicDerivation
    case userSelectedRange
}

/// A bounded field value, not a source record or raw source payload.
public enum SourceFieldValue: Codable, Equatable, Sendable {
    case text(String)
    case instant(Date)
    case durationSeconds(Int)
    case integer(Int)
    case boolean(Bool)
}

public enum FieldVisibility: String, Codable, CaseIterable, Equatable, Sendable {
    case activeView
    case sourceInspectionOnly
    case neverCrossView
}

public struct FieldEvidence: Codable, Equatable, Sendable {
    public let meaning: SourceFieldMeaning
    public let kind: FieldEvidenceKind
    public let opaqueFieldReference: String
    public let valueFingerprint: String
    public let value: SourceFieldValue
    public let visibility: FieldVisibility
    public let observedAt: Date
    public let sourceVersion: String

    public init(
        meaning: SourceFieldMeaning,
        kind: FieldEvidenceKind,
        opaqueFieldReference: String,
        valueFingerprint: String,
        value: SourceFieldValue,
        visibility: FieldVisibility,
        observedAt: Date,
        sourceVersion: String
    ) {
        self.meaning = meaning
        self.kind = kind
        self.opaqueFieldReference = opaqueFieldReference
        self.valueFingerprint = valueFingerprint
        self.value = value
        self.visibility = visibility
        self.observedAt = observedAt
        self.sourceVersion = sourceVersion
    }
}

public enum RetainedEvidencePolicy: String, Codable, CaseIterable, Equatable, Sendable {
    case doNotDisplay
    case labeledLastKnown
}

public enum SourceIssueReason: String, Codable, CaseIterable, Equatable, Sendable {
    case permissionDenied
    case permissionRevoked
    case refreshFailed
    case stale
    case removed
    case unsupported
    case unavailable
}

public enum SourceRecoveryRouteKind: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case viewSource
    case openExactReview
    case openSettings
    case retryRefresh
    case reconfigureSource
    case removeFromDayView
}

nonisolated public enum SourceRecoveryRoute: Codable, Equatable, Sendable {
    case none
    case action(kind: SourceRecoveryRouteKind, opaqueRouteID: String)

    public var kind: SourceRecoveryRouteKind {
        switch self {
        case .none: .none
        case let .action(kind, _): kind
        }
    }

    public var opaqueRouteID: String? {
        switch self {
        case .none: nil
        case let .action(_, opaqueRouteID): opaqueRouteID
        }
    }
}

public struct SourceEvidence: Codable, Equatable, Sendable {
    public let id: SourceEvidenceID
    public let configuredSourceScopeID: ConfiguredSourceScopeID
    public let exactSourceIdentity: OpaqueSourceIdentity
    public let occurrenceIdentity: OpaqueOccurrenceIdentity?
    public let recordKind: SourceRecordKind
    public let fieldEvidence: [FieldEvidence]
    public let observedAt: Date
    public let sourceVersion: String
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: SourceEvidenceID,
        configuredSourceScopeID: ConfiguredSourceScopeID,
        exactSourceIdentity: OpaqueSourceIdentity,
        occurrenceIdentity: OpaqueOccurrenceIdentity?,
        recordKind: SourceRecordKind,
        fieldEvidence: [FieldEvidence],
        observedAt: Date,
        sourceVersion: String,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.configuredSourceScopeID = configuredSourceScopeID
        self.exactSourceIdentity = exactSourceIdentity
        self.occurrenceIdentity = occurrenceIdentity
        self.recordKind = recordKind
        self.fieldEvidence = fieldEvidence
        self.observedAt = observedAt
        self.sourceVersion = sourceVersion
        self.contractVersion = contractVersion
    }
}

public struct SourceSnapshot: Codable, Equatable, Sendable {
    public let id: UUID
    public let adapterKind: SourceAdapterKind
    public let configuredScope: ConfiguredSourceScope
    public let permissionState: SourcePermissionState
    public let refreshState: SourceRefreshState
    public let completeness: SourceCompleteness
    public let observedAt: Date
    public let lastSuccessfulObservationAt: Date?
    public let retainedEvidencePolicy: RetainedEvidencePolicy
    public let issueReason: SourceIssueReason?
    public let recoveryRoute: SourceRecoveryRoute
    public let sourceVersion: String
    public let evidenceIDs: [SourceEvidenceID]
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: UUID,
        adapterKind: SourceAdapterKind,
        configuredScope: ConfiguredSourceScope,
        permissionState: SourcePermissionState,
        refreshState: SourceRefreshState,
        completeness: SourceCompleteness,
        observedAt: Date,
        lastSuccessfulObservationAt: Date?,
        retainedEvidencePolicy: RetainedEvidencePolicy,
        issueReason: SourceIssueReason?,
        recoveryRoute: SourceRecoveryRoute,
        sourceVersion: String,
        evidenceIDs: [SourceEvidenceID],
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.adapterKind = adapterKind
        self.configuredScope = configuredScope
        self.permissionState = permissionState
        self.refreshState = refreshState
        self.completeness = completeness
        self.observedAt = observedAt
        self.lastSuccessfulObservationAt = lastSuccessfulObservationAt
        self.retainedEvidencePolicy = retainedEvidencePolicy
        self.issueReason = issueReason
        self.recoveryRoute = recoveryRoute
        self.sourceVersion = sourceVersion
        self.evidenceIDs = evidenceIDs
        self.contractVersion = contractVersion
    }
}
