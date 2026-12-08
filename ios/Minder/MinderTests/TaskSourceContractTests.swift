import Foundation
import Testing
@testable import Minder

struct TaskSourceContractTests {
    @Test func selectedReminderListPreservesDueScheduledCompletionStatusAndWhyItAppears() {
        let item = reminderItem(
            dueAt: date(3_600),
            scheduled: .init(start: date(7_200), end: date(9_000)),
            completion: .completed(at: date(1_800)),
            reasons: [.selectedList, .dueDate, .scheduledBlock]
        )

        #expect(item.isWellFormed)
        #expect(item.temporalFacts.dueAt == date(3_600))
        #expect(item.temporalFacts.scheduledBlock == .init(start: date(7_200), end: date(9_000)))
        #expect(item.completion == .completed(at: date(1_800)))
        #expect(item.appearanceReasons.contains(.selectedList))
    }

    @Test func dueDateIsNeverAcceptedAsAScheduledBlockAndMeetingStartStaysSeparate() {
        let dueOnly = reminderItem(dueAt: date(3_600), scheduled: nil, reasons: [.selectedList, .dueDate])
        let invalidBlock = reminderItem(dueAt: nil, scheduled: .init(start: date(9_000), end: date(7_200)), reasons: [.selectedList, .scheduledBlock])
        let meeting = providerItem(role: .meeting, meetingStart: date(10_000), reasons: [.selectedList, .meetingStart])

        #expect(dueOnly.isWellFormed)
        #expect(dueOnly.temporalFacts.scheduledBlock == nil)
        #expect(!invalidBlock.isWellFormed)
        #expect(meeting.isWellFormed)
        #expect(meeting.temporalFacts.scheduledBlock == nil)
    }

    @Test func remindersDisclosureStatesBroadSystemGrantButAdapterPolicyHasNoWrite() {
        let selection = reminderSelection()

        #expect(selection.permissionDisclosure == .remindersSystemGrantMayPermitReadAndWrite)
        #expect(selection.permissionDisclosure.productUse.contains("does not create"))
        #expect(TaskSourceAdapterCapability.allCases == [.readSelectedItems])
        #expect(TaskSourceReadOnlyPolicy.allows(.readSelectedItems))
        #expect(!TaskSourceReadOnlyPolicy.allows(.create))
        #expect(!TaskSourceReadOnlyPolicy.allows(.edit))
        #expect(!TaskSourceReadOnlyPolicy.allows(.reschedule))
        #expect(!TaskSourceReadOnlyPolicy.allows(.complete))
        #expect(!TaskSourceReadOnlyPolicy.allows(.delete))
    }

