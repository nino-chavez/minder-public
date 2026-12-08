import CryptoKit
import Foundation

/// The only operation a TaskSources adapter can expose to Minder.
/// This is a product boundary, not a claim about the breadth of an OS grant.
enum TaskSourceAdapterCapability: String, CaseIterable, Equatable, Sendable {
    case readSelectedItems
}

enum TaskSourceRequestedOperation: String, CaseIterable, Equatable, Sendable {
    case readSelectedItems
    case create
    case edit
    case reschedule
    case complete
    case delete
}

enum TaskSourceReadOnlyPolicy {
    static func allows(_ operation: TaskSourceRequestedOperation) -> Bool {
        operation == .readSelectedItems
    }
}

/// A reminder grant can be read/write at the operating-system level. Minder
/// intentionally uses no mutation operation in this adapter contract.
enum TaskSourcePermissionDisclosure: Equatable, Sendable {
    case remindersSystemGrantMayPermitReadAndWrite
    case providerDeclaredScope

    var productUse: String {
        switch self {
        case .remindersSystemGrantMayPermitReadAndWrite:
            "Minder reads the selected list only. It does not create, change, complete, or delete reminders."
        case .providerDeclaredScope:
            "Minder reads the selected source only. Any change needs a separate reviewed provider action."
        }
    }
}

/// Deliberately has no write, permission-request, provider-navigation, or
/// source-mutation method.
protocol TaskSourceReading {
    var selection: TaskSourceSelection { get }

    func readSelectedItems(at observedAt: Date) -> TaskSourceAdapterOutput
}

/// An adapter or fixture reports these values. They are not runtime authority.
struct TaskSourceAdapterOutput: Equatable, Sendable {
    let batch: TaskSourceReadBatch
}

struct TaskSourceSelection: Equatable, Sendable {
    let configuredScope: ConfiguredSourceScope
    let accountIdentity: OpaqueSourceIdentity
    let listIdentity: OpaqueSourceIdentity
    let sourceIdentity: OpaqueSourceIdentity
    let permissionDisclosure: TaskSourcePermissionDisclosure

    init(
        configuredScope: ConfiguredSourceScope,
        accountIdentity: OpaqueSourceIdentity,
        listIdentity: OpaqueSourceIdentity,
        sourceIdentity: OpaqueSourceIdentity,
        permissionDisclosure: TaskSourcePermissionDisclosure
    ) {
        self.configuredScope = configuredScope
        self.accountIdentity = accountIdentity
        self.listIdentity = listIdentity
        self.sourceIdentity = sourceIdentity
        self.permissionDisclosure = permissionDisclosure
    }

    var isWellFormed: Bool {
        [configuredScope.id.rawValue, configuredScope.exactSourceIdentity.rawValue, accountIdentity.rawValue, listIdentity.rawValue, sourceIdentity.rawValue]
            .allSatisfy { !$0.isEmpty }
            && (configuredScope.adapterKind == .reminders || configuredScope.adapterKind == .taskProvider)
    }

    var bindsConfiguredScope: Bool {
        configuredScope.exactSourceIdentity == sourceIdentity
    }

    var usesCorrectDisclosure: Bool {
        switch (configuredScope.adapterKind, permissionDisclosure) {
        case (.reminders, .remindersSystemGrantMayPermitReadAndWrite), (.taskProvider, .providerDeclaredScope): true
        default: false
        }
    }
}

enum TaskSourceRecordRole: String, CaseIterable, Equatable, Sendable {
    case task
    case meeting
}

enum TaskCompletionState: Equatable, Sendable {
    case open
    case completed(at: Date)
}

struct TaskScheduledBlock: Equatable, Sendable {
    let start: Date
    let end: Date

    var isWellFormed: Bool { start < end }
}

/// These facts are intentionally separate. A due date does not schedule time,
/// and a meeting start does not turn a task into a scheduled task block.
struct TaskTemporalFacts: Equatable, Sendable {
    let dueAt: Date?
    let scheduledBlock: TaskScheduledBlock?
    let meetingStart: Date?

    init(dueAt: Date? = nil, scheduledBlock: TaskScheduledBlock? = nil, meetingStart: Date? = nil) {
        self.dueAt = dueAt
        self.scheduledBlock = scheduledBlock
        self.meetingStart = meetingStart
    }

    var isWellFormed: Bool {
        scheduledBlock?.isWellFormed ?? true
    }
}

struct TaskSourceAssignee: Equatable, Sendable {
    let opaqueIdentity: String
    let displayLabel: String

    var isWellFormed: Bool { !opaqueIdentity.isEmpty && !displayLabel.isEmpty }
}

struct TaskProviderStatus: Equatable, Sendable {
    let opaqueValue: String
    let observedAt: Date

    var isWellFormed: Bool { !opaqueValue.isEmpty }
}

enum TaskSourceAppearanceReason: String, CaseIterable, Equatable, Sendable {
    case selectedList
    case incomplete
    case dueDate
    case scheduledBlock
    case meetingStart
}

