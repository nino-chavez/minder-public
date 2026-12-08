import CryptoKit
import Foundation
import Testing
@testable import Minder

@Suite(.serialized)
struct TaskSourceLocalAuthorityTests {
    private let now = Date(timeIntervalSinceReferenceDate: 50_000)

    @Test func highWaterRejectsRollbackDeletionAndDecrementAfterRelaunch() {
        let keys = MemoryKeys(); let store = MemoryStore()
        TaskSourceLocalAuthority.resetForFixture(); defer { TaskSourceLocalAuthority.resetForFixture() }
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        let first = issue("v1", keys: keys, store: store)
        guard case .success = first, let generationTen = keys.highestAcceptedGeneration(named: "minder.trusted-day.task-source.v1") else { Issue.record("Expected first receipt"); return }
        #expect(generationTen == 1)
        let original = store.data
        guard case .success = issue("v2", keys: keys, store: store) else { Issue.record("Expected newer receipt"); return }
        #expect(keys.highestAcceptedGeneration(named: "minder.trusted-day.task-source.v1") == 2)
        #expect(!keys.recordHighestAcceptedGeneration(1, named: "minder.trusted-day.task-source.v1"))
        store.data = original
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
        keys.highWater = nil
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
    }

    @Test func resetRetainsEpochAndWriteOrKeyFailureNeverMountsSnapshots() {
        let keys = MemoryKeys(); let store = MemoryStore()
        TaskSourceLocalAuthority.resetForFixture(); defer { TaskSourceLocalAuthority.resetForFixture() }
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        guard case .success = issue("v1", keys: keys, store: store) else { Issue.record("Expected initial receipt"); return }
        #expect(TaskSourceLocalAuthority.reset())
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
        guard case .success = issue("v2", keys: keys, store: store) else { Issue.record("Expected reselection receipt"); return }
        #expect(keys.highWater == 2)
        store.failWrite = true
        guard case .failure(.writeFailed) = issue("v3", keys: keys, store: store) else {
            Issue.record("Expected atomic write failure")
            return
        }
        #expect(keys.highWater == 2)
        keys.key = SymmetricKey(data: Data(repeating: 9, count: 32))
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
    }

