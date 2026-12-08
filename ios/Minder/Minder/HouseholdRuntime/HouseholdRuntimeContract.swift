import Foundation
#if canImport(CloudKit)
import CloudKit
#endif

/// Versioned, source-safe values for a future shared Minder projection. This
/// is separate from personal sync and deliberately has no Calendar, Reminders,
/// mailbox, provider, or source-record representation.
nonisolated enum HouseholdRuntimeContract {
    static let version = "1"

    static func present(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

enum HouseholdProjectionAuthority: String, CaseIterable, Codable, Sendable {
    case calendar
    case reminders
    case mailbox
    case provider
    case personalSync

    /// These authorities are always denied; shared projection membership does
    /// not inherit any source or same-person sync permission.
    var mayInheritIntoHousehold: Bool { false }
}

nonisolated struct HouseholdSharedProjection: Codable, Equatable, Sendable, Identifiable {
    let id: HouseholdAuthority.ScopeID
    let subject: HouseholdAuthority.Subject
    let revision: String
    let presentationDigest: HouseholdAuthority.Digest

    init(id: HouseholdAuthority.ScopeID, subject: HouseholdAuthority.Subject, revision: String, presentationDigest: HouseholdAuthority.Digest) throws {
        guard subject.kind.isMinderOwned,
              HouseholdRuntimeContract.present(id.rawValue),
              HouseholdRuntimeContract.present(revision),
              HouseholdRuntimeContract.present(presentationDigest.rawValue) else { throw HouseholdRuntimeError.invalidProjection }
        self.id = id; self.subject = subject; self.revision = revision; self.presentationDigest = presentationDigest
    }
}

nonisolated struct HouseholdAuthenticatedParticipant: Codable, Equatable, Sendable {
    let memberID: HouseholdAuthority.MemberID
    let authenticatedSubject: String
    let participantBinding: String

    init(memberID: HouseholdAuthority.MemberID, authenticatedSubject: String, participantBinding: String) throws {
        guard [memberID.rawValue, authenticatedSubject, participantBinding].allSatisfy(HouseholdRuntimeContract.present) else {
            throw HouseholdRuntimeError.invalidParticipant
        }
        self.memberID = memberID; self.authenticatedSubject = authenticatedSubject; self.participantBinding = participantBinding
    }
}

enum HouseholdInvitationState: String, Codable, Equatable, Sendable {
    case pending
    case accepted
    case declined
    case expired
    case revoked
    case left
    case deleted
}

struct HouseholdInvitation: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let projectionID: HouseholdAuthority.ScopeID
    let subject: HouseholdAuthority.Subject
    let projectionRevision: String
    let inviter: HouseholdAuthenticatedParticipant
    let invitee: HouseholdAuthenticatedParticipant
    let roleValues: [String]
    let createdAt: Date
    let expiresAt: Date
    let state: HouseholdInvitationState

    init(id: String, projectionID: HouseholdAuthority.ScopeID, subject: HouseholdAuthority.Subject, projectionRevision: String, inviter: HouseholdAuthenticatedParticipant, invitee: HouseholdAuthenticatedParticipant, roleValues: [String], createdAt: Date, expiresAt: Date, state: HouseholdInvitationState) throws {
        guard HouseholdRuntimeContract.present(id), HouseholdRuntimeContract.present(projectionID.rawValue), subject.kind.isMinderOwned,
              HouseholdRuntimeContract.present(subject.opaqueID), HouseholdRuntimeContract.present(projectionRevision),
              inviter.memberID != invitee.memberID,
              inviter.authenticatedSubject != invitee.authenticatedSubject,
              inviter.participantBinding != invitee.participantBinding,
              createdAt < expiresAt,
              !roleValues.isEmpty,
              Set(roleValues).count == roleValues.count,
              roleValues.allSatisfy({ HouseholdAuthority.Role(rawValue: $0) != nil }) else { throw HouseholdRuntimeError.invalidInvitation }
        self.id = id; self.projectionID = projectionID; self.subject = subject; self.projectionRevision = projectionRevision; self.inviter = inviter; self.invitee = invitee; self.roleValues = roleValues.sorted(); self.createdAt = createdAt; self.expiresAt = expiresAt; self.state = state
    }
}

struct HouseholdRetentionBoundary: Codable, Equatable, Sendable {
    let policyVersion: String
    let auditRetainedUntil: Date
    let deletedAt: Date?

    func isWellFormed(at now: Date) -> Bool {
        policyVersion == HouseholdRuntimeContract.version && auditRetainedUntil >= now && (deletedAt == nil || deletedAt! <= now)
    }
}

struct HouseholdDeletionReceipt: Codable, Equatable, Sendable {
    let receiptID: String
    let priorReceiptID: String?
    let projectionID: HouseholdAuthority.ScopeID
    let subject: HouseholdAuthority.Subject
    let revision: String
    let projectionDigest: HouseholdAuthority.Digest
    let actor: HouseholdAuthenticatedParticipant
    let deletedAt: Date
    let receiptIssuedAt: Date
    let retention: HouseholdRetentionBoundary
    let audit: HouseholdDeletionAudit
}

/// Deletion has its own complete audit payload because the generic authority
/// event intentionally carries no shared-projection or authenticated-identity
/// fields. Reusing it would make same-actor cross-projection receipts ambiguous.
struct HouseholdDeletionAudit: Codable, Equatable, Sendable {
    let projectionID: HouseholdAuthority.ScopeID
    let subject: HouseholdAuthority.Subject
    let revision: String
    let actor: HouseholdAuthenticatedParticipant
    let targetDigest: HouseholdAuthority.Digest
    let eventID: String
    let receiptID: String
    let priorReceiptID: String?
    let occurredAt: Date
    let deletedAt: Date
    let issuedAt: Date

    var isWellFormed: Bool {
        HouseholdRuntimeContract.present(projectionID.rawValue)
            && subject.kind.isMinderOwned
            && HouseholdRuntimeContract.present(subject.opaqueID)
            && HouseholdRuntimeContract.present(revision)
            && HouseholdRuntimeContract.present(targetDigest.rawValue)
            && HouseholdRuntimeContract.present(eventID)
            && HouseholdRuntimeContract.present(receiptID)
            && occurredAt <= deletedAt && deletedAt <= issuedAt
    }
}

enum HouseholdRuntimeStatus: Equatable, Sendable {
    case unavailable
    case untrustedFixture
    case invitationExpired
    case invitationReplay
    case invitationConflict
    case denied
    case offline
    case conflict
    case accepted(HouseholdInvitation)
    case declined(HouseholdInvitation)
    case revoked(HouseholdInvitation)
    case left(HouseholdInvitation)
    case deleted(HouseholdDeletionReceipt)
}

/// Validates lifecycle-shaped fixture records without treating their identity,
/// CKShare metadata, or invitation state as observed production truth.
enum HouseholdRuntimeFixtureValidator {
    static func observe(_ invitation: HouseholdInvitation, actor: HouseholdAuthenticatedParticipant, projection: HouseholdSharedProjection? = nil, now: Date, prior: HouseholdInvitation? = nil, isOffline: Bool = false) -> HouseholdRuntimeStatus {
        guard actor.memberID == invitation.invitee.memberID || actor.memberID == invitation.inviter.memberID else { return .denied }
        if let prior, prior.id == invitation.id { return prior == invitation ? .invitationReplay : .invitationConflict }
        if isOffline { return .offline }
        if now >= invitation.expiresAt, invitation.state == .pending { return .invitationExpired }
        switch invitation.state {
        case .pending: return .untrustedFixture
        case .accepted:
            guard actor == invitation.invitee,
                  let projection,
                  projection.id == invitation.projectionID,
                  projection.subject == invitation.subject,
                  projection.revision == invitation.projectionRevision else { return .denied }
            return .accepted(invitation)
        case .declined: return actor == invitation.invitee ? .declined(invitation) : .denied
        case .revoked: return actor == invitation.inviter ? .revoked(invitation) : .denied
        case .left: return actor == invitation.invitee ? .left(invitation) : .denied
        case .expired: return .invitationExpired
        case .deleted: return .conflict
        }
    }

    static func deletion(_ receipt: HouseholdDeletionReceipt, now: Date) -> HouseholdRuntimeStatus {
        guard HouseholdRuntimeContract.present(receipt.receiptID), receipt.priorReceiptID != receipt.receiptID,
              HouseholdRuntimeContract.present(receipt.projectionID.rawValue), receipt.subject.kind.isMinderOwned,
              HouseholdRuntimeContract.present(receipt.subject.opaqueID), HouseholdRuntimeContract.present(receipt.revision),
              HouseholdRuntimeContract.present(receipt.projectionDigest.rawValue),
              receipt.deletedAt <= receipt.receiptIssuedAt, receipt.receiptIssuedAt <= now,
              receipt.retention.isWellFormed(at: now), receipt.retention.deletedAt == receipt.deletedAt,
              receipt.audit.isWellFormed,
              receipt.audit.projectionID == receipt.projectionID,
              receipt.audit.subject == receipt.subject,
              receipt.audit.revision == receipt.revision,
              receipt.audit.actor == receipt.actor,
              receipt.audit.targetDigest == receipt.projectionDigest,
              receipt.audit.receiptID == receipt.receiptID,
              receipt.audit.priorReceiptID == receipt.priorReceiptID,
              receipt.audit.deletedAt == receipt.deletedAt,
              receipt.audit.issuedAt == receipt.receiptIssuedAt else { return .denied }
        return .deleted(receipt)
    }
}

/// A compile-checked adapter seam for Apple's canonical `CKShare` sharing
/// primitive. It receives metadata only; it cannot create, save, invite, or
/// accept a share and metadata remains untrusted until runtime gates exist.
#if canImport(CloudKit)
enum HouseholdCloudKitSharingAdapter {
    static func untrustedShareBinding(_ share: CKShare) -> String {
        "ckshare:\(share.recordID.recordName)"
    }
}
#endif

/// Feature-off runtime authority. A future service must prove iCloud/CloudKit
/// capability, observed authenticated participant identity, lifecycle/privacy/
/// retention/incident authority, and two-person consent before issuing this.
struct HouseholdRuntimeAuthority: Sendable { fileprivate init() {} }

enum HouseholdRuntimeBoundary {
    static func authority() -> HouseholdRuntimeAuthority? { nil }

    static func status(for _: HouseholdSharedProjection) -> HouseholdRuntimeStatus { .unavailable }

    static func mayUse(_ authority: HouseholdProjectionAuthority) -> Bool {
        authority.mayInheritIntoHousehold
    }
}

enum HouseholdRuntimeError: Error, Equatable {
    case invalidProjection
    case invalidParticipant
    case invalidInvitation
}
