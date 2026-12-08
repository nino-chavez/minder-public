import Foundation
import Testing
@testable import Minder

@MainActor
struct HouseholdRuntimeContractTests {
    private let now = Date(timeIntervalSince1970: 1_802_000_000)

    @Test func projectionRejectsRawSourcesAndNeverInheritsSourceOrPersonalSyncAuthority() throws {
        #expect(throws: HouseholdRuntimeError.invalidProjection) {
            try HouseholdSharedProjection(id: scopeID, subject: .init(kind: .calendar, opaqueID: "calendar-id"), revision: "v1", presentationDigest: digest("projection"))
        }
        for authority in HouseholdProjectionAuthority.allCases {
            #expect(!HouseholdRuntimeBoundary.mayUse(authority))
        }
    }

    @Test func invitationRequiresDistinctAuthenticatedPeopleAndLeastPrivilegeRoles() throws {
        #expect(throws: HouseholdRuntimeError.invalidInvitation) {
            try invitation(inviter: owner, invitee: owner, roles: ["viewer"])
        }
        #expect(throws: HouseholdRuntimeError.invalidInvitation) {
            try invitation(roles: ["viewer", "viewer"])
        }
        #expect(throws: HouseholdRuntimeError.invalidInvitation) {
            try invitation(roles: ["owner"])
        }
    }

    @Test func inviteAcceptDeclineExpiryAndReplayStayDistinct() throws {
        let pending = try invitation()
        #expect(HouseholdRuntimeFixtureValidator.observe(pending, actor: invitee, now: now) == .untrustedFixture)
        let accepted = try invitation(state: .accepted)
        let declined = try invitation(id: "declined", state: .declined)
        #expect(HouseholdRuntimeFixtureValidator.observe(accepted, actor: invitee, now: now) == .denied)
        #expect(HouseholdRuntimeFixtureValidator.observe(accepted, actor: invitee, projection: try projection(), now: now) == .accepted(accepted))
        let sameMemberDifferentIdentity = try participant("invitee", subject: "apple-other", binding: "ck-other")
        #expect(HouseholdRuntimeFixtureValidator.observe(accepted, actor: sameMemberDifferentIdentity, projection: try projection(), now: now) == .denied)
        #expect(HouseholdRuntimeFixtureValidator.observe(declined, actor: invitee, now: now) == .declined(declined))
        let expired = try invitation(expiresAt: now)
        #expect(HouseholdRuntimeFixtureValidator.observe(expired, actor: invitee, now: now) == .invitationExpired)
        #expect(HouseholdRuntimeFixtureValidator.observe(pending, actor: invitee, now: now, prior: pending) == .invitationReplay)
    }

    @Test func personMismatchOfflineRevokeAndSelfLeaveRemainDistinct() throws {
        let pending = try invitation()
        let stranger = try participant("stranger", subject: "apple-stranger", binding: "ck-stranger")
        #expect(HouseholdRuntimeFixtureValidator.observe(pending, actor: stranger, now: now) == .denied)
        #expect(HouseholdRuntimeFixtureValidator.observe(pending, actor: invitee, now: now, isOffline: true) == .offline)
        let revoked = try invitation(state: .revoked)
        let left = try invitation(id: "left", state: .left)
        #expect(HouseholdRuntimeFixtureValidator.observe(revoked, actor: invitee, now: now) == .denied)
        #expect(HouseholdRuntimeFixtureValidator.observe(revoked, actor: owner, now: now) == .revoked(revoked))
        #expect(HouseholdRuntimeFixtureValidator.observe(left, actor: invitee, now: now) == .left(left))
        #expect(HouseholdRuntimeFixtureValidator.observe(left, actor: owner, now: now) == .denied)
    }

    @Test func deletionRequiresRetentionBoundaryAndContentFreeAuditReceipt() throws {
        let receipt = deletionReceipt()
        #expect(HouseholdRuntimeFixtureValidator.deletion(receipt, now: now) == .deleted(receipt))
        let invalid = deletionReceipt(auditProjectionID: .init(rawValue: "other-projection"))
        #expect(HouseholdRuntimeFixtureValidator.deletion(invalid, now: now) == .denied)
        let sameMemberDifferentBinding = try participant("owner", subject: "apple-other", binding: "ck-other")
        let crossProjectionReuse = deletionReceipt(auditActor: sameMemberDifferentBinding)
        #expect(HouseholdRuntimeFixtureValidator.deletion(crossProjectionReuse, now: now) == .denied)
    }

    @Test func fixtureAndCloudKitMetadataCannotActivateRuntime() throws {
        let projection = try projection()
        #expect(HouseholdRuntimeBoundary.authority() == nil)
        #expect(HouseholdRuntimeBoundary.status(for: projection) == .unavailable)
    }

    private var scopeID: HouseholdAuthority.ScopeID { .init(rawValue: "household-projection") }
    private var subject: HouseholdAuthority.Subject { .init(kind: .minderOwnedActivity, opaqueID: "activity-1") }
    private var owner: HouseholdAuthenticatedParticipant { try! participant("owner", subject: "apple-owner", binding: "ck-owner") }
    private var invitee: HouseholdAuthenticatedParticipant { try! participant("invitee", subject: "apple-invitee", binding: "ck-invitee") }

    private func participant(_ member: String, subject: String, binding: String) throws -> HouseholdAuthenticatedParticipant {
        try .init(memberID: .init(rawValue: member), authenticatedSubject: subject, participantBinding: binding)
    }

    private func projection() throws -> HouseholdSharedProjection {
        try .init(id: scopeID, subject: subject, revision: "v1", presentationDigest: digest("projection"))
    }

    private func invitation(id: String = "invite", inviter: HouseholdAuthenticatedParticipant? = nil, invitee: HouseholdAuthenticatedParticipant? = nil, roles: [String] = ["viewer"], expiresAt: Date? = nil, state: HouseholdInvitationState = .pending) throws -> HouseholdInvitation {
        try .init(id: id, projectionID: scopeID, subject: subject, projectionRevision: "v1", inviter: inviter ?? owner, invitee: invitee ?? self.invitee, roleValues: roles, createdAt: now.addingTimeInterval(-10), expiresAt: expiresAt ?? now.addingTimeInterval(60), state: state)
    }

    private func deletionReceipt(auditProjectionID: HouseholdAuthority.ScopeID? = nil, auditActor: HouseholdAuthenticatedParticipant? = nil) -> HouseholdDeletionReceipt {
        let audit = HouseholdDeletionAudit(projectionID: auditProjectionID ?? scopeID, subject: subject, revision: "v1", actor: auditActor ?? owner, targetDigest: digest("projection"), eventID: "delete-event", receiptID: "delete-receipt", priorReceiptID: nil, occurredAt: now.addingTimeInterval(-1), deletedAt: now, issuedAt: now)
        return .init(receiptID: "delete-receipt", priorReceiptID: nil, projectionID: scopeID, subject: subject, revision: "v1", projectionDigest: digest("projection"), actor: owner, deletedAt: now, receiptIssuedAt: now, retention: .init(policyVersion: "1", auditRetainedUntil: now.addingTimeInterval(60), deletedAt: now), audit: audit)
    }

    private func digest(_ value: String) -> HouseholdAuthority.Digest { .init(rawValue: value) }
}
