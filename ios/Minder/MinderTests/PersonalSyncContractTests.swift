import Foundation
import Testing
@testable import Minder

struct PersonalSyncContractTests {
    @Test func offlineEditsMergeIndependentFieldsAcrossEveryOwnedEntityKind() {
        let state = state(records: [record(.minderActivity, "activity-1", ["title": field("School pickup", 1, device("phone"))])])
        let incoming = record(.minderActivity, "activity-1", ["note": field("Bring ID", 2, device("ipad"))])

        let result = PersonalSyncReconciler.reconcile(envelope(device: device("ipad"), operation: "offline-ipad", mutations: [.init(kind: .upsert, record: incoming)]), into: state)

        #expect(result.status == .applied)
        #expect(result.state.records[incoming.identity]?.fields["title"]?.value == "School pickup")
        #expect(result.state.records[incoming.identity]?.fields["note"]?.value == "Bring ID")
        #expect(Set(PersonalSyncEntityKind.allCases).isSuperset(of: [.minderActivity, .dayView, .reviewedRelationship, .overlay, .preparationRoutine, .readinessProfile, .receipt, .preference]))
    }

    @Test func newRecordsAndNewFieldsRejectInventedCausalBases() {
        let phone = device("phone")
        let ipad = device("ipad")
        let base = revision(1, phone)
        let existing = record(.minderActivity, "activity-1", ["title": field("School pickup", 1, phone)])
        let original = state(records: [existing])
        let newField = record(.minderActivity, "activity-1", ["note": field("Bring ID", 2, ipad, base: base)])
        let newRecord = record(.minderActivity, "activity-2", ["title": field("Dentist", 2, ipad, base: base)])

        let fieldResult = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "invented-field-base", mutations: [.init(kind: .upsert, record: newField)]), into: original)
        let recordResult = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "invented-record-base", mutations: [.init(kind: .upsert, record: newRecord)]), into: original)

        #expect(fieldResult.status == .localFallback(.concurrentFieldConflict(recordID: newField.identity, field: "note")))
        #expect(recordResult.status == .localFallback(.concurrentFieldConflict(recordID: newRecord.identity, field: "new-record")))
        #expect(fieldResult.state == original)
        #expect(recordResult.state == original)
    }

    @Test func realPhoneAndIpadSameFieldConcurrencyFailsClosedToTheExistingLocalState() {
        let phone = device("phone")
        let ipad = device("ipad")
        let base = revision(1, phone)
        let local = record(.preference, "home", ["startOfWeek": field("monday", 2, phone, base: base)])
        let state = state(records: [local])
        let concurrent = record(.preference, "home", ["startOfWeek": field("sunday", 2, ipad, base: base)])

        let result = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "same-field", mutations: [.init(kind: .upsert, record: concurrent)]), into: state)

        #expect(result.status == .localFallback(.concurrentFieldConflict(recordID: local.identity, field: "startOfWeek")))
        #expect(result.state == state)
    }

    @Test func explicitCausalSuccessorMergesAndReplayedEnvelopeIsIdempotent() {
        let phone = device("phone")
        let ipad = device("ipad")
        let base = revision(1, phone)
        let initial = record(.overlay, "overlay-1", ["attention": field("priority", 1, phone)])
        let state = state(records: [initial])
        let update = record(.overlay, "overlay-1", ["attention": field("hidden", 2, ipad, base: base)])
        let envelope = envelope(device: ipad, operation: "attention-2", mutations: [.init(kind: .upsert, record: update)])

        let first = PersonalSyncReconciler.reconcile(envelope, into: state)
        let replay = PersonalSyncReconciler.reconcile(envelope, into: first.state)

        #expect(first.status == .applied)
        #expect(first.state.records[update.identity]?.fields["attention"]?.value == "hidden")
        #expect(replay.status == .replay)
        #expect(replay.state == first.state)
    }

    @Test func alteredPayloadWithAnAppliedOperationIDFailsClosed() {
        let phone = device("phone")
        let initial = record(.overlay, "overlay-1", ["attention": field("priority", 1, phone)])
        let accepted = envelope(
            device: phone,
            operation: "stable-operation",
            mutations: [.init(kind: .upsert, record: record(.overlay, "overlay-1", ["attention": field("hidden", 2, phone, base: revision(1, phone))]))]
        )
        let first = PersonalSyncReconciler.reconcile(accepted, into: state(records: [initial]))
        let altered = envelope(
            device: phone,
            operation: "stable-operation",
            mutations: [.init(kind: .upsert, record: record(.overlay, "overlay-1", ["attention": field("priority", 3, phone, base: revision(2, phone))]))]
        )

        let result = PersonalSyncReconciler.reconcile(altered, into: first.state)

        #expect(result.status == .localFallback(.operationIDCollision))
        #expect(result.state == first.state)
    }

    @Test func nonIncrementingCausalSuccessorFailsClosed() {
        let phone = device("phone")
        let base = revision(2, phone)
        let original = state(records: [record(.preference, "home", ["startOfWeek": field("monday", 2, phone, base: revision(1, phone))])])
        let nonIncrementing = record(.preference, "home", ["startOfWeek": field("sunday", 2, phone, base: base)])

        let result = PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "non-incrementing", mutations: [.init(kind: .upsert, record: nonIncrementing)]), into: original)

        #expect(result.status == .localFallback(.concurrentFieldConflict(recordID: nonIncrementing.identity, field: "startOfWeek")))
        #expect(result.state == original)
    }

    @Test func tombstoneRejectsOlderOfflineFieldAndExplicitNewerRestoreCanRecover() {
        let phone = device("phone")
        let initial = record(.preparationRoutine, "routine-1", ["title": field("Airport", 1, phone)])
        let deleted = PersonalSyncRecord(entityKind: .preparationRoutine, opaqueLocalID: "routine-1", fields: [:], deletionRevision: revision(3, phone), deletionBaseRevisions: ["title": revision(1, phone)])
        let deleteResult = PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "delete", mutations: [.init(kind: .delete, record: deleted)]), into: state(records: [initial]))
        let stale = record(.preparationRoutine, "routine-1", ["title": field("Old Airport", 2, device("ipad"))])
        let staleResult = PersonalSyncReconciler.reconcile(envelope(device: device("ipad"), operation: "offline-old", mutations: [.init(kind: .upsert, record: stale)]), into: deleteResult.state)
        let restored = record(.preparationRoutine, "routine-1", ["title": field("Airport checklist", 4, device("ipad"), base: revision(3, phone))])
        let restoreResult = PersonalSyncReconciler.reconcile(envelope(device: device("ipad"), operation: "restore", mutations: [.init(kind: .restore, record: restored)]), into: staleResult.state)

        #expect(deleteResult.status == .applied)
        #expect(staleResult.status == .applied)
        #expect(staleResult.state.records[initial.identity]?.deletionRevision == revision(3, phone))
        #expect(restoreResult.status == .applied)
        #expect(restoreResult.state.records[initial.identity]?.deletionRevision == nil)
        #expect(restoreResult.state.records[initial.identity]?.fields["title"]?.value == "Airport checklist")
    }

    @Test func concurrentEditAndDeleteFailsClosedToTheEditedState() {
        let phone = device("phone")
        let ipad = device("ipad")
        let base = revision(1, phone)
        let edited = record(.preparationRoutine, "routine-1", ["title": field("Airport checklist", 2, ipad, base: base)])
        let original = state(records: [edited])
        let delete = PersonalSyncRecord(
            entityKind: .preparationRoutine,
            opaqueLocalID: "routine-1",
            fields: [:],
            deletionRevision: revision(2, phone),
            deletionBaseRevisions: ["title": base]
        )

        let result = PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "concurrent-delete", mutations: [.init(kind: .delete, record: delete)]), into: original)

        #expect(result.status == .localFallback(.invalidDelete(recordID: delete.identity)))
        #expect(result.state == original)
    }

    @Test func emptyOrNonIncreasingRestoreFailsClosed() {
        let phone = device("phone")
        let ipad = device("ipad")
        let tombstone = revision(3, phone)
        let deleted = PersonalSyncRecord(
            entityKind: .preparationRoutine,
            opaqueLocalID: "routine-1",
            fields: ["title": field("Airport", 1, phone)],
            deletionRevision: tombstone,
            deletionBaseRevisions: ["title": revision(1, phone)]
        )
        let original = state(records: [deleted])
        let empty = record(.preparationRoutine, "routine-1", [:])
        let nonIncreasing = record(.preparationRoutine, "routine-1", ["title": field("Airport checklist", 3, ipad, base: tombstone)])

        let emptyResult = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "empty-restore", mutations: [.init(kind: .restore, record: empty)]), into: original)
        let olderResult = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "older-restore", mutations: [.init(kind: .restore, record: nonIncreasing)]), into: original)

        #expect(emptyResult.status == .localFallback(.invalidRestore(recordID: empty.identity)))
        #expect(olderResult.status == .localFallback(.invalidRestore(recordID: nonIncreasing.identity)))
        #expect(emptyResult.state == original)
        #expect(olderResult.state == original)
    }

    @Test func removedDeviceAndScopeChangeKeepTheLocalFallbackUntouched() {
        let phone = device("phone")
        let ipad = device("ipad")
        let initial = record(.readinessProfile, "profile-1", ["security": field("30", 1, phone)])
        let original = state(records: [initial])
        let afterRemoval = PersonalSyncReconciler.removeDevice(ipad, from: original)
        let update = record(.readinessProfile, "profile-1", ["security": field("45", 2, ipad)])
        let removed = PersonalSyncReconciler.reconcile(envelope(device: ipad, operation: "after-remove", mutations: [.init(kind: .upsert, record: update)]), into: afterRemoval)
        let differentScope = PersonalSyncEnvelope(scopeID: scope("new-person"), originDeviceID: phone, operationID: .init(opaqueValue: "wrong-scope"), mutations: [.init(kind: .upsert, record: update)])
        let changed = PersonalSyncReconciler.reconcile(differentScope, into: original)

        #expect(removed.status == .localFallback(.removedDevice))
        #expect(removed.state == afterRemoval)
        #expect(changed.status == .localFallback(.scopeChanged))
        #expect(changed.state == original)
    }

    @Test func legacyMigrationAndExplicitAccountResetNeverCarryAnotherScopeForward() {
        let phone = device("phone")
        let migrated = PersonalSyncMigration.migrateV0(.init(entityKind: .dayView, opaqueLocalID: "view-1", payload: "work"), deviceID: phone)
        let retained = [migrated.identity: migrated]
        let reset = PersonalSyncReconciler.resetForAccountChange(to: scope("replacement-device-owner"), retainedLocalRecords: retained)
        let unsupported = PersonalSyncEnvelope(scopeID: reset.scopeID, originDeviceID: phone, operationID: .init(opaqueValue: "future-schema"), mutations: [], schemaVersion: 99)
        let result = PersonalSyncReconciler.reconcile(unsupported, into: reset)

        #expect(migrated.fields["payload"]?.value == "work")
        #expect(reset.scopeID == scope("replacement-device-owner"))
        #expect(reset.activeDevices.isEmpty)
        #expect(reset.records == retained)
        #expect(result.status == .localFallback(.unsupportedSchema(99)))
    }

    @Test func emptyOpaqueValuesFieldKeysAndNegativeCountersFailClosed() {
        let phone = device("phone")
        let valid = record(.receipt, "receipt-1", ["outcome": field("saved", 1, phone)])
        let original = state(records: [valid])
        let emptyID = record(.receipt, " ", ["outcome": field("saved", 1, phone)])
        let emptyKey = record(.receipt, "receipt-2", [" ": field("saved", 1, phone)])
        let negative = record(.receipt, "receipt-3", ["outcome": field("saved", -1, phone)])

        #expect(PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "empty-id", mutations: [.init(kind: .upsert, record: emptyID)]), into: original).status == .localFallback(.invalidOpaqueIdentifier))
        #expect(PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "empty-key", mutations: [.init(kind: .upsert, record: emptyKey)]), into: original).status == .localFallback(.invalidFieldKey(recordID: emptyKey.identity)))
        #expect(PersonalSyncReconciler.reconcile(envelope(device: phone, operation: "negative", mutations: [.init(kind: .upsert, record: negative)]), into: original).status == .localFallback(.negativeRevision(recordID: negative.identity)))
    }

    @Test func invalidDecodedStateFailsClosedWithoutRewritingIt() {
        let phone = device("phone")
        let valid = record(.receipt, "receipt-1", ["outcome": field("saved", 1, phone)])
        let invalidStates = [
            PersonalSyncState(scopeID: scope(" "), activeDevices: [phone]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [device(" ")]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], removedDevices: [phone]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: ["wrong-key": valid]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: [valid.identity: record(.receipt, "receipt-1", [" ": field("saved", 1, phone)])]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: [valid.identity: record(.receipt, "receipt-1", ["outcome": field("saved", -1, phone)])]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: [valid.identity: record(.receipt, "receipt-1", ["outcome": field("saved", 2, phone, base: revision(2, phone))])]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: [valid.identity: PersonalSyncRecord(entityKind: .receipt, opaqueLocalID: "receipt-1", fields: ["outcome": field("saved", 1, phone)], deletionBaseRevisions: ["outcome": revision(1, phone)])]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], records: [valid.identity: PersonalSyncRecord(entityKind: .receipt, opaqueLocalID: "receipt-1", fields: ["outcome": field("saved", 1, phone)], deletionRevision: revision(1, phone), deletionBaseRevisions: ["outcome": revision(1, phone)])]),
            PersonalSyncState(scopeID: scope("person-a"), activeDevices: [phone], appliedOperations: [.init(opaqueValue: "operation"): .init(opaqueValue: String(repeating: "A", count: 64))])
        ]
        let incoming = envelope(device: phone, operation: "valid-envelope", mutations: [])

        for invalid in invalidStates {
            let result = PersonalSyncReconciler.reconcile(incoming, into: invalid)
            #expect(result.status == .localFallback(.invalidState))
            #expect(result.state == invalid)
        }
    }

    private func state(records: [PersonalSyncRecord]) -> PersonalSyncState {
        .init(scopeID: scope("person-a"), activeDevices: [device("phone"), device("ipad")], records: Dictionary(uniqueKeysWithValues: records.map { ($0.identity, $0) }))
    }

    private func envelope(device: PersonalSyncDeviceID, operation: String, mutations: [PersonalSyncMutation]) -> PersonalSyncEnvelope {
        .init(scopeID: scope("person-a"), originDeviceID: device, operationID: .init(opaqueValue: operation), mutations: mutations)
    }

    private func record(_ kind: PersonalSyncEntityKind, _ id: String, _ fields: [String: PersonalSyncField]) -> PersonalSyncRecord {
        .init(entityKind: kind, opaqueLocalID: id, fields: fields)
    }

    private func field(_ value: String, _ counter: Int, _ deviceID: PersonalSyncDeviceID, base: PersonalSyncRevision? = nil) -> PersonalSyncField {
        .init(value: value, revision: revision(counter, deviceID), baseRevision: base)
    }

    private func revision(_ counter: Int, _ deviceID: PersonalSyncDeviceID) -> PersonalSyncRevision {
        .init(counter: counter, deviceID: deviceID)
    }

    private func device(_ value: String) -> PersonalSyncDeviceID { .init(opaqueValue: value) }
    private func scope(_ value: String) -> PersonalSyncScopeID { .init(opaqueValue: value) }
}
