import CloudKit
import Foundation

/// Durable local-first checkpoint and operation queue. It is intentionally a
/// file-backed sidecar until a reviewed SwiftData migration is authorized.
nonisolated struct PersonalSyncQueueCheckpoint: Codable, Equatable, Sendable {
    var state: PersonalSyncState
    var pending: [PersonalSyncEnvelope]
    var retryAttempt: Int
    var nextRetryAt: Date?
}

/// Literal v0 disk layout retained solely for a one-way local migration test.
nonisolated struct PersonalSyncQueueCheckpointV0: Codable, Sendable { let state: PersonalSyncState; let pending: [PersonalSyncEnvelope] }
private nonisolated struct PersonalSyncDiskEnvelope: Codable, Sendable {
    static let currentVersion = 1
    let version: Int
    let checkpoint: PersonalSyncQueueCheckpoint
}

nonisolated enum PersonalSyncPersistenceResult: Equatable, Sendable { case applied, replay, localFallback, queuedOffline, corruptFallback }

/// The coordinator is this queue's sole owner. It crosses into that actor once
/// during construction and is never retained by UI or CloudKit callbacks.
nonisolated final class PersonalSyncLocalQueue: @unchecked Sendable {
    private let url: URL
    private let journalURL: URL
    private let deletionURL: URL
    private let failMainWrite: Bool
    private var checkpoint: PersonalSyncQueueCheckpoint
    private(set) var recoveryStatus: PersonalSyncPersistenceResult?
    private var recoveryRequired = false

    init(url: URL, initialState: PersonalSyncState, failMainWrite: Bool = false) {
        self.url = url; self.journalURL = url.appendingPathExtension("journal"); self.deletionURL = url.appendingPathExtension("deleted")
        self.failMainWrite = failMainWrite
        recoveryStatus = nil
        let fallback = PersonalSyncQueueCheckpoint(state: initialState, pending: [], retryAttempt: 0, nextRetryAt: nil)
        if FileManager.default.fileExists(atPath: deletionURL.path) { checkpoint = fallback; recoveryStatus = .corruptFallback
        } else if let journalData = try? Data(contentsOf: journalURL), let journal = Self.decode(journalData), PersonalSyncReconciler.isValidPersistedState(journal.state) {
            checkpoint = journal; if promoteJournal(journalData) { recoveryStatus = .replay } else { recoveryStatus = .corruptFallback; recoveryRequired = true }
        } else if let data = try? Data(contentsOf: url), let decoded = Self.decode(data), PersonalSyncReconciler.isValidPersistedState(decoded.state) { checkpoint = decoded
        } else if let data = try? Data(contentsOf: url), let legacy = try? JSONDecoder().decode(PersonalSyncQueueCheckpointV0.self, from: data), PersonalSyncReconciler.isValidPersistedState(legacy.state) { checkpoint = .init(state: legacy.state, pending: legacy.pending, retryAttempt: 0, nextRetryAt: nil); recoveryStatus = .replay; _ = persist()
        } else { checkpoint = fallback; if FileManager.default.fileExists(atPath: url.path) { recoveryStatus = .corruptFallback } }
    }

    var state: PersonalSyncState { checkpoint.state }
    var pending: [PersonalSyncEnvelope] { checkpoint.pending }

    @discardableResult func enqueue(_ envelope: PersonalSyncEnvelope, online: Bool, now: Date) -> PersonalSyncPersistenceResult {
        guard !recoveryRequired else { return .corruptFallback }
        let result = PersonalSyncReconciler.reconcile(envelope, into: checkpoint.state)
        switch result.status {
        case .applied: checkpoint.state = result.state
        case .replay: return .replay
        case .localFallback: return .localFallback
        }
        if !online { checkpoint.pending.append(envelope); checkpoint.retryAttempt = 0; checkpoint.nextRetryAt = now; return persisted(.queuedOffline) }
        return persisted(.applied)
    }

    @discardableResult func drain(online: Bool, now: Date) -> PersonalSyncPersistenceResult {
        guard !recoveryRequired else { return .corruptFallback }
        guard online else { checkpoint.retryAttempt += 1; checkpoint.nextRetryAt = now.addingTimeInterval(Double(1 << min(checkpoint.retryAttempt, 6))); return persisted(.queuedOffline) }
        checkpoint.pending.removeAll(); checkpoint.retryAttempt = 0; checkpoint.nextRetryAt = nil; return persisted(.applied)
    }

    func resetForAccountChange(to scope: PersonalSyncScopeID) { guard !recoveryRequired else { return }; checkpoint = .init(state: .init(scopeID: scope, activeDevices: []), pending: [], retryAttempt: 0, nextRetryAt: nil); _ = persisted(.applied) }
    func rebindForAccountChange(to scope: PersonalSyncScopeID) -> PersonalSyncPersistenceResult {
        guard !recoveryRequired else { return .corruptFallback }
        checkpoint = .init(state: PersonalSyncReconciler.resetForAccountChange(to: scope, retainedLocalRecords: checkpoint.state.records), pending: [], retryAttempt: 0, nextRetryAt: nil)
        return persisted(.applied)
    }
    /// Membership comes from the account-private ledger, never from a device's
    /// own cached view. Keeping it in the same journal makes admission and a
    /// relaunch deterministic.
    func replaceActiveDevices(_ devices: Set<PersonalSyncDeviceID>) -> PersonalSyncPersistenceResult {
        guard !recoveryRequired, !devices.isEmpty else { return .corruptFallback }
        checkpoint.state.activeDevices = devices
        checkpoint.state.removedDevices.subtract(devices)
        return persisted(.applied)
    }
    /// Removes every scoped local artifact: queue, checkpoint and the sealed
    /// CloudKit token are owned by the caller and are never retained by this API.
    func clearScopedLocalState() -> PersonalSyncPersistenceResult {
        guard !recoveryRequired else { return .corruptFallback }
        checkpoint.pending.removeAll(); checkpoint.state.records.removeAll(); checkpoint.state.appliedOperations.removeAll()
        checkpoint.state.activeDevices.removeAll(); checkpoint.state.removedDevices.removeAll()
        checkpoint.retryAttempt = 0; checkpoint.nextRetryAt = nil
        return persisted(.applied)
    }
    func removeDevice(_ device: PersonalSyncDeviceID) { guard !recoveryRequired else { return }; checkpoint.state = PersonalSyncReconciler.removeDevice(device, from: checkpoint.state); _ = persisted(.applied) }
    func export() -> Data? { try? JSONEncoder().encode(PersonalSyncDiskEnvelope(version: PersonalSyncDiskEnvelope.currentVersion, checkpoint: checkpoint)) }
    func deleteLocalData() {
        checkpoint = .init(state: .init(scopeID: .init(opaqueValue: "local-fallback"), activeDevices: []), pending: [], retryAttempt: 0, nextRetryAt: nil)
        try? FileManager.default.removeItem(at: url)
        try? FileManager.default.removeItem(at: journalURL)
        try? Data("deleted".utf8).write(to: deletionURL, options: Data.WritingOptions.atomic)
        recoveryStatus = .corruptFallback
    }
    /// Journal then atomically replace checkpoint. A crash before replacement
    /// reopens the journal; after replacement the operation is already in the
    /// reconciler's applied-operation digest, so replay is idempotent.
    private func persist() -> Bool {
        guard let data = try? JSONEncoder().encode(PersonalSyncDiskEnvelope(version: PersonalSyncDiskEnvelope.currentVersion, checkpoint: checkpoint)), (try? data.write(to: journalURL, options: Data.WritingOptions.atomic)) != nil else { return false }
        return promoteJournal(data)
    }
    private func persisted(_ success: PersonalSyncPersistenceResult) -> PersonalSyncPersistenceResult {
        guard persist() else { recoveryRequired = true; recoveryStatus = .corruptFallback; return .corruptFallback }
        return success
    }
    private func promoteJournal(_ data: Data) -> Bool {
        guard !failMainWrite, (try? data.write(to: url, options: Data.WritingOptions.atomic)) != nil else { return false }
        do { try FileManager.default.removeItem(at: journalURL); return true } catch { return false }
    }
    private static func decode(_ data: Data) -> PersonalSyncQueueCheckpoint? {
        guard let envelope = try? JSONDecoder().decode(PersonalSyncDiskEnvelope.self, from: data), envelope.version == PersonalSyncDiskEnvelope.currentVersion else { return nil }
        return envelope.checkpoint
    }
}

/// Apple’s canonical private-database primitive, compile-checked only. No
/// entitlement, account discovery, fetch, modify, or network call is made.
nonisolated enum PersonalSyncPrivateCloudKitSeam {
    static func privateDatabaseType() -> CKDatabase.Scope { .private }
    static func unavailableReasons() -> [String] { ["iCloud entitlement/container missing", "observed account identity/status missing", "data lifecycle approval missing", "two-device authorization missing"] }
}

nonisolated enum PersonalSyncRuntimeBoundary { static func currentState() -> String { "unavailable: personal identity and CloudKit authority are not established" } }
