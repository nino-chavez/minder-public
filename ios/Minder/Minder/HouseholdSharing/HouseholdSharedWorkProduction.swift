import Foundation

/// The production-shaped household projection deliberately contains Minder-owned
/// work only. Calendar, Reminders, mail, providers, raw source payloads, and
/// personal-sync records never enter this model.
nonisolated enum HouseholdSharedWorkListPurpose: String, Codable, CaseIterable, Sendable {
    case chores
    case errands
    case shopping
    case packing
    case mealPreparation

    var title: String {
        switch self {
        case .chores: "Chores"
        case .errands: "Errands"
        case .shopping: "Shopping"
        case .packing: "Packing"
        case .mealPreparation: "Meal preparation"
        }
    }
}

nonisolated enum HouseholdSharedWorkCompletion: String, Codable, Sendable { case open, proposedComplete, completed }

nonisolated struct HouseholdSharedWorkItem: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let householdID: String
    let purpose: HouseholdSharedWorkListPurpose
    let title: String
    let createdBy: HouseholdAuthority.MemberID
    let assignedMemberID: HouseholdAuthority.MemberID?
    let recurrenceRule: String?
    let completion: HouseholdSharedWorkCompletion
    let revision: Int
    let updatedAt: Date

    init(id: String, householdID: String, purpose: HouseholdSharedWorkListPurpose, title: String, createdBy: HouseholdAuthority.MemberID, assignedMemberID: HouseholdAuthority.MemberID? = nil, recurrenceRule: String? = nil, completion: HouseholdSharedWorkCompletion = .open, revision: Int = 1, updatedAt: Date) throws {
        guard HouseholdSharedWorkValidation.present(id), HouseholdSharedWorkValidation.present(householdID),
              HouseholdSharedWorkValidation.present(title), HouseholdSharedWorkValidation.present(createdBy.rawValue),
              revision > 0, recurrenceRule.map(HouseholdSharedWorkValidation.present) ?? true else {
            throw HouseholdSharedWorkError.invalidWorkItem
        }
        self.id = id; self.householdID = householdID; self.purpose = purpose; self.title = title
        self.createdBy = createdBy; self.assignedMemberID = assignedMemberID; self.recurrenceRule = recurrenceRule
        self.completion = completion; self.revision = revision; self.updatedAt = updatedAt
    }
}

nonisolated enum HouseholdWorkProposalKind: String, Codable, Sendable { case assignment, completion }

nonisolated struct HouseholdWorkProposal: Codable, Equatable, Identifiable, Sendable {
    let id: String
    let kind: HouseholdWorkProposalKind
    let workItemID: String
    let expectedRevision: Int
    let proposedAssignee: HouseholdAuthority.MemberID?
    let proposer: HouseholdAuthority.MemberID
    let createdAt: Date
    let expiresAt: Date
    var isResolved: Bool

    init(id: String, kind: HouseholdWorkProposalKind, workItemID: String, expectedRevision: Int, proposedAssignee: HouseholdAuthority.MemberID? = nil, proposer: HouseholdAuthority.MemberID, createdAt: Date, expiresAt: Date, isResolved: Bool = false) throws {
        guard HouseholdSharedWorkValidation.present(id), HouseholdSharedWorkValidation.present(workItemID),
              expectedRevision > 0, HouseholdSharedWorkValidation.present(proposer.rawValue), createdAt < expiresAt,
              (kind == .assignment) == (proposedAssignee != nil) else { throw HouseholdSharedWorkError.invalidProposal }
        self.id = id; self.kind = kind; self.workItemID = workItemID; self.expectedRevision = expectedRevision
        self.proposedAssignee = proposedAssignee; self.proposer = proposer; self.createdAt = createdAt
        self.expiresAt = expiresAt; self.isResolved = isResolved
    }
}

nonisolated struct HouseholdMembership: Codable, Equatable, Sendable, Identifiable {
    let id: HouseholdAuthority.MemberID
    let authenticatedSubject: String
    let participantBinding: String
    let permission: HouseholdSharePermission
    var state: HouseholdMembershipState
}