    @Test func missingSelectionOrProvenanceFailsClosed() {
        let item = reminderItem()
        let missingScope = TaskSourceSelection(
            configuredScope: .init(id: .init(rawValue: ""), adapterKind: .reminders, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal", contractVersion: .current),
            accountIdentity: .init(rawValue: "account"), listIdentity: .init(rawValue: "list"), sourceIdentity: .init(rawValue: "source"), permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite
        )
        let badIdentity = TaskSourceItemIdentity(selection: missingScope, recordIdentity: .init(rawValue: "record"), occurrenceIdentity: .init(rawValue: "occurrence"), sourceVersion: "v1", recordKind: .reminder)
        let missingProvenance = TaskSourceItem(
            identity: item.identity,
            role: item.role,
            contentFingerprint: item.contentFingerprint,
            temporalFacts: item.temporalFacts,
            completion: item.completion,
            assignee: item.assignee,
            providerStatus: item.providerStatus,
            appearanceReasons: item.appearanceReasons,
            provenance: .init(configuredScopeID: .init(rawValue: "other"), sourceIdentity: item.identity.selection.sourceIdentity, evidenceID: .init(rawValue: uuid("00000000-0000-4000-8000-000000000051")), observedAt: date(0), sourceVersion: "v1")
        )

        #expect(!badIdentity.isWellFormed)
        #expect(!missingProvenance.isWellFormed)
        #expect(TaskSourceFixtureValidator.validate(batch(items: [missingProvenance]), against: .init()).outcome == .rejected(.invalidItem))
    }

    @Test func staleRemovedDeniedAndFailedSourcesRemainUnavailableWithoutChangingTheLedger() {
        let item = reminderItem()
        let original = TaskSourceIngestionLedger()
        let cases = [
            TaskSourceUntrustedAdapterObservation(permission: .denied, refresh: .current, issue: .permissionDenied),
            TaskSourceUntrustedAdapterObservation(permission: .restricted, refresh: .current, issue: .unavailable),
            TaskSourceUntrustedAdapterObservation(permission: .revoked, refresh: .current, issue: .permissionRevoked),
            TaskSourceUntrustedAdapterObservation(permission: .authorized, refresh: .stale, issue: .stale),
            TaskSourceUntrustedAdapterObservation(permission: .authorized, refresh: .failed, issue: .refreshFailed),
            TaskSourceUntrustedAdapterObservation(permission: .authorized, refresh: .removed, issue: .removed),
            TaskSourceUntrustedAdapterObservation(permission: .authorized, refresh: .unsupported, issue: .unsupported),
            TaskSourceUntrustedAdapterObservation(permission: .unavailable, refresh: .failed, issue: .unavailable)
        ]

        for observation in cases {
            let result = TaskSourceFixtureValidator.validate(batch(items: [item], observation: observation), against: original)
            #expect(result.outcome == .unavailable(observation))
            #expect(result.ledger == original)
        }
    }

    @Test func replaysAreIdempotentButSameExactVersionWithDifferentContentIsACollision() {
        let first = reminderItem()
        let firstBatch = batch(items: [first])
        let accepted = TaskSourceFixtureValidator.validate(firstBatch, against: .init())
        let replay = TaskSourceFixtureValidator.validate(firstBatch, against: accepted.ledger)
        let altered = TaskSourceItem(
            identity: first.identity,
            role: first.role,
            contentFingerprint: "different-content-fingerprint",
            temporalFacts: first.temporalFacts,
            completion: first.completion,
            assignee: first.assignee,
            providerStatus: first.providerStatus,
            appearanceReasons: first.appearanceReasons,
            provenance: first.provenance
        )
        let collision = TaskSourceFixtureValidator.validate(batch(items: [altered]), against: accepted.ledger)

        #expect(accepted.outcome == .valid)
        #expect(replay.outcome == .replay)
        #expect(replay.ledger == accepted.ledger)
        #expect(collision.outcome == .collision)
        #expect(collision.ledger == accepted.ledger)
    }

    @Test func fixtureVersionUpdatesButCraftedCurrentAuthorizationCannotActivateRuntimeOrRetainAnything() {
        let first = reminderItem(version: "v1")
        let initial = TaskSourceFixtureValidator.validate(batch(items: [first]), against: .init())
        let updated = TaskSourceFixtureValidator.validate(batch(items: [reminderItem(version: "v2")]), against: initial.ledger)
        let craftedOutput = TaskSourceAdapterOutput(batch: batch(items: [first]))
        let runtime = TaskSourceRuntimeBoundary.currentState()

        #expect(updated.outcome == .updated)
        #expect(craftedOutput.batch.adapterObservation.permission == .authorized)
        #expect(craftedOutput.batch.adapterObservation.refresh == .current)
        #expect(runtime.availability == .unavailable(.adapterIntegrationMissing))
        #expect(runtime.ledger == .init())
    }

    private func reminderSelection() -> TaskSourceSelection {
        .init(
            configuredScope: .init(id: .init(rawValue: "scope-reminders"), adapterKind: .reminders, exactSourceIdentity: .init(rawValue: "source-reminders"), displayName: "Personal reminders", contractVersion: .current),
            accountIdentity: .init(rawValue: "account-personal"),
            listIdentity: .init(rawValue: "list-errands"),
            sourceIdentity: .init(rawValue: "source-reminders"),
            permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite
        )
    }

    private func reminderItem(
        version: String = "v1",
        dueAt: Date? = nil,
        scheduled: TaskScheduledBlock? = nil,
        completion: TaskCompletionState = .open,
        reasons: Set<TaskSourceAppearanceReason> = [.selectedList, .incomplete]
    ) -> TaskSourceItem {
        let selection = reminderSelection()
        let identity = TaskSourceItemIdentity(selection: selection, recordIdentity: .init(rawValue: "record-1"), occurrenceIdentity: .init(rawValue: "occurrence-1"), sourceVersion: version, recordKind: .reminder)
        return .init(
            identity: identity,
            role: .task,
            contentFingerprint: "content-fingerprint-a",
            temporalFacts: .init(dueAt: dueAt, scheduledBlock: scheduled),
            completion: completion,
            assignee: .init(opaqueIdentity: "person-1", displayLabel: "Nino"),
            providerStatus: .init(opaqueValue: "open", observedAt: date(0)),
            appearanceReasons: reasons,
            provenance: .init(configuredScopeID: selection.configuredScope.id, sourceIdentity: selection.sourceIdentity, evidenceID: .init(rawValue: uuid("00000000-0000-4000-8000-000000000050")), observedAt: date(0), sourceVersion: version)
        )
    }

    private func providerItem(role: TaskSourceRecordRole, meetingStart: Date?, reasons: Set<TaskSourceAppearanceReason>) -> TaskSourceItem {
        let selection = TaskSourceSelection(
            configuredScope: .init(id: .init(rawValue: "scope-provider"), adapterKind: .taskProvider, exactSourceIdentity: .init(rawValue: "source-provider"), displayName: "Work tasks", contractVersion: .current),
            accountIdentity: .init(rawValue: "account-work"), listIdentity: .init(rawValue: "project-1"), sourceIdentity: .init(rawValue: "source-provider"), permissionDisclosure: .providerDeclaredScope
        )
        let identity = TaskSourceItemIdentity(selection: selection, recordIdentity: .init(rawValue: "record-provider"), occurrenceIdentity: .init(rawValue: "occurrence-provider"), sourceVersion: "v1", recordKind: .externalTask)
        return .init(
            identity: identity,
            role: role,
            contentFingerprint: "provider-content-fingerprint",
            temporalFacts: .init(meetingStart: meetingStart),
            completion: .open,
            assignee: nil,
            providerStatus: .init(opaqueValue: "scheduled", observedAt: date(0)),
            appearanceReasons: reasons,
            provenance: .init(configuredScopeID: selection.configuredScope.id, sourceIdentity: selection.sourceIdentity, evidenceID: .init(rawValue: uuid("00000000-0000-4000-8000-000000000052")), observedAt: date(0), sourceVersion: "v1")
        )
    }

    private func batch(items: [TaskSourceItem], observation: TaskSourceUntrustedAdapterObservation = .init(permission: .authorized, refresh: .current, issue: nil)) -> TaskSourceReadBatch {
        .init(selection: reminderSelection(), adapterObservation: observation, observedAt: date(0), items: items)
    }

    private func date(_ seconds: TimeInterval) -> Date {
        Date(timeIntervalSinceReferenceDate: seconds)
    }

    private func uuid(_ value: String) -> UUID {
        UUID(uuidString: value)!
    }
}
