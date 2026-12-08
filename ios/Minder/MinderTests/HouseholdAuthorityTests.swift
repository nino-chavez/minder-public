import Foundation
import Testing
@testable import Minder

struct HouseholdAuthorityTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let subject = HouseholdAuthority.Subject(kind: .minderOwnedActivity, opaqueID: "activity-1")
    private let owner = HouseholdAuthority.MemberID(rawValue: "owner")
    private let approver = HouseholdAuthority.MemberID(rawValue: "approver")

    @Test func permissionsAreSeparateAndUnknownRolesFailClosed() {
        let permissions: [(HouseholdAuthority.Role, HouseholdAuthority.Request)] = [
            (.viewer, .view(actor: owner, subject: subject, idempotencyKey: key("view"))),
            (.proposer, .propose(proposal: proposal(), idempotencyKey: key("propose"))),
            (.editor, .edit(actor: owner, subject: subject, exactTargetDigest: digest("target"), valueDigest: digest("value"), idempotencyKey: key("edit"))),
            (.preparationCompleter, .completePreparation(actor: owner, subject: HouseholdAuthority.Subject(kind: .minderOwnedPreparation, opaqueID: "prep-1"), exactTargetDigest: digest("target"), idempotencyKey: key("complete"))),
            (.inviter, .invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["viewer"]), idempotencyKey: key("invite"))),
            (.remover, .remove(actor: owner, subject: subject, targetMemberID: approver, idempotencyKey: key("remove")))
        ]
        for (role, request) in permissions {
            let requestSubject: HouseholdAuthority.Subject
            if case let .completePreparation(_, subject, _, _) = request {
                requestSubject = subject
            } else {
                requestSubject = subject
            }
            let ownerRoles = role == .inviter ? [role.rawValue, HouseholdAuthority.Role.viewer.rawValue] : [role.rawValue]
            #expect(isAuthorized(HouseholdAuthority.authorize(scope: scope(subject: requestSubject, ownerRoles: ownerRoles), request: request, now: now)))
        }
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["future-role"]), request: .view(actor: owner, subject: subject, idempotencyKey: key("unknown")), now: now) == .denied(.invalidScope))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: [HouseholdAuthority.Role.viewer.rawValue]), request: .invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["viewer"]), idempotencyKey: key("denied")), now: now) == .denied(.memberNotAuthorized))
    }

    @Test func distinctApproverAndExactDigestsAreRequired() {
        let pending = proposal()
        let valid = decision(approverID: approver)
        #expect(isAuthorized(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: pending, decision: valid, now: now)))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer", "approver"]), proposal: pending, decision: decision(approverID: owner), now: now) == .denied(.selfApproval))
        let altered = HouseholdAuthority.Decision(version: "v1", proposalID: pending.id, approverID: approver, exactTargetDigest: digest("other"), valueDigest: pending.valueDigest, state: .approve, decidedAt: now, idempotencyKey: key("decision"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: pending, decision: altered, now: now) == .denied(.decisionMismatch))
    }

    @Test func expiryVersionsExternalSubjectsAndLifecycleFailClosed() {
        let expired = HouseholdAuthority.Proposal(version: "v1", id: .init(rawValue: "proposal"), scopeID: .init(rawValue: "scope"), subject: subject, proposerID: owner, exactTargetDigest: digest("target"), valueDigest: digest("value"), createdAt: now.addingTimeInterval(-20), expiresAt: now.addingTimeInterval(-1), state: .open)
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: expired, decision: decision(approverID: approver), now: now) == .denied(.proposalExpired))
        let calendar = HouseholdAuthority.Subject(kind: .calendar, opaqueID: "external")
        #expect(HouseholdAuthority.authorize(scope: scope(subject: calendar, ownerRoles: ["viewer"]), request: .view(actor: owner, subject: calendar, idempotencyKey: key("external")), now: now) == .denied(.sourceAuthorityCannotGrantHouseholdAuthority))
        let deleted = HouseholdAuthority.Scope(version: "v2", id: .init(rawValue: "scope"), subject: subject, members: [member(owner, ["viewer"])], deletedAt: nil)
        #expect(HouseholdAuthority.authorize(scope: deleted, request: .view(actor: owner, subject: subject, idempotencyKey: key("version")), now: now) == .denied(.invalidScope))
        #expect(isAuthorized(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["remover"]), request: .revoke(actor: owner, subject: subject, targetMemberID: approver, idempotencyKey: key("revoke")), now: now)))
        #expect(isAuthorized(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"]), request: .delete(actor: owner, proposal: proposal(), idempotencyKey: key("delete")), now: now)))
    }

    @Test func replayIsIdempotentAndCollisionsFailClosed() {
        let request = HouseholdAuthority.Request.view(actor: owner, subject: subject, idempotencyKey: key("same"))
        let first = HouseholdAuthority.authorize(scope: scope(ownerRoles: ["viewer"]), request: request, now: now)
        let receipt: HouseholdAuthority.Receipt
        switch first {
        case let .authorized(value): receipt = value
        default: Issue.record("Expected authorization"); return
        }
        let record = HouseholdAuthority.ReplayRecord(key: key("same"), requestDigest: receipt.requestDigest, priorOutcome: first)
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["viewer"]), request: request, now: now, replayRecords: [record]) == .replay(receipt))
        let changed = HouseholdAuthority.Request.view(actor: owner, subject: HouseholdAuthority.Subject(kind: .minderOwnedActivity, opaqueID: "changed"), idempotencyKey: key("same"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["viewer"]), request: changed, now: now, replayRecords: [record]) == .denied(.idempotencyConflict))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["viewer"]), request: request, now: now, replayRecords: [record, record]) == .denied(.duplicateReplayKey))
    }

    @Test func proposalAndDecisionValidationCannotBeBypassed() {
        let pending = proposal()
        let reviewerScope = scope(ownerRoles: ["viewer"], approverRoles: ["approver"])
        #expect(HouseholdAuthority.authorize(scope: reviewerScope, proposal: pending, decision: decision(approverID: approver), now: now) == .denied(.memberNotAuthorized))

        let proposalV2 = HouseholdAuthority.Proposal(version: "v2", id: pending.id, scopeID: pending.scopeID, subject: pending.subject, proposerID: pending.proposerID, exactTargetDigest: pending.exactTargetDigest, valueDigest: pending.valueDigest, createdAt: pending.createdAt, expiresAt: pending.expiresAt, state: .open)
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: proposalV2, decision: decision(approverID: approver), now: now) == .denied(.proposalInvalid))

        let decisionV2 = HouseholdAuthority.Decision(version: "v2", proposalID: pending.id, approverID: approver, exactTargetDigest: pending.exactTargetDigest, valueDigest: pending.valueDigest, state: .approve, decidedAt: now, idempotencyKey: key("decision"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: pending, decision: decisionV2, now: now) == .denied(.proposalInvalid))

        let future = HouseholdAuthority.Decision(version: "v1", proposalID: pending.id, approverID: approver, exactTargetDigest: pending.exactTargetDigest, valueDigest: pending.valueDigest, state: .approve, decidedAt: now.addingTimeInterval(1), idempotencyKey: key("future"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: pending, decision: future, now: now) == .denied(.proposalInvalid))

        let backdated = HouseholdAuthority.Decision(version: "v1", proposalID: pending.id, approverID: approver, exactTargetDigest: pending.exactTargetDigest, valueDigest: pending.valueDigest, state: .approve, decidedAt: pending.createdAt.addingTimeInterval(-1), idempotencyKey: key("backdated"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["proposer"], approverRoles: ["approver"]), proposal: pending, decision: backdated, now: now) == .denied(.proposalInvalid))
    }

    @Test func emptyRequestFieldsAndInvalidScopeIdentityFailClosed() {
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["viewer"]), request: .view(actor: owner, subject: subject, idempotencyKey: key("")), now: now) == .denied(.invalidRequest))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["editor"]), request: .edit(actor: owner, subject: subject, exactTargetDigest: digest(""), valueDigest: digest("value"), idempotencyKey: key("edit")), now: now) == .denied(.invalidRequest))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["preparationCompleter"]), request: .completePreparation(actor: owner, subject: subject, exactTargetDigest: digest(""), idempotencyKey: key("complete")), now: now) == .denied(.invalidRequest))

        let invalidScopeID = HouseholdAuthority.Scope(version: "v1", id: .init(rawValue: ""), subject: subject, members: [member(owner, ["viewer"])], deletedAt: nil)
        #expect(HouseholdAuthority.authorize(scope: invalidScopeID, request: .view(actor: owner, subject: subject, idempotencyKey: key("scope")), now: now) == .denied(.invalidScope))
        let invalidSubjectID = HouseholdAuthority.Scope(version: "v1", id: .init(rawValue: "scope"), subject: .init(kind: .minderOwnedActivity, opaqueID: ""), members: [member(owner, ["viewer"])], deletedAt: nil)
        #expect(HouseholdAuthority.authorize(scope: invalidSubjectID, request: .view(actor: owner, subject: invalidSubjectID.subject, idempotencyKey: key("subject")), now: now) == .denied(.invalidScope))
    }

    @Test func peopleManagementBindsExactPeopleAndKnownRoleSets() {
        let invited = member(.init(rawValue: "invitee"), ["viewer", "proposer"])
        let invite = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: invited, idempotencyKey: key("invite"))
        let inviteOutcome = HouseholdAuthority.authorize(scope: scope(ownerRoles: ["inviter", "viewer", "proposer"]), request: invite, now: now)
        guard case let .authorized(receipt) = inviteOutcome else { Issue.record("Expected invite authorization"); return }
        #expect(receipt.event.targetMemberID == invited.id)
        #expect(receipt.event.targetRoleValues == ["proposer", "viewer"])

        let unknownScope = HouseholdAuthority.Scope(version: "v1", id: .init(rawValue: "scope"), subject: subject, members: [member(owner, ["future-role"])], deletedAt: nil)
        #expect(HouseholdAuthority.authorize(scope: unknownScope, request: .view(actor: owner, subject: subject, idempotencyKey: key("unknown-scope")), now: now) == .denied(.invalidScope))
        let duplicateScope = HouseholdAuthority.Scope(version: "v1", id: .init(rawValue: "scope"), subject: subject, members: [member(owner, ["viewer", "viewer"])], deletedAt: nil)
        #expect(HouseholdAuthority.authorize(scope: duplicateScope, request: .view(actor: owner, subject: subject, idempotencyKey: key("duplicate-scope")), now: now) == .denied(.invalidScope))
        let unknownInvite = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["future-role"]), idempotencyKey: key("unknown-invite"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["inviter"]), request: unknownInvite, now: now) == .denied(.invalidRequest))
        let duplicateInvite = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["viewer", "viewer"]), idempotencyKey: key("duplicate-invite"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["inviter"]), request: duplicateInvite, now: now) == .denied(.invalidRequest))
    }

    @Test func selfLeaveIsDistinctFromRemovingAnotherMember() {
        let missing = HouseholdAuthority.Request.remove(actor: owner, subject: subject, targetMemberID: .init(rawValue: "missing"), idempotencyKey: key("missing"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["remover"]), request: missing, now: now) == .denied(.targetMemberNotInScope))
        let selfRemoval = HouseholdAuthority.Request.remove(actor: owner, subject: subject, targetMemberID: owner, idempotencyKey: key("self"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["remover"]), request: selfRemoval, now: now) == .denied(.selfLeaveRequired))
        let leave = HouseholdAuthority.Request.leave(actor: owner, subject: subject, idempotencyKey: key("leave"))
        let outcome = HouseholdAuthority.authorize(scope: scope(ownerRoles: []), request: leave, now: now)
        guard case let .authorized(receipt) = outcome else { Issue.record("Expected self leave authorization"); return }
        #expect(receipt.event.kind == .left)
        #expect(receipt.event.targetMemberID == owner)
    }

    @Test func invitesCannotEscalateOrDuplicateMembershipAndCanonicalizeRoleSets() {
        let escalated = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["approver"]), idempotencyKey: key("escalated"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["inviter"]), request: escalated, now: now) == .denied(.memberNotAuthorized))

        let existing = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(approver, ["viewer"]), idempotencyKey: key("existing"))
        #expect(HouseholdAuthority.authorize(scope: scope(ownerRoles: ["inviter", "viewer"]), request: existing, now: now) == .denied(.targetMemberAlreadyInScope))

        let allowed = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["viewer", "proposer"]), idempotencyKey: key("canonical"))
        let grantingScope = scope(ownerRoles: ["inviter", "viewer", "proposer"])
        let first = HouseholdAuthority.authorize(scope: grantingScope, request: allowed, now: now)
        guard case let .authorized(receipt) = first else { Issue.record("Expected allowed grant"); return }

        let reordered = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["proposer", "viewer"]), idempotencyKey: key("canonical"))
        let replay = HouseholdAuthority.ReplayRecord(key: key("canonical"), requestDigest: receipt.requestDigest, priorOutcome: first)
        #expect(HouseholdAuthority.authorize(scope: grantingScope, request: reordered, now: now, replayRecords: [replay]) == .replay(receipt))

        let changedGrant = HouseholdAuthority.Request.invite(actor: owner, subject: subject, invitedMember: member(.init(rawValue: "invitee"), ["viewer"]), idempotencyKey: key("canonical"))
        #expect(HouseholdAuthority.authorize(scope: grantingScope, request: changedGrant, now: now, replayRecords: [replay]) == .denied(.idempotencyConflict))
    }

    private func scope(subject: HouseholdAuthority.Subject? = nil, ownerRoles: [String], approverRoles: [String] = []) -> HouseholdAuthority.Scope {
        .init(version: "v1", id: .init(rawValue: "scope"), subject: subject ?? self.subject, members: [member(owner, ownerRoles), member(approver, approverRoles)], deletedAt: nil)
    }

    private func member(_ id: HouseholdAuthority.MemberID, _ roles: [String]) -> HouseholdAuthority.Member {
        .init(id: id, roleValues: roles, revokedAt: nil)
    }

    private func proposal() -> HouseholdAuthority.Proposal {
        .init(version: "v1", id: .init(rawValue: "proposal"), scopeID: .init(rawValue: "scope"), subject: subject, proposerID: owner, exactTargetDigest: digest("target"), valueDigest: digest("value"), createdAt: now.addingTimeInterval(-10), expiresAt: now.addingTimeInterval(60), state: .open)
    }

    private func decision(approverID: HouseholdAuthority.MemberID) -> HouseholdAuthority.Decision {
        .init(version: "v1", proposalID: .init(rawValue: "proposal"), approverID: approverID, exactTargetDigest: digest("target"), valueDigest: digest("value"), state: .approve, decidedAt: now, idempotencyKey: key("decision"))
    }

    private func key(_ value: String) -> HouseholdAuthority.IdempotencyKey { .init(rawValue: value) }
    private func digest(_ value: String) -> HouseholdAuthority.Digest { .init(rawValue: value) }

    private func isAuthorized(_ outcome: HouseholdAuthority.Outcome) -> Bool {
        if case .authorized = outcome { return true }
        return false
    }
}
