import Foundation

/// Provider-neutral identifiers. They deliberately name no provider; research
/// and OAuth/lifecycle evidence select a provider before any live adapter exists.
struct ExternalProviderCapability: Equatable, Sendable {
    let providerID: String
    let schemaVersion: Int
    let readScopes: Set<String>
    let operationScopes: Set<String>

    var isReadOnly: Bool { !readScopes.isEmpty && readScopes.isDisjoint(with: operationScopes) }
}

struct ExternalProviderSelection: Equatable, Sendable {
    let providerID: String
    let accountID: String
    let workspaceID: String
    let projectOrListID: String
    let teamID: String?
    let sourceID: String

    var isWellFormed: Bool { [providerID, accountID, workspaceID, projectOrListID, sourceID].allSatisfy { !$0.isEmpty } }
    var key: String { [providerID, accountID, workspaceID, projectOrListID, teamID ?? "", sourceID].joined(separator: "|") }
}

enum ExternalProviderOAuthLifecycle: Equatable, Sendable { case connected, expired, revoked, insufficientScope, needsReconsent, disconnected }
enum ExternalProviderRefreshState: Equatable, Sendable { case current, partial, failed, cancelled, removed }
enum ExternalProviderRecordKind: Equatable, Sendable { case task, meeting }
enum ExternalProviderRSVP: Equatable, Sendable { case accepted, declined, tentative, needsAction, unknown }

struct ExternalProviderTaskFields: Equatable, Sendable {
    let dueAt: Date?
    let scheduledBlock: TaskScheduledBlock?
    let completion: TaskCompletionState
    let assignee: TaskSourceAssignee?
    let status: String
    let priority: Int?
}

struct ExternalProviderMeetingFields: Equatable, Sendable {
    let start: Date
    let end: Date
    let organizerID: String
    let attendeeIDs: [String]
    let rsvp: ExternalProviderRSVP
    let onlineLink: URL?
}

struct ExternalProviderRecord: Equatable, Sendable {
    let providerID: String
    let kind: ExternalProviderRecordKind
    let recordID: String
    let occurrenceID: String
    let version: String
    let titleFingerprint: String
    let task: ExternalProviderTaskFields?
    let meeting: ExternalProviderMeetingFields?

    var isWellFormed: Bool {
        guard !providerID.isEmpty, !recordID.isEmpty, !occurrenceID.isEmpty, !version.isEmpty, !titleFingerprint.isEmpty else { return false }
        switch kind {
        case .task: return task != nil && meeting == nil && (task?.scheduledBlock?.isWellFormed ?? true)
        case .meeting: return meeting != nil && task == nil && meeting!.start < meeting!.end && !meeting!.organizerID.isEmpty
        }
    }

    var replayKey: String { [providerID, kind == .task ? "task" : "meeting", recordID, occurrenceID].joined(separator: "|") }
}

struct ExternalProviderReadSnapshot: Equatable, Sendable {
    let providerID: String
    let snapshotID: String
    let snapshotVersion: String
    var isWellFormed: Bool { [providerID, snapshotID, snapshotVersion].allSatisfy { !$0.isEmpty } }
}

/// A deletion is not a title or bare record ID. It must bind the provider,
/// exact prior occurrence/version, and the same immutable read snapshot.
struct ExternalProviderRemovalReference: Equatable, Sendable {
    let providerID: String
    let kind: ExternalProviderRecordKind
    let recordID: String
    let occurrenceID: String
    let priorVersion: String
    let snapshotID: String
    let snapshotVersion: String
    var replayKey: String { [providerID, kind == .task ? "task" : "meeting", recordID, occurrenceID, priorVersion, snapshotID, snapshotVersion].joined(separator: "|") }
}

struct ExternalProviderPage: Equatable, Sendable {
    let providerID: String
    let snapshotID: String
    let cursor: String?
    let snapshotVersion: String
    let records: [ExternalProviderRecord]
    let nextCursor: String?
    let removals: [ExternalProviderRemovalReference]
    let retryCount: Int
    let failed: Bool
}

