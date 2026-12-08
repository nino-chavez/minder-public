import CryptoKit
import Foundation

/// Authenticated local storage for the bounded selection review queue. The
/// caller supplies a device-held key; no key material is serialized beside the
/// selection. A bad tag, malformed payload, or failed write is a hard stop.
final class SelectedCommunicationDurableStore: @unchecked Sendable {
    enum StoreError: Error, Equatable { case corrupt, unavailable, writeFailed }

    private struct Envelope: Codable { let version: Int; let payload: Data; let tag: Data }
    private let url: URL
    private let key: SymmetricKey
    private let fileManager: FileManager
    private let lock = NSLock()

    init(url: URL, key: Data, fileManager: FileManager = .default) throws {
        guard key.count == 32 else { throw StoreError.unavailable }
        self.url = url; self.key = SymmetricKey(data: key); self.fileManager = fileManager
    }

    func load(now: Date = .now) throws -> SelectedCommunicationState {
        try lock.withLock {
            let state = try read(now: now)
            // Always rewrite the authenticated canonical state before exposing
            // it. This makes expiry purge durable, and a failed purge write is
            // never presented as a successful load/export.
            try write(state, now: now)
            return try read(now: now)
        }
    }

    func reconcile(_ envelope: SelectedCommunicationEnvelope, authority: SelectedCommunicationSelectionAuthority?, now: Date = .now) throws -> SelectedCommunicationIntakeResult {
        try mutate(now: now) { state in
            let outcome = SelectedCommunicationIntake.reconcile(envelope, authority: authority, into: state, now: now)
            state = outcome.0; return outcome.1
        }
    }

    func decide(_ decision: SelectedCommunicationReviewDecision, operationID: SelectedCommunicationID, correctionText: String? = nil, now: Date = .now) throws -> SelectedCommunicationIntakeResult {
        try mutate(now: now) { state in
            let outcome = SelectedCommunicationIntake.decide(decision, operationID: operationID, correctionText: correctionText, into: state, now: now)
            state = outcome.0; return outcome.1
        }
    }

    func delete(operationID: SelectedCommunicationID, now: Date = .now) throws -> SelectedCommunicationIntakeResult {
        try mutate(now: now) { state in
            let outcome = SelectedCommunicationIntake.delete(operationID: operationID, from: state)
            state = outcome.0
            scrub(operationIDs: [operationID], from: &state)
            return outcome.1
        }
    }

    /// Revoke is local and irreversible: raw content, corrections, and the
    /// link route are all removed for this account or source application.
    func revoke(accountID: SelectedCommunicationID? = nil, sourceAppID: SelectedCommunicationID? = nil, now: Date = .now) throws {
        guard accountID != nil || sourceAppID != nil else { return }
        _ = try mutate(now: now) { state in
            let ids = state.operationPointers.compactMap { id, pointer in
                (accountID == nil || pointer.accountID == accountID) && (sourceAppID == nil || pointer.sourceAppID == sourceAppID) ? id : nil
            }
            scrub(operationIDs: ids, from: &state)
            return ()
        }
    }

    func redactedExport(now: Date = .now) throws -> Data {
        let state = try load(now: now)
        let rows = state.drafts.values.map { ["operationID": $0.operationID.rawValue, "status": $0.status.rawValue, "contentDigest": $0.contentDigest, "retentionExpiresAt": ISO8601DateFormatter().string(from: $0.retentionExpiresAt)] }
        return try JSONSerialization.data(withJSONObject: rows, options: [.sortedKeys])
    }

    private func mutate<T>(now: Date, _ change: (inout SelectedCommunicationState) throws -> T) throws -> T {
        try lock.withLock {
            var state = try read(now: now)
            let result = try change(&state)
            try write(state, now: now)
            return result
        }
    }

    private func read(now: Date) throws -> SelectedCommunicationState {
        guard fileManager.fileExists(atPath: url.path) else { return .init() }
        guard let raw = try? Data(contentsOf: url), raw.count <= 1_000_000,
              let envelope = try? JSONDecoder().decode(Envelope.self, from: raw), envelope.version == 1,
              HMAC<SHA256>.isValidAuthenticationCode(envelope.tag, authenticating: envelope.payload, using: key),
              let state = try? SelectedCommunicationState.reload(envelope.payload, now: now) else { throw StoreError.corrupt }
        return state
    }

    private func write(_ state: SelectedCommunicationState, now: Date) throws {
        var retained = state
        // Contract-level state retains tombstones for pure value tests. The
        // durable production store does not: an expired/deleted selection must
        // not keep a pointer, link route, digest, correction, or proposal.
        scrub(operationIDs: retained.drafts.values.filter { $0.status == .deleted }.map(\.operationID), from: &retained)
        let payload: Data
        do { payload = try JSONEncoder().encode(try SelectedCommunicationState.reload(JSONEncoder().encode(retained), now: now)) } catch { throw StoreError.writeFailed }
        let wrapped = Envelope(version: 1, payload: payload, tag: Data(HMAC<SHA256>.authenticationCode(for: payload, using: key)))
        guard let data = try? JSONEncoder().encode(wrapped) else { throw StoreError.writeFailed }
        do {
            try fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
        } catch { throw StoreError.writeFailed }
    }

    private func scrub(operationIDs: [SelectedCommunicationID], from state: inout SelectedCommunicationState) {
        let digests = operationIDs.compactMap { state.operations[$0] ?? state.deduplicatedOperations[$0] }
        for id in operationIDs {
            state.operations.removeValue(forKey: id)
            state.deduplicatedOperations.removeValue(forKey: id)
            state.operationPointers.removeValue(forKey: id)
            state.drafts.removeValue(forKey: id)
        }
        state.authorityUses = state.authorityUses.filter { !digests.contains($0.value) }
        state.consentUses = state.consentUses.filter { !digests.contains($0.value) }
        // The contract's set deliberately carries no reverse operation map.
        // Clear it rather than retain a deleted item's hidden identity; this
        // also lets a person explicitly select the same item again.
        if !operationIDs.isEmpty { state.dedupeKeys = [] }
    }
}
