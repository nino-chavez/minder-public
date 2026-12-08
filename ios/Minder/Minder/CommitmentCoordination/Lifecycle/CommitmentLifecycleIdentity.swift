import Foundation

/// Exact provider-owned identity. Values are opaque: Minder may compare and
/// retain them, but must not infer a relationship from a title or a URL.
struct CommitmentLifecycleIdentity: Codable, Equatable, Hashable, Sendable {
    let sourceID: OpaqueSourceIdentity
    let accountID: String
    let calendarID: String
    let recordID: String
    let occurrenceID: OpaqueOccurrenceIdentity
    let seriesID: String?
    let sourceVersion: String
    let evidenceID: SourceEvidenceID

    init(
        sourceID: OpaqueSourceIdentity,
        accountID: String,
        calendarID: String,
        recordID: String,
        occurrenceID: OpaqueOccurrenceIdentity,
        seriesID: String?,
        sourceVersion: String,
        evidenceID: SourceEvidenceID
    ) {
        self.sourceID = sourceID
        self.accountID = accountID
        self.calendarID = calendarID
        self.recordID = recordID
        self.occurrenceID = occurrenceID
        self.seriesID = seriesID
        self.sourceVersion = sourceVersion
        self.evidenceID = evidenceID
    }
}

/// A trusted producer's immutable claim about one exact provider occurrence.
/// Construction is file-private: production cannot mint lifecycle authority
/// until an adapter can prove every field from a single provider read.
struct CommitmentLifecycleExactOccurrenceAuthority: Equatable, Sendable {
    let identity: CommitmentLifecycleIdentity
    let sourceSnapshotID: UUID

    fileprivate init(identity: CommitmentLifecycleIdentity, sourceSnapshotID: UUID) {
        self.identity = identity
        self.sourceSnapshotID = sourceSnapshotID
    }
}

/// The production boundary deliberately has no issuer yet. Callers fail
/// closed instead of asserting account, calendar, record, or series identity.
enum CommitmentLifecycleRuntimeAuthority {
    static func unavailable() -> CommitmentLifecycleExactOccurrenceAuthority? { nil }
}

#if DEBUG
/// Synthetic-fixture seam only. This type is absent from Release products.
enum CommitmentLifecycleFixtureAuthorityIssuer {
    static func issue(
        identity: CommitmentLifecycleIdentity,
        sourceSnapshotID: UUID
    ) -> CommitmentLifecycleExactOccurrenceAuthority {
        .init(identity: identity, sourceSnapshotID: sourceSnapshotID)
    }
}
#endif

enum CommitmentLifecycleProviderState: String, Codable, CaseIterable, Equatable, Sendable {
    case active
    case canceled
    case tentative
    case outOfOffice
    case workingLocation
}

enum CommitmentLifecycleParticipantRole: String, Codable, CaseIterable, Equatable, Sendable {
    case organizer
    case invitee
    case unknown
}

enum CommitmentLifecycleRSVP: String, Codable, CaseIterable, Equatable, Sendable {
    case needsAction
    case accepted
    case declined
    case tentative
    case notApplicable
}

enum CommitmentLifecycleAvailability: String, Codable, CaseIterable, Equatable, Sendable {
    case busy
    case free
    case tentative
    case unavailable
    case redacted
}

enum CommitmentLifecycleRecurrence: Codable, Equatable, Sendable {
    case single
    case seriesMember(seriesID: String, originalOccurrenceID: OpaqueOccurrenceIdentity)
    case exception(seriesID: String, originalOccurrenceID: OpaqueOccurrenceIdentity)
}

enum CommitmentLifecycleTime: Codable, Equatable, Sendable {
    case allDay(localDate: String, timeZoneID: String)
    case timed(start: Date, end: Date, timeZoneID: String)
}

enum CommitmentLifecycleMaterialAvailability: String, Codable, CaseIterable, Equatable, Sendable {
    case available
    case missing
    case expired
    case redacted
}

struct CommitmentLifecycleMaterialReference: Codable, Equatable, Sendable {
    /// Exact lifecycle identity supplied by the provider's source-link. A
    /// version is not sufficient: material must remain bound to one record
    /// occurrence and the evidence that observed it.
    let binding: CommitmentLifecycleIdentity
    let opaqueReference: String
    let metadataType: String
    let sourceVersion: String
    let availability: CommitmentLifecycleMaterialAvailability

    /// Deliberately excludes a body, a filename, a URL body, and provider
    /// credentials. A caller may show a source handoff only after review.
    init(
        binding: CommitmentLifecycleIdentity,
        opaqueReference: String,
        metadataType: String,
        sourceVersion: String,
        availability: CommitmentLifecycleMaterialAvailability
    ) {
        self.binding = binding
        self.opaqueReference = opaqueReference
        self.metadataType = metadataType
        self.sourceVersion = sourceVersion
        self.availability = availability
    }
}

struct CommitmentLifecycleSourceLink: Codable, Equatable, Sendable {
    /// The immutable identity embedded in a provider handoff/link. Keeping it
    /// whole prevents a caller from separately asserting account, calendar,
    /// record, or occurrence fields for a material reference.
    let binding: CommitmentLifecycleIdentity
    let opaqueReference: String
}