struct ExternalProviderFixtureSnapshot: Equatable, Sendable {
    let capability: ExternalProviderCapability
    let selection: ExternalProviderSelection
    let readSnapshot: ExternalProviderReadSnapshot
    let lifecycle: ExternalProviderOAuthLifecycle
    let pages: [ExternalProviderPage]
}

enum ExternalProviderFixtureResult: Equatable, Sendable { case valid, removed, unavailable(ExternalProviderOAuthLifecycle), partial, failed, cancelled, collision, invalid }

/// Pure fixture validation only. It has no OAuth exchange, credential storage,
/// network call, provider mutation, RSVP, completion, or generic write method.
enum ExternalProviderFixtureValidator {
    static func validate(_ snapshot: ExternalProviderFixtureSnapshot, cancelled: Bool = false) -> ExternalProviderFixtureResult {
        guard snapshot.capability.schemaVersion > 0, !snapshot.capability.providerID.isEmpty, snapshot.capability.isReadOnly, snapshot.selection.isWellFormed, snapshot.readSnapshot.isWellFormed,
              snapshot.capability.providerID == snapshot.selection.providerID,
              snapshot.selection.providerID == snapshot.readSnapshot.providerID else { return .invalid }
        guard snapshot.lifecycle == .connected else { return .unavailable(snapshot.lifecycle) }
        if cancelled { return .cancelled }
        var expectedCursor: String? = nil; var seen = [String: ExternalProviderRecord](); var partial = false; var removed = false
        for page in snapshot.pages {
            guard page.cursor == expectedCursor, page.providerID == snapshot.readSnapshot.providerID, page.snapshotID == snapshot.readSnapshot.snapshotID, page.snapshotVersion == snapshot.readSnapshot.snapshotVersion, page.retryCount <= 2 else { return .collision }
            if page.failed { partial = true; break }
            let recordKeys = Set(page.records.map(\.replayKey))
            guard Set(page.removals.map(\.replayKey)).count == page.removals.count else { return .collision }
            for removal in page.removals {
                guard removal.providerID == snapshot.readSnapshot.providerID,
                      removal.snapshotID == snapshot.readSnapshot.snapshotID,
                      removal.snapshotVersion == snapshot.readSnapshot.snapshotVersion else { return .collision }
                guard !page.records.contains(where: { $0.providerID == removal.providerID && $0.recordID == removal.recordID && $0.occurrenceID == removal.occurrenceID }) else { return .collision }
                let kind = removal.kind == .task ? "task" : "meeting"
                let priorKey = [removal.providerID, kind, removal.recordID, removal.occurrenceID].joined(separator: "|")
                guard let prior = seen[priorKey], prior.kind == removal.kind, prior.version == removal.priorVersion else { return .invalid }
                guard !recordKeys.contains(prior.replayKey) else { return .collision }
                seen.removeValue(forKey: prior.replayKey); removed = true
            }
            for record in page.records {
                guard record.isWellFormed, record.providerID == snapshot.readSnapshot.providerID else { return .invalid }
                if let prior = seen[record.replayKey], prior != record { return .collision }
                seen[record.replayKey] = record
            }
            expectedCursor = page.nextCursor
        }
        return partial ? .partial : (removed ? .removed : .valid)
    }
}

enum ExternalProviderRuntimeUnavailable: Equatable, Sendable {
    case providerSelectionResearchMissing, canonicalOAuthMissing, credentialAndPrivacyAuthorityMissing, selectedScopeMissing, projectionIntegrationMissing
}

/// Takes no token, fixture, provider, selection, or caller flag; runtime stays closed.
enum ExternalProviderRuntimeBoundary {
    static func currentState() -> ExternalProviderRuntimeUnavailable { .providerSelectionResearchMissing }
}
