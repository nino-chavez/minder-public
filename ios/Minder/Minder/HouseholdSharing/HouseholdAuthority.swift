import Foundation

/// A local, provider-neutral authorization boundary for future shared Minder
/// scopes. This contract never grants Calendar, Reminders, mailbox, or provider
/// access, and it has no persistence or runtime owner.
nonisolated enum HouseholdAuthority {
    static let supportedVersion = "v1"

    nonisolated struct MemberID: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated struct ScopeID: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated struct ProposalID: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated struct AuditEventID: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated struct IdempotencyKey: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated struct Digest: RawRepresentable, Codable, Hashable, Sendable {
        let rawValue: String
        init(rawValue: String) { self.rawValue = rawValue }
    }

    nonisolated enum SubjectKind: String, Codable, Sendable {
        case minderOwnedActivity
        case minderOwnedPreparation
        case calendar
        case reminders
        case mailbox
        case provider

        var isMinderOwned: Bool {
            switch self {
            case .minderOwnedActivity, .minderOwnedPreparation: true
            case .calendar, .reminders, .mailbox, .provider: false
            }
        }
    }

    nonisolated struct Subject: Codable, Hashable, Sendable {
        let kind: SubjectKind
        let opaqueID: String
    }

    nonisolated enum Permission: String, Codable, CaseIterable, Sendable {
        case view
        case propose
        case approve
        case editMinderOwnedFields
        case completeMinderOwnedPreparation
        case invite
        case remove
    }

    /// Roles are deliberately raw strings at the boundary. Unknown values do
    /// not decode into authority and are denied by `authorize`.
    nonisolated enum Role: String, CaseIterable, Sendable {
        case viewer
        case proposer
        case approver
        case editor
        case preparationCompleter
        case inviter
        case remover

        var permission: Permission {
            switch self {
            case .viewer: .view
            case .proposer: .propose
            case .approver: .approve
            case .editor: .editMinderOwnedFields
            case .preparationCompleter: .completeMinderOwnedPreparation
            case .inviter: .invite
            case .remover: .remove
            }
        }
    }

    nonisolated struct Member: Codable, Hashable, Sendable {
        let id: MemberID
        let roleValues: [String]
        let revokedAt: Date?
    }

    nonisolated struct Scope: Codable, Hashable, Sendable {
        let version: String
        let id: ScopeID
        let subject: Subject
        let members: [Member]
        let deletedAt: Date?
    }

    nonisolated enum ProposalState: String, Codable, Sendable {
        case open
        case approved
        case declined
        case revoked
        case deleted
    }

    nonisolated struct Proposal: Codable, Hashable, Sendable {
        let version: String
        let id: ProposalID
        let scopeID: ScopeID
        let subject: Subject
        let proposerID: MemberID
        let exactTargetDigest: Digest
        let valueDigest: Digest
        let createdAt: Date
        let expiresAt: Date
        let state: ProposalState
    }

    nonisolated enum DecisionState: String, Codable, Sendable {
        case approve
        case decline
    }

    nonisolated struct Decision: Codable, Hashable, Sendable {
        let version: String
        let proposalID: ProposalID
        let approverID: MemberID
        let exactTargetDigest: Digest
        let valueDigest: Digest
        let state: DecisionState
        let decidedAt: Date
        let idempotencyKey: IdempotencyKey
    }

    nonisolated enum Request: Codable, Hashable, Sendable {
        case view(actor: MemberID, subject: Subject, idempotencyKey: IdempotencyKey)
        case propose(proposal: Proposal, idempotencyKey: IdempotencyKey)
        case decide(Decision)
        case edit(actor: MemberID, subject: Subject, exactTargetDigest: Digest, valueDigest: Digest, idempotencyKey: IdempotencyKey)
        case completePreparation(actor: MemberID, subject: Subject, exactTargetDigest: Digest, idempotencyKey: IdempotencyKey)
        case invite(actor: MemberID, subject: Subject, invitedMember: Member, idempotencyKey: IdempotencyKey)
        case remove(actor: MemberID, subject: Subject, targetMemberID: MemberID, idempotencyKey: IdempotencyKey)
        case revoke(actor: MemberID, subject: Subject, targetMemberID: MemberID, idempotencyKey: IdempotencyKey)
        case leave(actor: MemberID, subject: Subject, idempotencyKey: IdempotencyKey)
        case delete(actor: MemberID, proposal: Proposal, idempotencyKey: IdempotencyKey)

        var actor: MemberID {
            switch self {
            case let .view(actor, _, _), let .edit(actor, _, _, _, _), let .completePreparation(actor, _, _, _),
                 let .invite(actor, _, _, _), let .remove(actor, _, _, _), let .revoke(actor, _, _, _),
                 let .leave(actor, _, _), let .delete(actor, _, _):
                actor
            case let .propose(proposal, _): proposal.proposerID
            case let .decide(decision): decision.approverID
            }
        }

        var idempotencyKey: IdempotencyKey {
            switch self {
            case let .view(_, _, key), let .propose(_, key), let .edit(_, _, _, _, key),
                 let .completePreparation(_, _, _, key), let .invite(_, _, _, key), let .remove(_, _, _, key),
                 let .revoke(_, _, _, key), let .leave(_, _, key), let .delete(_, _, key): key
            case let .decide(decision): decision.idempotencyKey
            }
        }
    }

    nonisolated enum AuditKind: String, Codable, Sendable {
        case proposed
        case approved
        case declined
        case edited
        case preparationCompleted
        case invited
        case removed
        case left
        case revoked
        case deleted
        case viewed
    }

    nonisolated struct AuditEvent: Codable, Hashable, Sendable {
        let version: String
        let id: AuditEventID
        let kind: AuditKind
        let actorID: MemberID
        let proposalID: ProposalID?
        let targetMemberID: MemberID?
        let targetRoleValues: [String]?
        let exactTargetDigest: Digest?
        let valueDigest: Digest?
        let occurredAt: Date
    }

    struct Receipt: Codable, Hashable, Sendable {
        let version: String
        let requestDigest: Digest
        let event: AuditEvent
    }

    struct ReplayRecord: Codable, Hashable, Sendable {
        let key: IdempotencyKey
        let requestDigest: Digest
        let priorOutcome: Outcome
    }

    enum Denial: String, Codable, Sendable {
        case unsupportedVersion
        case invalidScope
        case invalidRequest
        case sourceAuthorityCannotGrantHouseholdAuthority
        case subjectMismatch
        case memberNotAuthorized
        case unknownRole
        case proposalInvalid
        case proposalExpired
        case proposalAlreadyResolved
        case selfApproval
        case decisionMismatch
        case idempotencyConflict
        case duplicateReplayKey
        case targetMemberNotInScope
        case targetMemberAlreadyInScope
        case selfLeaveRequired
    }

    enum Outcome: Codable, Hashable, Sendable {
        case authorized(Receipt)
        case replay(Receipt)
        case denied(Denial)
    }

    static func authorize(scope: Scope, request: Request, now: Date, replayRecords: [ReplayRecord] = []) -> Outcome {
        guard validScope(scope) else { return scopeDenial(scope) }
        guard validRequestFields(request) else { return .denied(.invalidRequest) }

        let digest = requestDigest(request)
        let matchingRecords = replayRecords.filter { $0.key == request.idempotencyKey }
        guard matchingRecords.count <= 1 else { return .denied(.duplicateReplayKey) }
        if let record = matchingRecords.first {
            guard record.requestDigest == digest else { return .denied(.idempotencyConflict) }
            switch record.priorOutcome {
            case let .authorized(receipt), let .replay(receipt): return .replay(receipt)
            case let .denied(reason): return .denied(reason)
            }
        }

        guard let permission = requiredPermission(for: request),
              let subject = subject(for: request),
              subject == scope.subject,
              subject.kind.isMinderOwned else {
            return .denied(subject(for: request)?.kind.isMinderOwned == false ? .sourceAuthorityCannotGrantHouseholdAuthority : .invalidRequest)
        }
        guard let roles = roles(for: request.actor, in: scope) else { return .denied(.memberNotAuthorized) }
        if case .leave = request {
            // An active member may leave without holding the remove role. The
            // distinct request keeps self-removal out of administrative audit.
        } else {
            guard !roles.isEmpty else { return .denied(.unknownRole) }
            guard roles.contains(permission) else { return .denied(.memberNotAuthorized) }
        }

        switch request {
        case let .propose(proposal, _):
            guard validProposal(proposal, in: scope, now: now),
                  proposal.proposerID == request.actor else { return .denied(.proposalInvalid) }
        case .decide:
            return .denied(.invalidRequest)
        case let .delete(actor, proposal, _):
            guard validProposal(proposal, in: scope, now: now), proposal.proposerID == actor else { return .denied(.proposalInvalid) }
        case let .invite(_, _, invitedMember, _):
            guard validInvitee(invitedMember) else { return .denied(.invalidRequest) }
            guard member(for: invitedMember.id, in: scope) == nil else { return .denied(.targetMemberAlreadyInScope) }
            guard let inviterRoles = roleSet(for: request.actor, in: scope),
                  Set(invitedMember.roleValues.compactMap(Role.init(rawValue:))).isSubset(of: inviterRoles) else {
                return .denied(.memberNotAuthorized)
            }
        case let .remove(actor, _, targetMemberID, _), let .revoke(actor, _, targetMemberID, _):
            guard targetMemberID != actor else { return .denied(.selfLeaveRequired) }
            guard member(for: targetMemberID, in: scope) != nil else { return .denied(.targetMemberNotInScope) }
        case .view, .edit, .completePreparation, .leave:
            break
        }

        return .authorized(receipt(for: request, digest: digest, at: now))
    }

    /// The decision overload binds a supplied proposal exactly. It is separate
    /// because this lane deliberately has no proposal store to look it up from.
    static func authorize(scope: Scope, proposal: Proposal, decision: Decision, now: Date, replayRecords: [ReplayRecord] = []) -> Outcome {
        let request = Request.decide(decision)
        guard validScope(scope) else { return scopeDenial(scope) }
        guard proposal.state == .open else { return .denied(.proposalAlreadyResolved) }
        guard proposal.createdAt < proposal.expiresAt, now < proposal.expiresAt else { return .denied(.proposalExpired) }
        guard validProposal(proposal, in: scope, now: now) else { return .denied(.proposalInvalid) }
        guard validDecision(decision, for: proposal, now: now) else { return .denied(.proposalInvalid) }
        guard proposal.id == decision.proposalID,
              proposal.scopeID == scope.id,
              proposal.subject == scope.subject,
              proposal.exactTargetDigest == decision.exactTargetDigest,
              proposal.valueDigest == decision.valueDigest else { return .denied(.decisionMismatch) }
        guard proposal.proposerID != decision.approverID else { return .denied(.selfApproval) }
        guard let proposerRoles = roles(for: proposal.proposerID, in: scope),
              proposerRoles.contains(.propose),
              let roles = roles(for: decision.approverID, in: scope),
              !roles.isEmpty,
              roles.contains(.approve) else {
            return .denied(.memberNotAuthorized)
        }

        let digest = requestDigest(request)
        let matchingRecords = replayRecords.filter { $0.key == decision.idempotencyKey }
        guard matchingRecords.count <= 1 else { return .denied(.duplicateReplayKey) }
        if let record = matchingRecords.first {
            guard record.requestDigest == digest else { return .denied(.idempotencyConflict) }
            switch record.priorOutcome {
            case let .authorized(receipt), let .replay(receipt): return .replay(receipt)
            case let .denied(reason): return .denied(reason)
            }
        }
        return .authorized(receipt(for: request, digest: digest, at: now))
    }

    private static func valid(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func validUniqueMembers(_ members: [Member]) -> Bool {
        !members.isEmpty && members.allSatisfy(validMember) && Set(members.map(\.id)).count == members.count
    }

    private static func validScope(_ scope: Scope) -> Bool {
        scope.version == supportedVersion &&
            scope.deletedAt == nil &&
            valid(scope.id.rawValue) &&
            valid(scope.subject.opaqueID) &&
            scope.subject.kind.isMinderOwned &&
            validUniqueMembers(scope.members)
    }

    private static func scopeDenial(_ scope: Scope) -> Outcome {
        .denied(scope.subject.kind.isMinderOwned ? .invalidScope : .sourceAuthorityCannotGrantHouseholdAuthority)
    }

    private static func validProposal(_ proposal: Proposal, in scope: Scope, now: Date) -> Bool {
        proposal.version == supportedVersion &&
            valid(proposal.id.rawValue) &&
            proposal.scopeID == scope.id &&
            proposal.subject == scope.subject &&
            valid(proposal.proposerID.rawValue) &&
            valid(proposal.exactTargetDigest.rawValue) &&
            valid(proposal.valueDigest.rawValue) &&
            proposal.createdAt <= now &&
            proposal.createdAt < proposal.expiresAt &&
            now < proposal.expiresAt &&
            proposal.state == .open
    }

    private static func validDecision(_ decision: Decision, for proposal: Proposal, now: Date) -> Bool {
        decision.version == supportedVersion &&
            valid(decision.proposalID.rawValue) &&
            valid(decision.approverID.rawValue) &&
            valid(decision.exactTargetDigest.rawValue) &&
            valid(decision.valueDigest.rawValue) &&
            valid(decision.idempotencyKey.rawValue) &&
            decision.decidedAt >= proposal.createdAt &&
            decision.decidedAt <= now &&
            decision.decidedAt < proposal.expiresAt
    }

    private static func validRequestFields(_ request: Request) -> Bool {
        guard valid(request.idempotencyKey.rawValue), valid(request.actor.rawValue) else { return false }
        switch request {
        case .view, .propose, .delete, .leave:
            return true
        case let .invite(_, _, invitedMember, _):
            return validInvitee(invitedMember)
        case let .remove(_, _, targetMemberID, _), let .revoke(_, _, targetMemberID, _):
            return valid(targetMemberID.rawValue)
        case let .decide(decision):
            return valid(decision.proposalID.rawValue) && valid(decision.exactTargetDigest.rawValue) && valid(decision.valueDigest.rawValue)
        case let .edit(_, _, target, value, _):
            return valid(target.rawValue) && valid(value.rawValue)
        case let .completePreparation(_, _, target, _):
            return valid(target.rawValue)
        }
    }

    private static func roles(for memberID: MemberID, in scope: Scope) -> Set<Permission>? {
        roleSet(for: memberID, in: scope).map { Set($0.map(\.permission)) }
    }

    private static func roleSet(for memberID: MemberID, in scope: Scope) -> Set<Role>? {
        guard let member = scope.members.first(where: { $0.id == memberID }), member.revokedAt == nil else { return nil }
        let resolved = member.roleValues.compactMap(Role.init(rawValue:))
        guard resolved.count == member.roleValues.count else { return [] }
        return Set(resolved)
    }

    private static func requiredPermission(for request: Request) -> Permission? {
        switch request {
        case .view: .view
        case .propose: .propose
        case .decide: .approve
        case .edit: .editMinderOwnedFields
        case .completePreparation: .completeMinderOwnedPreparation
        case .invite: .invite
        case .remove, .revoke: .remove
        case .leave: .view
        case .delete: .propose
        }
    }

    private static func subject(for request: Request) -> Subject? {
        switch request {
        case let .view(_, subject, _), let .edit(_, subject, _, _, _), let .completePreparation(_, subject, _, _),
             let .invite(_, subject, _, _), let .remove(_, subject, _, _), let .revoke(_, subject, _, _),
             let .leave(_, subject, _): subject
        case let .propose(proposal, _), let .delete(_, proposal, _): proposal.subject
        case .decide: nil
        }
    }

    private static func validMember(_ member: Member) -> Bool {
        valid(member.id.rawValue) && validKnownRoles(member.roleValues, requireAtLeastOne: false)
    }

    private static func validInvitee(_ member: Member) -> Bool {
        validMember(member) && member.revokedAt == nil && validKnownRoles(member.roleValues, requireAtLeastOne: true)
    }

    private static func validKnownRoles(_ values: [String], requireAtLeastOne: Bool) -> Bool {
        (!requireAtLeastOne || !values.isEmpty) &&
            values.allSatisfy { Role(rawValue: $0) != nil } &&
            Set(values).count == values.count
    }

    private static func member(for memberID: MemberID, in scope: Scope) -> Member? {
        scope.members.first(where: { $0.id == memberID })
    }

    private static func requestDigest(_ request: Request) -> Digest {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = (try? encoder.encode(canonicalRequest(request))) ?? Data()
        return Digest(rawValue: data.base64EncodedString())
    }

    private static func canonicalRequest(_ request: Request) -> Request {
        guard case let .invite(actor, subject, invitedMember, key) = request else { return request }
        return .invite(
            actor: actor,
            subject: subject,
            invitedMember: Member(id: invitedMember.id, roleValues: invitedMember.roleValues.sorted(), revokedAt: invitedMember.revokedAt),
            idempotencyKey: key
        )
    }

    private static func receipt(for request: Request, digest: Digest, at now: Date) -> Receipt {
        let (kind, proposal, member, roles, target, value): (AuditKind, ProposalID?, MemberID?, [String]?, Digest?, Digest?) = switch request {
        case .view(_, _, _): (.viewed, nil, nil, nil, nil, nil)
        case let .propose(proposal, _): (.proposed, proposal.id, nil, nil, proposal.exactTargetDigest, proposal.valueDigest)
        case let .decide(decision): (decision.state == .approve ? .approved : .declined, decision.proposalID, nil, nil, decision.exactTargetDigest, decision.valueDigest)
        case let .edit(_, _, target, value, _): (.edited, nil, nil, nil, target, value)
        case let .completePreparation(_, _, target, _): (.preparationCompleted, nil, nil, nil, target, nil)
        case let .invite(_, _, invitedMember, _): (.invited, nil, invitedMember.id, invitedMember.roleValues.sorted(), nil, nil)
        case let .remove(_, _, targetMemberID, _): (.removed, nil, targetMemberID, nil, nil, nil)
        case let .revoke(_, _, targetMemberID, _): (.revoked, nil, targetMemberID, nil, nil, nil)
        case .leave: (.left, nil, request.actor, nil, nil, nil)
        case let .delete(_, proposal, _): (.deleted, proposal.id, nil, nil, proposal.exactTargetDigest, proposal.valueDigest)
        }
        return Receipt(
            version: supportedVersion,
            requestDigest: digest,
            event: AuditEvent(
                version: supportedVersion,
                id: AuditEventID(rawValue: digest.rawValue),
                kind: kind,
                actorID: request.actor,
                proposalID: proposal,
                targetMemberID: member,
                targetRoleValues: roles,
                exactTargetDigest: target,
                valueDigest: value,
                occurredAt: now
            )
        )
    }
}
