import CloudKit
import Foundation
import Testing
@testable import Minder

struct PersonalSyncPersistenceTests {
    @Test func persistentReopenOfflineRetryAndRuntimeRemainLocal() throws {
        let url = URL.temporaryDirectory.appending(path: "personal-sync-\(UUID().uuidString)")
        let queue = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(queue.enqueue(envelope(), online: false, now: .now) == .queuedOffline)
        #expect(PersonalSyncLocalQueue(url: url, initialState: state()).pending.count == 1)
        #expect(queue.drain(online: false, now: .now) == .queuedOffline)
        #expect(queue.drain(online: true, now: .now) == .applied)
        #expect(PersonalSyncRuntimeBoundary.currentState().contains("unavailable"))
    }
    @Test func cloudKitSeamIsPrivateOnlyAndDoesNotAuthorizeFixtureIdentity() {
        #expect(PersonalSyncPrivateCloudKitSeam.privateDatabaseType() == .private)
        #expect(PersonalSyncPrivateCloudKitSeam.unavailableReasons().count == 4)
    }
    @Test func literalV0MigratesAndCorruptCheckpointFallsBackLocally() throws {
        let legacyURL = URL.temporaryDirectory.appending(path: "personal-v0-\(UUID().uuidString)")
        let legacy = PersonalSyncQueueCheckpointV0(state: state(), pending: [])
        try JSONEncoder().encode(legacy).write(to: legacyURL)
        let migrated = PersonalSyncLocalQueue(url: legacyURL, initialState: state())
        #expect(migrated.recoveryStatus == .replay)
        let corruptURL = URL.temporaryDirectory.appending(path: "personal-corrupt-\(UUID().uuidString)")
        try Data("bad".utf8).write(to: corruptURL)
        #expect(PersonalSyncLocalQueue(url: corruptURL, initialState: state()).recoveryStatus == .corruptFallback)
    }
    @Test func journalRecoveryAndTwoDeviceDivergenceAreDeterministic() throws {
        let url = URL.temporaryDirectory.appending(path: "personal-journal-\(UUID().uuidString)")
        let first = PersonalSyncLocalQueue(url: url, initialState: state())
        _ = first.enqueue(envelope(), online: false, now: .now)
        let data = try #require(first.export())
        try data.write(to: url.appendingPathExtension("journal"))
        let recovered = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(recovered.pending == first.pending)
        #expect(!FileManager.default.fileExists(atPath: url.appendingPathExtension("journal").path))
        #expect(PersonalSyncLocalQueue(url: url, initialState: state()).pending == first.pending)
        let phone = PersonalSyncDeviceID(opaqueValue: "phone"), ipad = PersonalSyncDeviceID(opaqueValue: "ipad")
        let base = PersonalSyncState(scopeID: .init(opaqueValue: "person"), activeDevices: [phone, ipad])
        let phoneResult = PersonalSyncReconciler.reconcile(.init(scopeID: base.scopeID, originDeviceID: phone, operationID: .init(opaqueValue: "p"), mutations: []), into: base)
        let ipadResult = PersonalSyncReconciler.reconcile(.init(scopeID: base.scopeID, originDeviceID: ipad, operationID: .init(opaqueValue: "i"), mutations: []), into: phoneResult.state)
        #expect(phoneResult.status == .applied); #expect(ipadResult.status == .applied)
    }
    @Test func resetRemovalExportDeleteSurviveReopen() throws {
        let url = URL.temporaryDirectory.appending(path: "personal-reset-\(UUID().uuidString)")
        let queue = PersonalSyncLocalQueue(url: url, initialState: state())
        queue.removeDevice(.init(opaqueValue: "phone")); queue.resetForAccountChange(to: .init(opaqueValue: "new")); queue.deleteLocalData()
        let reopened = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(reopened.recoveryStatus == .corruptFallback)
        #expect(reopened.pending.isEmpty)
    }
    @Test func accountResetCannotCarryPriorAccountRecordsOrOperationLedger() {
        let url = URL.temporaryDirectory.appending(path: "personal-account-\(UUID().uuidString)")
        let queue = PersonalSyncLocalQueue(url: url, initialState: state())
        _ = queue.enqueue(envelope(), online: false, now: .now)
        queue.resetForAccountChange(to: .init(opaqueValue: "new-account"))
        let reopened = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(reopened.state.scopeID == .init(opaqueValue: "new-account"))
        #expect(reopened.state.records.isEmpty && reopened.state.appliedOperations.isEmpty && reopened.pending.isEmpty && reopened.state.activeDevices.isEmpty)
    }
    @Test func mainWriteFailurePreservesJournalAndRecoversWhenFailureIsRemoved() {
        let url = URL.temporaryDirectory.appending(path: "personal-write-failure-\(UUID().uuidString)")
        let failed = PersonalSyncLocalQueue(url: url, initialState: state(), failMainWrite: true)
        #expect(failed.enqueue(envelope(), online: false, now: .now) == .corruptFallback)
        #expect(FileManager.default.fileExists(atPath: url.appendingPathExtension("journal").path))
        let recovered = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(recovered.recoveryStatus == .replay)
        #expect(recovered.pending.count == 1)
    }
    @Test func failedEnqueueFreezesLaterDrainAndMutationsUntilReopen() {
        let url = URL.temporaryDirectory.appending(path: "personal-frozen-\(UUID().uuidString)")
        let failed = PersonalSyncLocalQueue(url: url, initialState: state(), failMainWrite: true)
        #expect(failed.enqueue(envelope(), online: false, now: .now) == .corruptFallback)
        #expect(failed.drain(online: true, now: .now) == .corruptFallback)
        #expect(failed.enqueue(.init(scopeID: .init(opaqueValue: "person"), originDeviceID: .init(opaqueValue: "phone"), operationID: .init(opaqueValue: "two"), mutations: []), online: false, now: .now) == .corruptFallback)
        failed.removeDevice(.init(opaqueValue: "phone")); failed.resetForAccountChange(to: .init(opaqueValue: "other"))
        let recovered = PersonalSyncLocalQueue(url: url, initialState: state())
        #expect(recovered.pending.map(\.operationID.opaqueValue) == ["one"])
        #expect(recovered.state.scopeID == .init(opaqueValue: "person"))
    }
    @Test func decodableButInvalidCheckpointCannotBeUsed() throws {
        let url = URL.temporaryDirectory.appending(path: "personal-invalid-\(UUID().uuidString)")
        let invalid = PersonalSyncQueueCheckpoint(state: .init(scopeID: .init(opaqueValue: " "), activeDevices: []), pending: [], retryAttempt: 0, nextRetryAt: nil)
        let invalidQueue = PersonalSyncLocalQueue(url: url, initialState: invalid.state)
        let envelope = try #require(invalidQueue.export())
        try envelope.write(to: url)
        #expect(PersonalSyncLocalQueue(url: url, initialState: state()).recoveryStatus == .corruptFallback)
    }
    private func state() -> PersonalSyncState { .init(scopeID: .init(opaqueValue: "person"), activeDevices: [.init(opaqueValue: "phone")]) }
    private func envelope() -> PersonalSyncEnvelope { .init(scopeID: .init(opaqueValue: "person"), originDeviceID: .init(opaqueValue: "phone"), operationID: .init(opaqueValue: "one"), mutations: []) }
}