struct TaskSourceItemIdentity: Equatable, Sendable {
    let selection: TaskSourceSelection
    let recordIdentity: OpaqueSourceIdentity
    let occurrenceIdentity: OpaqueOccurrenceIdentity
    let sourceVersion: String
    let recordKind: SourceRecordKind

    init(
        selection: TaskSourceSelection,
        recordIdentity: OpaqueSourceIdentity,
        occurrenceIdentity: OpaqueOccurrenceIdentity,
        sourceVersion: String,
        recordKind: SourceRecordKind
    ) {
        self.selection = selection
        self.recordIdentity = recordIdentity
        self.occurrenceIdentity = occurrenceIdentity
        self.sourceVersion = sourceVersion
        self.recordKind = recordKind
    }

    var isWellFormed: Bool {
        selection.isWellFormed
            && selection.bindsConfiguredScope
            && selection.usesCorrectDisclosure
            && !recordIdentity.rawValue.isEmpty
            && !occurrenceIdentity.rawValue.isEmpty
            && !sourceVersion.isEmpty
            && (recordKind == .reminder || recordKind == .externalTask)
    }

    /// Stable source identity deliberately excludes mutable content and version.
    /// It is used only to decide replay, update, or collision; never to match titles.
    var replayKey: String {
        [
            selection.configuredScope.id.rawValue,
            selection.accountIdentity.rawValue,
            selection.listIdentity.rawValue,
            selection.sourceIdentity.rawValue,
            recordKind.rawValue,
            recordIdentity.rawValue,
            occurrenceIdentity.rawValue
        ].joined(separator: "|")
    }
}

struct TaskSourceProvenance: Equatable, Sendable {
    let configuredScopeID: ConfiguredSourceScopeID
    let sourceIdentity: OpaqueSourceIdentity
    let evidenceID: SourceEvidenceID
    let observedAt: Date
    let sourceVersion: String

    func binds(_ identity: TaskSourceItemIdentity) -> Bool {
        configuredScopeID == identity.selection.configuredScope.id
            && sourceIdentity == identity.selection.sourceIdentity
            && sourceVersion == identity.sourceVersion
    }
}

struct TaskSourceItem: Equatable, Sendable {
    let identity: TaskSourceItemIdentity
    let role: TaskSourceRecordRole
    /// A bounded display value from the selected, already-reviewed source.
    /// It is presentation data only; Minder has no mutation authority for it.
    let displayTitle: String
    let contentFingerprint: String
    let temporalFacts: TaskTemporalFacts
    let completion: TaskCompletionState
    let assignee: TaskSourceAssignee?
    let providerStatus: TaskProviderStatus
    let appearanceReasons: Set<TaskSourceAppearanceReason>
    let provenance: TaskSourceProvenance

    init(
        identity: TaskSourceItemIdentity,
        role: TaskSourceRecordRole,
        displayTitle: String = "Imported task",
        contentFingerprint: String,
        temporalFacts: TaskTemporalFacts,
        completion: TaskCompletionState,
        assignee: TaskSourceAssignee?,
        providerStatus: TaskProviderStatus,
        appearanceReasons: Set<TaskSourceAppearanceReason>,
        provenance: TaskSourceProvenance
    ) {
        self.identity = identity
        self.role = role
        self.displayTitle = displayTitle
        self.contentFingerprint = contentFingerprint
        self.temporalFacts = temporalFacts
        self.completion = completion
        self.assignee = assignee
        self.providerStatus = providerStatus
        self.appearanceReasons = appearanceReasons
        self.provenance = provenance
    }

    var isWellFormed: Bool {
        guard identity.isWellFormed,
              !displayTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !contentFingerprint.isEmpty,
              temporalFacts.isWellFormed,
              providerStatus.isWellFormed,
              provenance.binds(identity),
              appearanceReasons.contains(.selectedList)
        else { return false }

        if let assignee, !assignee.isWellFormed { return false }
        if role == .meeting, temporalFacts.meetingStart == nil { return false }
        if temporalFacts.dueAt != nil, !appearanceReasons.contains(.dueDate) { return false }
        if temporalFacts.scheduledBlock != nil, !appearanceReasons.contains(.scheduledBlock) { return false }
        if temporalFacts.meetingStart != nil, !appearanceReasons.contains(.meetingStart) { return false }
        return true
    }

