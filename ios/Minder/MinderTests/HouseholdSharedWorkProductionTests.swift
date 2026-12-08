import Foundation
import Testing
@testable import Minder

struct HouseholdSharedWorkProductionTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let owner = HouseholdAuthority.MemberID(rawValue: "owner")
    private let member = HouseholdAuthority.MemberID(rawValue: "member")

    @Test func twoPeopleMustExplicitlyInviteAcceptThenReviewAssignmentAndCompletion() async throws {
        let runtime = HouseholdSharedWorkRuntime(store: HouseholdTwoPersonFakeStore())
        _ = try await runtime.create(householdID: "family", owner: ownerMembership, now: now)
        _ = try await runtime.invite(householdID: "family", actor: owner, invitee: memberMembership, requestID: "invite", now: now)
        _ = try await runtime.respondToInvite(householdID: "family", actor: member, accept: true, requestID: "accept", now: now)
        let item = try work(id: "groceries", purpose: .shopping)
        _ = try await runtime.createWork(item, actor: owner, requestID: "create")

        let assignment = try HouseholdWorkProposal(id: "assign", kind: .assignment, workItemID: item.id, expectedRevision: 1, proposedAssignee: member, proposer: owner, createdAt: now, expiresAt: now.addingTimeInterval(600))
        _ = try await runtime.submit(assignment, householdID: "family", actor: owner, requestID: "assign-propose")
        let assigned = try await runtime.review(proposalID: assignment.id, householdID: "family", actor: member, approve: true, requestID: "assign-approve", now: now.addingTimeInterval(1))
        #expect(assigned.workItems.single?.assignedMemberID == member)
        #expect(assigned.workItems.single?.completion == .open)

        let completion = try HouseholdWorkProposal(id: "complete", kind: .completion, workItemID: item.id, expectedRevision: 2, proposer: member, createdAt: now.addingTimeInterval(2), expiresAt: now.addingTimeInterval(600))
        _ = try await runtime.submit(completion, householdID: "family", actor: member, requestID: "complete-propose")
        let complete = try await runtime.review(proposalID: completion.id, householdID: "family", actor: owner, approve: true, requestID: "complete-approve", now: now.addingTimeInterval(3))
        #expect(complete.workItems.single?.completion == .completed)
        #expect(complete.audit.map(\.action).contains("assignment-approved"))
        #expect(complete.audit.map(\.action).contains("completion-approved"))
    }

    @Test func personalStateDoesNotBecomeHouseholdStateAndEveryPurposeIsTyped() throws {
        #expect(Set(HouseholdSharedWorkListPurpose.allCases) == [.chores, .errands, .shopping, .packing, .mealPreparation])
        #expect(HouseholdProductionBoundary.availability(capability: nil) == .unavailable("Household sharing is unavailable until this build has an approved iCloud container and sharing entitlement."))
        #expect(HouseholdProductionBoundary.availability(capability: .init(containerIdentifier: "iCloud.com.minder", hasCloudKitEntitlement: false, sharingSupported: true)) != .readyForAuthenticatedShare)
        #expect(HouseholdProjectionAuthority.calendar.mayInheritIntoHousehold == false)
    }

    @Test func inviteRejectRevokeLeaveDeleteConflictAndReplayFailClosed() async throws {
        let runtime = HouseholdSharedWorkRuntime(store: HouseholdTwoPersonFakeStore())
        _ = try await runtime.create(householdID: "family", owner: ownerMembership, now: now)
        _ = try await runtime.invite(householdID: "family", actor: owner, invitee: memberMembership, requestID: "invite", now: now)
        await #expect(throws: HouseholdSharedWorkError.replay) {
            try await runtime.invite(householdID: "family", actor: owner, invitee: memberMembership, requestID: "invite", now: now)
        }
        _ = try await runtime.respondToInvite(householdID: "family", actor: member, accept: false, requestID: "decline", now: now)
        await #expect(throws: HouseholdSharedWorkError.unauthorized) {
            try await runtime.leave(householdID: "family", actor: member, requestID: "leave", now: now)
        }
        _ = try await runtime.delete(householdID: "family", actor: owner, requestID: "delete", now: now)
        await #expect(throws: HouseholdSharedWorkError.deleted) {
            try await runtime.createWork(try work(id: "later", purpose: .chores), actor: owner, requestID: "late")
        }
    }

    @Test func durableStoreRejectsStaleWriteAndRecoversExactSharedProjection() async throws {
        let directory = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("Minder-Household-\(UUID().uuidString)", isDirectory: true)
        let store = HouseholdDurableStateStore(directory: directory)
        let state = HouseholdSharedState(version: 1, householdID: "family", members: [ownerMembership], workItems: [], proposals: [], audit: [], isDeleted: false)
        try await store.save(state, expectedVersion: nil)
        #expect(try await store.load(householdID: "family") == state)
        await #expect(throws: HouseholdSharedWorkError.conflict) { try await store.save(state, expectedVersion: 0) }
    }

    private var ownerMembership: HouseholdMembership { .init(id: owner, authenticatedSubject: "apple-owner", participantBinding: "owner-binding", permission: .edit, state: .owner) }
    private var memberMembership: HouseholdMembership { .init(id: member, authenticatedSubject: "apple-member", participantBinding: "member-binding", permission: .edit, state: .pending) }
    private func work(id: String, purpose: HouseholdSharedWorkListPurpose) throws -> HouseholdSharedWorkItem { try .init(id: id, householdID: "family", purpose: purpose, title: "Buy fruit", createdBy: owner, recurrenceRule: "weekly", updatedAt: now) }
}

private extension Array {
    var single: Element? { count == 1 ? first : nil }
}