nonisolated enum HouseholdMembershipState: String, Codable, Sendable { case owner, pending, accepted, declined, revoked, left }
nonisolated enum HouseholdSharePermission: String, Codable, Sendable { case view, edit }

nonisolated struct HouseholdAuditEntry: Codable, Equatable, Sendable, Identifiable {
    let id: String
    let action: String
    let actor: HouseholdAuthority.MemberID
    let targetID: String
    let occurredAt: Date
}

nonisolated struct HouseholdSharedState: Codable, Equatable, Sendable {
    let version: Int
    let householdID: String
    var members: [HouseholdMembership]
    var workItems: [HouseholdSharedWorkItem]
    var proposals: [HouseholdWorkProposal]
    var audit: [HouseholdAuditEntry]
    var isDeleted: Bool
}

nonisolated enum HouseholdSharedWorkError: Error, Equatable, Sendable {
    case unavailable, unauthorized, invalidWorkItem, invalidProposal, notFound, conflict, expired, replay, deleted
}

private nonisolated enum HouseholdSharedWorkValidation {
    static func present(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// A narrow store protocol lets the app use the same lifecycle code for an
/// Apple-managed CloudKit zone and the deterministic two-person test transport.
protocol HouseholdSharedStore: Sendable {
    func load(householdID: String) async throws -> HouseholdSharedState?
    func save(_ state: HouseholdSharedState, expectedVersion: Int?) async throws
}

actor HouseholdTwoPersonFakeStore: HouseholdSharedStore {
    private var records: [String: HouseholdSharedState] = [:]

    func load(householdID: String) -> HouseholdSharedState? { records[householdID] }

    func save(_ state: HouseholdSharedState, expectedVersion: Int?) throws {
        if let expectedVersion, records[state.householdID]?.version != expectedVersion { throw HouseholdSharedWorkError.conflict }
        records[state.householdID] = state
    }
}

/// Local durability is only a recovery journal for the approved household
/// projection. It is not a replacement for CloudKit and is never read unless
/// the authenticated runtime has an accepted share.
actor HouseholdDurableStateStore: HouseholdSharedStore {
    private let directory: URL

    init(directory: URL) { self.directory = directory }

    func load(householdID: String) throws -> HouseholdSharedState? {
        let url = fileURL(householdID)
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try JSONDecoder().decode(HouseholdSharedState.self, from: Data(contentsOf: url))
    }

    func save(_ state: HouseholdSharedState, expectedVersion: Int?) throws {
        let current = try load(householdID: state.householdID)
        if let expectedVersion, current?.version != expectedVersion { throw HouseholdSharedWorkError.conflict }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(state)
        try data.write(to: fileURL(state.householdID), options: .atomic)
    }

    private func fileURL(_ householdID: String) -> URL {
        directory.appendingPathComponent("household-\(householdID).json", isDirectory: false)
    }
}

/// Apple’s canonical pattern is a custom private record zone shared through a
/// `CKShare`; accepted participants read that zone from their shared database.
/// This app must prove both the configured container and entitlement before it
/// can construct such a transport. This source intentionally performs no live
/// CloudKit operation because capability and account authority are not enabled.
nonisolated struct HouseholdCloudKitCapability: Equatable, Sendable {
    let containerIdentifier: String
    let hasCloudKitEntitlement: Bool
    let sharingSupported: Bool

    var isUsable: Bool {
        HouseholdSharedWorkValidation.present(containerIdentifier) && hasCloudKitEntitlement && sharingSupported
    }
}

nonisolated enum HouseholdProductionAvailability: Equatable, Sendable {
    case unavailable(String)
    case readyForAuthenticatedShare
}

nonisolated enum HouseholdProductionBoundary {
    static func availability(capability: HouseholdCloudKitCapability?) -> HouseholdProductionAvailability {
        guard let capability, capability.isUsable else {
            return .unavailable("Household sharing is unavailable until this build has an approved iCloud container and sharing entitlement.")
        }
        return .readyForAuthenticatedShare
    }
}

actor HouseholdSharedWorkRuntime {
    private let store: any HouseholdSharedStore
    private var replay: Set<String> = []

    init(store: any HouseholdSharedStore) { self.store = store }

    func create(householdID: String, owner: HouseholdMembership, now: Date) async throws -> HouseholdSharedState {
        guard owner.state == .owner, HouseholdSharedWorkValidation.present(householdID) else { throw HouseholdSharedWorkError.unauthorized }
        guard try await store.load(householdID: householdID) == nil else { throw HouseholdSharedWorkError.conflict }
        let state = HouseholdSharedState(version: 1, householdID: householdID, members: [owner], workItems: [], proposals: [], audit: [audit("created", owner.id, householdID, now)], isDeleted: false)
        try await store.save(state, expectedVersion: nil)
        return state
    }

    func invite(householdID: String, actor: HouseholdAuthority.MemberID, invitee: HouseholdMembership, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            try Self.requireEditor(actor, in: state)
            guard invitee.state == .pending, !state.members.contains(where: { $0.id == invitee.id }) else { throw HouseholdSharedWorkError.conflict }
            state.members.append(invitee)
            state.audit.append(self.audit("invited", actor, invitee.id.rawValue, now))
        }
    }

    func respondToInvite(householdID: String, actor: HouseholdAuthority.MemberID, accept: Bool, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            guard let index = state.members.firstIndex(where: { $0.id == actor && $0.state == .pending }) else { throw HouseholdSharedWorkError.unauthorized }
            state.members[index].state = accept ? .accepted : .declined
            state.audit.append(self.audit(accept ? "accepted" : "declined", actor, actor.rawValue, now))
        }
    }

    func revoke(householdID: String, actor: HouseholdAuthority.MemberID, member: HouseholdAuthority.MemberID, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            try Self.requireOwner(actor, in: state)
            guard actor != member, let index = state.members.firstIndex(where: { $0.id == member && $0.state == .accepted }) else { throw HouseholdSharedWorkError.unauthorized }
            state.members[index].state = .revoked
            state.audit.append(self.audit("revoked", actor, member.rawValue, now))
        }
    }

    func leave(householdID: String, actor: HouseholdAuthority.MemberID, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            guard let index = state.members.firstIndex(where: { $0.id == actor && $0.state == .accepted }) else { throw HouseholdSharedWorkError.unauthorized }
            state.members[index].state = .left
            state.audit.append(self.audit("left", actor, actor.rawValue, now))
        }
    }

    func createWork(_ item: HouseholdSharedWorkItem, actor: HouseholdAuthority.MemberID, requestID: String) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(item.householdID) { state in
            try Self.requireEditor(actor, in: state)
            guard item.createdBy == actor, !state.workItems.contains(where: { $0.id == item.id }) else { throw HouseholdSharedWorkError.conflict }
            guard item.assignedMemberID == nil else { throw HouseholdSharedWorkError.unauthorized }
            state.workItems.append(item)
            state.audit.append(self.audit("work-created", actor, item.id, item.updatedAt))
        }
    }

    func submit(_ proposal: HouseholdWorkProposal, householdID: String, actor: HouseholdAuthority.MemberID, requestID: String) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            try Self.requireEditor(actor, in: state)
            guard proposal.proposer == actor, proposal.expiresAt > proposal.createdAt,
                  state.workItems.contains(where: { $0.id == proposal.workItemID && $0.revision == proposal.expectedRevision }),
                  !state.proposals.contains(where: { $0.id == proposal.id }) else { throw HouseholdSharedWorkError.conflict }
            if let assignee = proposal.proposedAssignee { try Self.requireAccepted(assignee, in: state) }
            state.proposals.append(proposal)
            state.audit.append(self.audit("\(proposal.kind.rawValue)-proposed", actor, proposal.id, proposal.createdAt))
        }
    }

    func review(proposalID: String, householdID: String, actor: HouseholdAuthority.MemberID, approve: Bool, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            try Self.requireEditor(actor, in: state)
            guard let proposalIndex = state.proposals.firstIndex(where: { $0.id == proposalID && !$0.isResolved }) else { throw HouseholdSharedWorkError.notFound }
            guard state.proposals[proposalIndex].expiresAt > now else { throw HouseholdSharedWorkError.expired }
            let proposal = state.proposals[proposalIndex]
            guard let workIndex = state.workItems.firstIndex(where: { $0.id == proposal.workItemID && $0.revision == proposal.expectedRevision }) else { throw HouseholdSharedWorkError.conflict }
            state.proposals[proposalIndex].isResolved = true
            if approve {
                let old = state.workItems[workIndex]
                let updated = try HouseholdSharedWorkItem(id: old.id, householdID: old.householdID, purpose: old.purpose, title: old.title, createdBy: old.createdBy, assignedMemberID: proposal.kind == .assignment ? proposal.proposedAssignee : old.assignedMemberID, recurrenceRule: old.recurrenceRule, completion: proposal.kind == .completion ? .completed : old.completion, revision: old.revision + 1, updatedAt: now)
                state.workItems[workIndex] = updated
            }
            state.audit.append(self.audit(approve ? "\(proposal.kind.rawValue)-approved" : "\(proposal.kind.rawValue)-declined", actor, proposal.id, now))
        }
    }

    func delete(householdID: String, actor: HouseholdAuthority.MemberID, requestID: String, now: Date) async throws -> HouseholdSharedState {
        try unique(requestID)
        return try await mutate(householdID) { state in
            try Self.requireOwner(actor, in: state)
            state.isDeleted = true
            state.audit.append(self.audit("deleted", actor, householdID, now))
        }
    }

    private func mutate(_ householdID: String, change: (inout HouseholdSharedState) throws -> Void) async throws -> HouseholdSharedState {
        guard var state = try await store.load(householdID: householdID) else { throw HouseholdSharedWorkError.notFound }
        guard !state.isDeleted else { throw HouseholdSharedWorkError.deleted }
        let expectedVersion = state.version
        try change(&state)
        state = HouseholdSharedState(version: expectedVersion + 1, householdID: state.householdID, members: state.members, workItems: state.workItems, proposals: state.proposals, audit: state.audit, isDeleted: state.isDeleted)
        try await store.save(state, expectedVersion: expectedVersion)
        return state
    }

    private func unique(_ requestID: String) throws {
        guard HouseholdSharedWorkValidation.present(requestID), replay.insert(requestID).inserted else { throw HouseholdSharedWorkError.replay }
    }

    private func audit(_ action: String, _ actor: HouseholdAuthority.MemberID, _ target: String, _ at: Date) -> HouseholdAuditEntry { .init(id: "\(action):\(target):\(at.timeIntervalSince1970)", action: action, actor: actor, targetID: target, occurredAt: at) }

    private static func requireAccepted(_ member: HouseholdAuthority.MemberID, in state: HouseholdSharedState) throws {
        guard state.members.contains(where: { $0.id == member && ($0.state == .accepted || $0.state == .owner) }) else { throw HouseholdSharedWorkError.unauthorized }
    }
    private static func requireEditor(_ member: HouseholdAuthority.MemberID, in state: HouseholdSharedState) throws {
        try requireAccepted(member, in: state)
        guard state.members.contains(where: { $0.id == member && ($0.state == .owner || $0.permission == .edit) }) else { throw HouseholdSharedWorkError.unauthorized }
    }
    private static func requireOwner(_ member: HouseholdAuthority.MemberID, in state: HouseholdSharedState) throws {
        guard state.members.contains(where: { $0.id == member && $0.state == .owner }) else { throw HouseholdSharedWorkError.unauthorized }
    }
}
