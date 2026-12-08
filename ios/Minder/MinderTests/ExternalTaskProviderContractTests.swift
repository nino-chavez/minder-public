import Foundation
import Testing
@testable import Minder

struct ExternalTaskProviderContractTests {
    @Test func workspaceAndListIdentityAndReadScopeCannotCollideOrEscalate() {
        let valid = snapshot(); let other = snapshot(selection: .init(providerID: "unknown", accountID: "a", workspaceID: "other", projectOrListID: "list", teamID: nil, sourceID: "source"))
        #expect(valid.selection.key != other.selection.key)
        #expect(ExternalProviderFixtureValidator.validate(valid) == .valid)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(capability: .init(providerID: "unknown", schemaVersion: 1, readScopes: ["read"], operationScopes: ["read"]))) == .invalid)
    }

    @Test func expiredRevokedAndScopeLifecycleCannotRead() {
        for state in [ExternalProviderOAuthLifecycle.expired, .revoked, .insufficientScope, .needsReconsent, .disconnected] {
            #expect(ExternalProviderFixtureValidator.validate(snapshot(lifecycle: state)) == .unavailable(state))
        }
    }

    @Test func paginationReplayCursorCollisionAndPartialFailureAreExplicit() {
        let first = page(cursor: nil, next: "next", records: [task(id: "one")])
        let replay = page(cursor: "next", next: nil, records: [task(id: "one")])
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, replay])) == .valid)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: "wrong", next: nil, records: [])])) == .collision)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, page(cursor: "next", next: nil, records: [], failed: true)])) == .partial)
    }

    @Test func changedRecordCollisionRemovedRecordAndCancellationFailClosed() {
        let old = task(id: "one", version: "v1"); let changed = task(id: "one", version: "v2")
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: "two", records: [old]), page(cursor: "two", next: nil, records: [changed])])) == .collision)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: nil, records: [old], removals: [removal(for: old)])])) == .collision)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(), cancelled: true) == .cancelled)
    }

    @Test func providerIdentityIsBoundAcrossCapabilityScopeRecordAndReplayKey() {
        let otherProvider = task(id: "one", provider: "other")
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: nil, records: [otherProvider])])) == .invalid)
        #expect(task(id: "one").replayKey != otherProvider.replayKey)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(selection: .init(providerID: "other", accountID: "a", workspaceID: "w", projectOrListID: "list", teamID: "team", sourceID: "source"))) == .invalid)
    }

    @Test func mixedOrRestartedReadSnapshotFailsClosedWithoutMergingPages() {
        let first = page(cursor: nil, next: "next", records: [task(id: "one")])
        let mixed = page(cursor: "next", next: nil, records: [task(id: "two")], snapshotID: "other-snapshot")
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, mixed])) == .collision)
        let restarted = page(cursor: nil, next: nil, records: [task(id: "two")])
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, restarted])) == .collision)
    }

    @Test func laterPageCanRemoveExactPriorOccurrenceAndVersion() {
        let old = task(id: "one")
        let result = ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: "next", records: [old]), page(cursor: "next", next: nil, records: [], removals: [removal(for: old)])]))
        #expect(result == .removed)
    }

    @Test func unknownWrongVersionOrOccurrenceAndRemovalReplayFailClosed() {
        let old = task(id: "one")
        let unknown = removal(for: task(id: "missing"))
        let wrongVersion = ExternalProviderRemovalReference(providerID: "unknown", kind: .task, recordID: "one", occurrenceID: "occ-one", priorVersion: "wrong", snapshotID: "snapshot-1", snapshotVersion: "v1")
        let wrongOccurrence = ExternalProviderRemovalReference(providerID: "unknown", kind: .task, recordID: "one", occurrenceID: "other", priorVersion: "v1", snapshotID: "snapshot-1", snapshotVersion: "v1")
        for value in [unknown, wrongVersion, wrongOccurrence] {
            #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: "next", records: [old]), page(cursor: "next", next: nil, records: [], removals: [value])])) == .invalid)
        }
        let valid = removal(for: old)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: "next", records: [old]), page(cursor: "next", next: nil, records: [], removals: [valid, valid])])) == .collision)
    }

    @Test func sameIDTaskAndMeetingNeedExactRemovalKind() {
        let taskValue = task(id: "same")
        let meetingValue = meeting(id: "same")
        let first = page(cursor: nil, next: "next", records: [taskValue, meetingValue])
        let wrong = ExternalProviderRemovalReference(providerID: "unknown", kind: .meeting, recordID: "same", occurrenceID: "occ-same", priorVersion: "wrong", snapshotID: "snapshot-1", snapshotVersion: "v1")
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, page(cursor: "next", next: nil, records: [], removals: [wrong])])) == .invalid)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, page(cursor: "next", next: nil, records: [], removals: [removal(for: taskValue)])])) == .removed)
        #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [first, page(cursor: "next", next: nil, records: [], removals: [removal(for: meetingValue)])])) == .removed)
    }

    @Test func taskDueAndScheduledBlockStayDistinct() {
        let value = task(id: "due", due: date(60), scheduled: .init(start: date(120), end: date(180)))
        #expect(value.task?.dueAt == date(60)); #expect(value.task?.scheduledBlock == .init(start: date(120), end: date(180)))
        #expect(value.kind == .task && value.meeting == nil)
    }

    @Test func meetingPreservesRsvpAndDoesNotGrantRsvpAuthority() {
        let value = meeting(id: "meeting")
        #expect(value.kind == .meeting); #expect(value.meeting?.rsvp == .needsAction)
        #expect(value.task == nil); #expect(ExternalProviderFixtureValidator.validate(snapshot(pages: [page(cursor: nil, next: nil, records: [value])])) == .valid)
    }

    @Test func runtimeCannotBeActivatedByFixtureSnapshot() {
        #expect(ExternalProviderFixtureValidator.validate(snapshot()) == .valid)
        #expect(ExternalProviderRuntimeBoundary.currentState() == .providerSelectionResearchMissing)
    }

    private func snapshot(capability: ExternalProviderCapability = .init(providerID: "unknown", schemaVersion: 1, readScopes: ["tasks.read"], operationScopes: ["tasks.write"]), selection: ExternalProviderSelection = .init(providerID: "unknown", accountID: "a", workspaceID: "w", projectOrListID: "list", teamID: "team", sourceID: "source"), lifecycle: ExternalProviderOAuthLifecycle = .connected, pages: [ExternalProviderPage]? = nil) -> ExternalProviderFixtureSnapshot { .init(capability: capability, selection: selection, readSnapshot: .init(providerID: "unknown", snapshotID: "snapshot-1", snapshotVersion: "v1"), lifecycle: lifecycle, pages: pages ?? [page(cursor: nil, next: nil, records: [task(id: "one")])]) }
    private func page(cursor: String?, next: String?, records: [ExternalProviderRecord], removals: [ExternalProviderRemovalReference] = [], failed: Bool = false, snapshotID: String = "snapshot-1") -> ExternalProviderPage { .init(providerID: "unknown", snapshotID: snapshotID, cursor: cursor, snapshotVersion: "v1", records: records, nextCursor: next, removals: removals, retryCount: 0, failed: failed) }
    private func task(id: String, version: String = "v1", due: Date? = nil, scheduled: TaskScheduledBlock? = nil, provider: String = "unknown") -> ExternalProviderRecord { .init(providerID: provider, kind: .task, recordID: id, occurrenceID: "occ-\(id)", version: version, titleFingerprint: "fp-\(id)", task: .init(dueAt: due, scheduledBlock: scheduled, completion: .open, assignee: nil, status: "open", priority: 1), meeting: nil) }
    private func meeting(id: String) -> ExternalProviderRecord { .init(providerID: "unknown", kind: .meeting, recordID: id, occurrenceID: "occ-\(id)", version: "v1", titleFingerprint: "fp-\(id)", task: nil, meeting: .init(start: date(100), end: date(200), organizerID: "organizer", attendeeIDs: ["attendee"], rsvp: .needsAction, onlineLink: URL(string: "https://example.com/meeting"))) }
    private func removal(for record: ExternalProviderRecord) -> ExternalProviderRemovalReference { .init(providerID: record.providerID, kind: record.kind, recordID: record.recordID, occurrenceID: record.occurrenceID, priorVersion: record.version, snapshotID: "snapshot-1", snapshotVersion: "v1") }
    private func date(_ seconds: TimeInterval) -> Date { Date(timeIntervalSinceReferenceDate: seconds) }
}