    @Test func highWaterFailureAfterFileMutationClearsCachedReceiptAndFailsRelaunch() {
        let keys = MemoryKeys(); let store = MemoryStore()
        TaskSourceLocalAuthority.resetForFixture(); defer { TaskSourceLocalAuthority.resetForFixture() }
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        guard case .success = issue("v1", keys: keys, store: store) else { Issue.record("Expected v1 receipt"); return }
        let v1Data = store.data
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).count == 1)

        keys.failRecord = true
        guard case .failure(.writeFailed) = issue("v2", keys: keys, store: store) else {
            Issue.record("Expected high-water record failure")
            return
        }
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
        #expect(keys.highWater == 1)
        #expect(store.data != v1Data)

        keys.failRecord = false
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
    }

    @Test func expiredTamperedAndWrongKeyReceiptsDoNotMount() {
        let keys = MemoryKeys(); let store = MemoryStore()
        TaskSourceLocalAuthority.resetForFixture(); defer { TaskSourceLocalAuthority.resetForFixture() }
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        let selection = selection()
        let output = TaskSourceAdapterOutput(batch: batch(selection: selection, version: "v1"))
        guard case let .success(snapshots) = TrustedTaskSourceProjectionAdapter.RuntimeAuthority.acceptReviewedOutputs([output], configuredScopes: [.init(selection: selection)], now: now, expiresAt: now.addingTimeInterval(1)) else {
            Issue.record("Expected sealed snapshot")
            return
        }
        #expect(snapshots.count == 1)
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).count == 1)
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now.addingTimeInterval(2)).isEmpty)
        let cleanReceipt = store.data
        guard var tampered = store.data, !tampered.isEmpty else {
            Issue.record("Expected a persisted authority envelope to tamper with.")
            return
        }
        tampered[tampered.startIndex] ^= 0x01
        store.data = tampered
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)

        store.data = cleanReceipt
        keys.key = SymmetricKey(data: Data(repeating: 3, count: 32))
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
    }

    @Test func highWaterReadbackFailureAfterRecordClearsCacheUntilSafeRelaunch() {
        let keys = MemoryKeys(); let store = MemoryStore()
        TaskSourceLocalAuthority.resetForFixture(); defer { TaskSourceLocalAuthority.resetForFixture() }
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        guard case .success = issue("v1", keys: keys, store: store) else { Issue.record("Expected v1 receipt"); return }
        keys.failReadAfterRecord = true
        guard case .failure(.writeFailed) = issue("v2", keys: keys, store: store) else {
            Issue.record("Expected high-water readback failure")
            return
        }
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).isEmpty)
        #expect(keys.highWater == 2)
        keys.failRead = false
        TaskSourceLocalAuthority.resetForFixture()
        #expect(TaskSourceLocalAuthority.install(keyStore: keys, store: store, now: now))
        #expect(TaskSourceLocalAuthority.currentConfiguredScopes(now: now).count == 1)
    }

    private func issue(_ version: String, keys: MemoryKeys, store: MemoryStore) -> Result<[TrustedTaskSourceProjectionAdapter.VerifiedSnapshot], TaskSourceLocalAuthorityError> {
        let selection = selection()
        return TrustedTaskSourceProjectionAdapter.RuntimeAuthority.acceptReviewedOutputs([.init(batch: batch(selection: selection, version: version))], configuredScopes: [.init(selection: selection)], now: now, expiresAt: now.addingTimeInterval(600))
    }

    private func selection() -> TaskSourceSelection {
        .init(configuredScope: .init(id: .init(rawValue: "reminders"), adapterKind: .reminders, exactSourceIdentity: .init(rawValue: "source"), displayName: "Personal", contractVersion: .current), accountIdentity: .init(rawValue: "account"), listIdentity: .init(rawValue: "list"), sourceIdentity: .init(rawValue: "source"), permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite)
    }

    private func batch(selection: TaskSourceSelection, version: String) -> TaskSourceReadBatch {
        let identity = TaskSourceItemIdentity(selection: selection, recordIdentity: .init(rawValue: "record"), occurrenceIdentity: .init(rawValue: "occurrence"), sourceVersion: version, recordKind: .reminder)
        let item = TaskSourceItem(identity: identity, role: .task, displayTitle: "Pay bill", contentFingerprint: "fp-\(version)", temporalFacts: .init(), completion: .open, assignee: nil, providerStatus: .init(opaqueValue: "open", observedAt: now), appearanceReasons: [.selectedList, .incomplete], provenance: .init(configuredScopeID: selection.configuredScope.id, sourceIdentity: selection.sourceIdentity, evidenceID: .init(rawValue: UUID()), observedAt: now, sourceVersion: version))
        return .init(selection: selection, adapterObservation: .init(permission: .authorized, refresh: .current, issue: nil), observedAt: now, items: [item])
    }
}

private final class MemoryKeys: TaskSourcePersistenceKeyStore, @unchecked Sendable {
    var key = SymmetricKey(data: Data(repeating: 7, count: 32)); var highWater: Int?; var failRecord = false; var failRead = false; var failReadAfterRecord = false
    func loadOrCreateKey(named: String) -> SymmetricKey? { key }
    func highestAcceptedGeneration(named: String) -> Int? { failRead ? nil : highWater }
    func recordHighestAcceptedGeneration(_ generation: Int, named: String) -> Bool {
        guard !failRecord, highWater.map({ generation >= $0 }) ?? true else { return false }
        highWater = generation
        if failReadAfterRecord { failRead = true }
        return true
    }
}

private final class MemoryStore: TaskSourceLocalAuthorityStore, @unchecked Sendable {
    var data: Data?; var failWrite = false
    func read() throws -> Data? { data }
    func replaceAtomically(_ data: Data) throws { if failWrite { throw CocoaError(.fileWriteUnknown) }; self.data = data }
    func remove() throws { data = nil }
}