    var canonicalDigest: String {
        let completionValue: String
        switch completion {
        case .open: completionValue = "open"
        case let .completed(at): completionValue = "completed@\(at.timeIntervalSince1970)"
        }
        let scheduledValue = temporalFacts.scheduledBlock.map { "\($0.start.timeIntervalSince1970)-\($0.end.timeIntervalSince1970)" } ?? "nil"
        let assigneeValue = assignee.map { "\($0.opaqueIdentity)|\($0.displayLabel)" } ?? "nil"
        let material = [
            identity.replayKey, identity.sourceVersion, displayTitle, contentFingerprint, role.rawValue,
            temporalFacts.dueAt.map { String($0.timeIntervalSince1970) } ?? "nil", scheduledValue,
            temporalFacts.meetingStart.map { String($0.timeIntervalSince1970) } ?? "nil",
            completionValue, assigneeValue, providerStatus.opaqueValue,
            appearanceReasons.map(\.rawValue).sorted().joined(separator: ",")
        ].joined(separator: "\u{1F}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Caller-provided adapter state is useful for validating fixtures and showing a
/// future adapter's declared condition. It cannot authorize a runtime source.
struct TaskSourceUntrustedAdapterObservation: Equatable, Sendable {
    let permission: SourcePermissionState
    let refresh: SourceRefreshState
    let issue: SourceIssueReason?

    var isWellFormed: Bool {
        switch (permission, refresh, issue) {
        case (.authorized, .current, nil): true
        case (.denied, _, .permissionDenied), (.revoked, _, .permissionRevoked), (.restricted, _, .unavailable): true
        case (.unavailable, _, .unavailable), (_, .stale, .stale), (_, .failed, .refreshFailed), (_, .removed, .removed), (_, .unsupported, .unsupported): true
        default: false
        }
    }
}

struct TaskSourceReadBatch: Equatable, Sendable {
    let selection: TaskSourceSelection
    let adapterObservation: TaskSourceUntrustedAdapterObservation
    let observedAt: Date
    let items: [TaskSourceItem]

    var isWellFormed: Bool {
        selection.isWellFormed && selection.bindsConfiguredScope && selection.usesCorrectDisclosure && adapterObservation.isWellFormed
            && items.allSatisfy {
                $0.identity.selection == selection
                    && $0.isWellFormed
                    && $0.provenance.observedAt <= observedAt
                    && $0.providerStatus.observedAt <= observedAt
            }
    }
}

enum TaskSourceFixtureValidationOutcome: Equatable, Sendable {
    case unavailable(TaskSourceUntrustedAdapterObservation)
    case rejected(TaskSourceValidationError)
    case valid
    case replay
    case updated
    case collision
}

enum TaskSourceValidationError: Equatable, Sendable {
    case invalidSelection
    case unavailableSource
    case invalidItem
    case duplicateReplayKey
}

struct TaskSourceIngestionLedger: Equatable, Sendable {
    struct Entry: Equatable, Sendable {
        let sourceVersion: String
        let digest: String
    }

    fileprivate var entries: [String: Entry] = [:]
}

/// Pure validation for synthetic or adapter-output fixtures. It does not read a
/// source, enable a feature, or retain anything in a runtime projection.
enum TaskSourceFixtureValidator {
    static func validate(
        _ batch: TaskSourceReadBatch,
        against ledger: TaskSourceIngestionLedger
    ) -> (outcome: TaskSourceFixtureValidationOutcome, ledger: TaskSourceIngestionLedger) {
        guard batch.selection.isWellFormed, batch.selection.bindsConfiguredScope, batch.selection.usesCorrectDisclosure else {
            return (.rejected(.invalidSelection), ledger)
        }
        guard batch.adapterObservation.isWellFormed else { return (.rejected(.invalidItem), ledger) }
        guard batch.adapterObservation.permission == .authorized,
              batch.adapterObservation.refresh == .current,
              batch.adapterObservation.issue == nil else {
            return (.unavailable(batch.adapterObservation), ledger)
        }
        guard batch.isWellFormed else { return (.rejected(.invalidItem), ledger) }

        let keys = batch.items.map { $0.identity.replayKey }
        guard Set(keys).count == keys.count else { return (.rejected(.duplicateReplayKey), ledger) }

        var next = ledger
        var hadUpdate = false
        for item in batch.items {
            let key = item.identity.replayKey
            let entry = TaskSourceIngestionLedger.Entry(sourceVersion: item.identity.sourceVersion, digest: item.canonicalDigest)
            if let existing = ledger.entries[key] {
                if existing.sourceVersion == entry.sourceVersion {
                    guard existing.digest == entry.digest else { return (.collision, ledger) }
                    continue
                }
                hadUpdate = true
            }
            next.entries[key] = entry
        }
        if batch.items.allSatisfy({ ledger.entries[$0.identity.replayKey]?.sourceVersion == $0.identity.sourceVersion && ledger.entries[$0.identity.replayKey]?.digest == $0.canonicalDigest }) {
            return (.replay, ledger)
        }
        return (hadUpdate ? .updated : .valid, next)
    }
}

enum TaskSourceRuntimeUnavailableReason: Equatable, Sendable {
    case adapterIntegrationMissing
}

enum TaskSourceRuntimeAvailability: Equatable, Sendable {
    case unavailable(TaskSourceRuntimeUnavailableReason)
}

/// There is no EventKit/provider adapter or central flag bridge yet. This is
/// intentionally the only runtime boundary, and it accepts no caller data.
enum TaskSourceRuntimeBoundary {
    static func currentState() -> (availability: TaskSourceRuntimeAvailability, ledger: TaskSourceIngestionLedger) {
        (.unavailable(.adapterIntegrationMissing), .init())
    }
}
