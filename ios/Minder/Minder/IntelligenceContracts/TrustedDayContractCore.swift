import Foundation

nonisolated public enum TrustedDayContractVersion: String, Codable, CaseIterable, Equatable, Sendable {
    case v1
    /// Reserved for explicit compatibility tests and future migrations. `v1`
    /// remains the only current contract accepted by product boundaries.
    case v2

    public static let current = TrustedDayContractVersion.v1
}

public enum SourceAdapterKind: String, Codable, CaseIterable, Equatable, Sendable {
    case calendar
    case reminders
    case taskProvider
    case minder
    case trip
    case selectedIntake
}

nonisolated public struct ConfiguredSourceScopeID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

nonisolated public struct OpaqueSourceIdentity: Codable, Equatable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

public struct OpaqueOccurrenceIdentity: Codable, Equatable, Hashable, Sendable {
    public let rawValue: String

    public init(rawValue: String) {
        self.rawValue = rawValue
    }
}

nonisolated public struct ConfiguredSourceScope: Codable, Equatable, Sendable {
    public let id: ConfiguredSourceScopeID
    public let adapterKind: SourceAdapterKind
    public let exactSourceIdentity: OpaqueSourceIdentity
    public let displayName: String
    public let contractVersion: TrustedDayContractVersion

    public init(
        id: ConfiguredSourceScopeID,
        adapterKind: SourceAdapterKind,
        exactSourceIdentity: OpaqueSourceIdentity,
        displayName: String,
        contractVersion: TrustedDayContractVersion = .current
    ) {
        self.id = id
        self.adapterKind = adapterKind
        self.exactSourceIdentity = exactSourceIdentity
        self.displayName = displayName
        self.contractVersion = contractVersion
    }
}

public enum SourcePermissionState: String, Codable, CaseIterable, Equatable, Sendable {
    case notRequested
    case authorized
    case denied
    case restricted
    case revoked
    case unavailable
}

public enum SourceRefreshState: String, Codable, CaseIterable, Equatable, Sendable {
    case current
    case refreshing
    case stale
    case failed
    case removed
    case unsupported
}

public enum SourceCompleteness: String, Codable, CaseIterable, Equatable, Sendable {
    case complete
    case partial
    case unavailable
}

public enum SourceRecordKind: String, Codable, CaseIterable, Equatable, Sendable {
    case calendarEvent
    case reminder
    case externalTask
    case minderActivity
    case minderTask
    case tripSegment
    case selectedIntake
}

public enum SourceFieldMeaning: String, Codable, CaseIterable, Equatable, Sendable {
    case title
    case start
    case end
    case due
    case boarding
    case gateReady
    case checkInDeadline
    case bagDropDeadline
    case departure
    case arrival
    case airportReady
    case leaveBy
    case location
    case timeZone
    case securityCheckInBuffer
    case routeDuration
    case parkingTransitBuffer
    case personalBuffer
    case person
    case preparation
    case status
}

nonisolated public struct SourceEvidenceID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

public struct IntelligenceCandidateID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

nonisolated public struct ReviewProposalID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

public struct DecisionReceiptID: Codable, Equatable, Hashable, Sendable {
    public let rawValue: UUID

    public init(rawValue: UUID) {
        self.rawValue = rawValue
    }
}

nonisolated public struct ExactTargetIdentity: Codable, Equatable, Hashable, Sendable {
    public let kind: SourceRecordKind
    public let opaqueID: String

    public init(kind: SourceRecordKind, opaqueID: String) {
        self.kind = kind
        self.opaqueID = opaqueID
    }
}
