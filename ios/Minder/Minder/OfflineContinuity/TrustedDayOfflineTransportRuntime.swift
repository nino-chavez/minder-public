import CryptoKit
import Foundation
import Security

/// Test-only interruption points for the authenticated two-file save/remove
/// transaction. Production never supplies one; the default is therefore the
/// same atomic filesystem sequence used before this seam existed.
enum TrustedDayOfflineTransactionInterruption: Equatable, Sendable {
    case afterJournalIntent, afterCheckpointWrite, afterReviewWrite, afterJournalClear
    case afterRemoveReview, afterRemoveCheckpoint
}

/// The journal and review receipt share this tiny injected boundary so tests
/// can prove that a write failure cannot produce a trusted presentation. The
/// checkpoint remains owned by `OfflineContinuityStore`.
protocol TrustedDayOfflineRuntimeFileWriting: Sendable {
    func write(_ data: Data, to url: URL) -> Bool
    func removeItem(at url: URL) -> Bool
}

private final class TrustedDayOfflineRuntimeFileWriter: TrustedDayOfflineRuntimeFileWriting, @unchecked Sendable {
    func write(_ data: Data, to url: URL) -> Bool {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try data.write(to: url, options: .atomic)
            return true
        } catch { return false }
    }

    func removeItem(at url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return true }
        do { try FileManager.default.removeItem(at: url); return true } catch { return false }
    }
}

/// The narrow application-lifecycle mount for local offline continuity and
/// reviewed transport persistence. It owns device-local keys only; source
/// refresh, review receipts, location permission, and route requests stay with
/// their explicit owners.
final class TrustedDayOfflineTransportRuntime: @unchecked Sendable {
    enum OfflineLabel: String, Equatable, Sendable { case offline, stale, sourceLost, unavailable }
    enum StoreState: Equatable, Sendable { case ready, unavailable(OfflineLabel) }
    enum ReconnectState: Equatable, Sendable { case none, unchanged, changed, conflict, sourceLost, rejected }
    private(set) var reconnectState: ReconnectState = .none

    private let offlineURL: URL
    private let reviewURL: URL
    private let transactionURL: URL
    private let transportURL: URL
    private let clock: OfflineContinuityClock
    private let fileWriter: TrustedDayOfflineRuntimeFileWriting
    private let interruption: TrustedDayOfflineTransactionInterruption?

    init?(
        applicationSupportDirectory: URL,
        clock: OfflineContinuityClock = OfflineContinuitySystemClock(),
        keyStore: any OfflineContinuityPersistenceKeyStore & TransportReadinessPersistenceKeyStore = TrustedDayDeviceKeyStore(),
        fileWriter: TrustedDayOfflineRuntimeFileWriting = TrustedDayOfflineRuntimeFileWriter(),
        interruption: TrustedDayOfflineTransactionInterruption? = nil
    ) {
        guard OfflineContinuityRuntimeAuthority.install(keyStore: keyStore),
              TransportReadinessRuntimeAuthority.install(keyStore: keyStore) else { return nil }
        offlineURL = applicationSupportDirectory.appending(path: "trusted-day-offline-continuity.v1")
        reviewURL = applicationSupportDirectory.appending(path: "trusted-day-offline-review.v1")
        transactionURL = applicationSupportDirectory.appending(path: "trusted-day-offline-transaction.v1")
        transportURL = applicationSupportDirectory.appending(path: "trusted-day-transport-readiness.v1")
        self.clock = clock
        self.fileWriter = fileWriter
        self.interruption = interruption
        if let seal = OfflineContinuityRuntimeAuthority.persistenceSeal() { recoverTransaction(seal: seal) }
    }

    /// App-launch convenience only. Failure leaves the feature unavailable;
    /// it never falls back to an in-memory or cloud-backed cache.
    static func launch() -> TrustedDayOfflineTransportRuntime? {
        guard let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else { return nil }
        let runtime = Self(applicationSupportDirectory: directory)
        // Opening both sealed stores at launch makes a bad key, tampered file,
        // or missing local authority visible before any presentation asks for it.
        _ = runtime?.openOfflineStore()
        _ = runtime?.openTransportLedger()
        return runtime
    }

    func checkpoint(input: OfflineContinuityCheckpointInput) -> OfflineContinuityCheckpoint? {
        guard let authority = OfflineContinuityRuntimeAuthority.checkpointAuthority(for: input) else { return nil }
        return try? OfflineContinuityCheckpointBuilder.make(input: input, authority: authority, clock: clock)
    }

    /// The cache transition is committed before its projection is published.
    /// A failed first save or replacement is observable as unavailable by the
    /// caller; this method never leaves a newer live value beside an older cache.
    @discardableResult
    func publish(_ checkpoint: OfflineContinuityCheckpoint) -> Bool {
        guard let store = openOfflineStore() else { return false }
        if let existing = store.storedCheckpoint() {
            return existing.canonicalDigest == checkpoint.canonicalDigest || store.replaceCheckpoint(checkpoint)
        }
        return store.save(checkpoint)
    }

    /// This is the explicit, person-initiated save boundary.  A refresh may
    /// prepare a checkpoint, but it cannot create offline presentation
    /// authority.  The receipt binds every source tuple and every saved Day
    /// view to the exact checkpoint digest and to the earliest source expiry.
    @discardableResult
    func saveReviewedDay(_ checkpoint: OfflineContinuityCheckpoint, displays: [OfflineContinuityReviewedDisplay], now: Date? = nil) -> Bool {
        let instant = now ?? clock.now()
        guard OfflineContinuityStore.checkpointValid(checkpoint, now: instant),
              checkpoint.sources.allSatisfy({ $0.permission == .authorized && $0.coverage == .complete && $0.expiresAt > instant }),
              let earliestExpiry = checkpoint.sources.map(\.expiresAt).min(),
              earliestExpiry > instant,
              let seal = OfflineContinuityRuntimeAuthority.persistenceSeal() else { return false }
        guard Self.valid(displays: displays, for: checkpoint) else { return false }
        let receipt = ReviewedSaveReceipt(checkpoint: checkpoint, displays: displays, issuedAt: instant, expiresAt: earliestExpiry)
        guard writeTransaction(.save(receipt), seal: seal) else { return false }
        guard interruption != .afterJournalIntent else { return false }
        guard publish(checkpoint) else { return false }
        guard interruption != .afterCheckpointWrite else { return false }
        guard writeReview(receipt, seal: seal) else { return false }
        guard interruption != .afterReviewWrite else { return false }
        _ = fileWriter.removeItem(at: transactionURL)
        guard interruption != .afterJournalClear else { return false }
        return true
    }

    /// Explicit Remove revokes the review receipt and the saved checkpoint.
    /// The delete is scoped to the two local files this runtime owns.
    @discardableResult
    func removeReviewedDay() -> Bool {
        guard let seal = OfflineContinuityRuntimeAuthority.persistenceSeal(), writeTransaction(.remove, seal: seal) else { return false }
        guard fileWriter.removeItem(at: reviewURL) else { return false }
        guard interruption != .afterRemoveReview else { return false }
        guard fileWriter.removeItem(at: offlineURL) else { return false }
        guard interruption != .afterRemoveCheckpoint else { return false }
        _ = fileWriter.removeItem(at: transactionURL)
        return true
    }

    func openOfflineStore() -> OfflineContinuityStore? {
        guard let seal = OfflineContinuityRuntimeAuthority.persistenceSeal() else { return nil }
        return OfflineContinuityStore(url: offlineURL, seal: seal, mode: FileManager.default.fileExists(atPath: offlineURL.path) ? .open : .create, clock: clock)
    }

    /// Current production has no sealed TD-50/TD-54 freshness issuer. That is
    /// deliberately visible as unavailable rather than a cloud, source, or
    /// cache-freshness claim.
    func offlineState() -> StoreState {
        guard let checkpoint = openOfflineStore()?.storedCheckpoint() else { return .unavailable(.sourceLost) }
        guard authorities(for: checkpoint) != nil else { return .unavailable(.unavailable) }
        return .ready
    }

    /// Relaunch reads the same authenticated file and can only return the
    /// exact sealed checkpoint. Missing production review/freshness authority
    /// produces an unavailable result, never a guessed cached view.
    func offlineProjection(viewID: String, kind: OfflineContinuityProjectionKind) -> OfflineContinuityProjectionResult {
        guard let checkpoint = openOfflineStore()?.storedCheckpoint(),
              let authorities = authorities(for: checkpoint) else { return .unavailable([]) }
        return OfflineContinuityEvaluator.evaluate(
            checkpoint,
            viewID: viewID,
            kind: kind,
            capacity: OfflineContinuityRuntimeCapacityAuthority.unavailable(),
            availability: authorities.availability,
            freshness: authorities.freshness,
            clock: clock
        )
    }

    /// Returns only the authenticated reviewed display map for the same sealed
    /// checkpoint that produced the offline projection. Legacy receipts without
    /// it are unavailable rather than reconstructed from IDs.
    func reviewedDisplays() -> [OfflineContinuityReviewedDisplay]? {
        guard let checkpoint = openOfflineStore()?.storedCheckpoint(),
              let seal = OfflineContinuityRuntimeAuthority.persistenceSeal(),
              let receipt = Self.decode(url: reviewURL, seal: seal),
              receipt.checkpointDigest == checkpoint.canonicalDigest,
              receipt.sourceKeys == checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key).sorted(),
              receipt.viewBindings == checkpoint.views.map({ .init(viewID: $0.viewID, dayIdentity: $0.dayIdentity, dayKind: $0.dayKind) }).sorted(by: { $0.viewID < $1.viewID }),
              Self.valid(displays: receipt.displays, for: checkpoint) else { return nil }
        return receipt.displays
    }

    static func label(for result: OfflineContinuityProjectionResult) -> OfflineLabel? {
        switch result {
        case .projection: return .offline
        case let .unavailable(markers):
            if markers.contains(where: { $0.status == .revoked }) { return .sourceLost }
            if markers.contains(where: { [.stale, .expired].contains($0.status) }) { return .stale }
            return .offline
        case .corrupt: return .sourceLost
        }
    }

    /// Reconnect comparison never replaces cached values or submits queued
    /// intents. It invalidates only exact returned targets; a new reviewed
    /// checkpoint remains the sole way to restore them.
    @discardableResult
    func applyReconnect(_ upstream: [OfflineContinuityReconnectSource]) -> OfflineContinuityReconnectResult {
        guard let store = openOfflineStore() else { return .rejected }
        let outcome = store.reconnect(upstream: upstream)
        switch outcome {
        case let .changed(targets, _), let .conflict(targets, _), let .sourcesLost(_, targets, _, _):
            for viewID in Set(targets.map(\.viewID)) {
                _ = store.invalidate(Set(targets.filter { $0.viewID == viewID }.map(\.targetID)), viewID: viewID)
            }
            // A changed source can never retain its old approval.  The exact
            // targets stay invalidated in the checkpoint for diagnosis, while
            // presentation requires a fresh explicit Save/Update.
            _ = try? FileManager.default.removeItem(at: reviewURL)
        case .unchanged, .rejected: break
        }
        reconnectState = switch outcome {
        case .unchanged: .unchanged
        case .changed: .changed
        case .conflict: .conflict
        case .sourcesLost: .sourceLost
        case .rejected: .rejected
        }
        return outcome
    }

    /// A successful Calendar refresh must always reconcile the existing saved
    /// provenance before the next live snapshot is composed. The caller that
    /// has richer source rows should call `applyReconnect(_:)`; this helper is
    /// the exact no-substitution baseline for a restored checkpoint.
    @discardableResult
    func applyReconnectFromSavedSources() -> OfflineContinuityReconnectResult {
        guard let checkpoint = openOfflineStore()?.storedCheckpoint() else { return .rejected }
        return applyReconnect(checkpoint.sources.map {
            .init(accountID: $0.accountID, sourceID: $0.sourceID, scopeID: $0.scopeID, snapshotID: $0.snapshotID, sourceVersion: $0.sourceVersion, evidenceVersion: $0.evidenceVersion, permission: $0.permission, coverage: $0.coverage, changedTargets: [], observedAt: $0.observedAt, expiresAt: $0.expiresAt)
        })
    }

    /// Reconnect uses the same freshly read, provenance-bound source rows that
    /// are about to be published. It never substitutes an old checkpoint as
    /// evidence of an unchanged live source.
    @discardableResult
    func applyReconnect(freshSources sources: [TrustedDayOfflineSourceProvenance]) -> OfflineContinuityReconnectResult {
        let upstream = sources.map { source in
            let value = source.source
            return OfflineContinuityReconnectSource(
                accountID: value.accountID,
                sourceID: value.sourceID,
                scopeID: value.scopeID,
                snapshotID: value.snapshotID,
                sourceVersion: value.sourceVersion,
                evidenceVersion: value.evidenceVersion,
                permission: value.permission,
                coverage: value.coverage,
                changedTargets: Set(source.evidence.keys.map { $0.rawValue.uuidString }),
                observedAt: value.observedAt,
                expiresAt: value.expiresAt
            )
        }
        return applyReconnect(upstream)
    }

    /// Time-zone and account transitions are caller-observed events. The mount
    /// receives exact affected targets and can only invalidate those targets.
    @discardableResult
    func invalidate(viewID: String, targets: Set<String>) -> Bool {
        let result = openOfflineStore()?.invalidate(targets, viewID: viewID) == true
        if result { _ = try? FileManager.default.removeItem(at: reviewURL) }
        return result
    }

    /// Lifecycle changes do not guess which saved value is unaffected. The
    /// authenticated checkpoint itself enumerates the exact (view,target)
    /// pairs, so every known value is invalidated before live state can move
    /// to a different Calendar selection, account, permission, or timezone.
    @discardableResult
    func invalidateAllKnownTargets() -> Bool {
        guard let store = openOfflineStore(), let checkpoint = store.storedCheckpoint() else { return false }
        var changed = false
        for view in checkpoint.views {
            let targets = Set(view.payloads.flatMap(\.values).map(\.exactTargetID))
            guard !targets.isEmpty else { continue }
            changed = store.invalidate(targets, viewID: view.viewID) || changed
        }
        if changed { _ = try? FileManager.default.removeItem(at: reviewURL) }
        return changed
    }

    func openTransportLedger() -> TransportReadinessLedgerStore? {
        guard let seal = TransportReadinessRuntimeAuthority.persistenceSeal() else { return nil }
        return TransportReadinessLedgerStore(url: transportURL, seal: seal, mode: FileManager.default.fileExists(atPath: transportURL.path) ? .open : .create)
    }

    private struct ReviewedSaveReceipt: Codable, Equatable {
        static let policyVersion = 1
        let checkpointDigest: String
        let sourceKeys: [String]
        let viewBindings: [ViewBinding]
        let issuedAt: Date
        let expiresAt: Date
        let policyVersion: Int
        let displays: [OfflineContinuityReviewedDisplay]

        struct ViewBinding: Codable, Equatable { let viewID: String; let dayIdentity: String; let dayKind: OfflineContinuityDayKind }

        init(checkpoint: OfflineContinuityCheckpoint, displays: [OfflineContinuityReviewedDisplay], issuedAt: Date, expiresAt: Date) {
            checkpointDigest = checkpoint.canonicalDigest
            sourceKeys = checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key).sorted()
            viewBindings = checkpoint.views.map { .init(viewID: $0.viewID, dayIdentity: $0.dayIdentity, dayKind: $0.dayKind) }.sorted { $0.viewID < $1.viewID }
            self.issuedAt = issuedAt
            self.expiresAt = expiresAt
            policyVersion = Self.policyVersion
            self.displays = displays.sorted { $0.exactTargetID < $1.exactTargetID }
        }
    }

    /// Keep the exact signed receipt bytes. Re-encoding decoded JSON before
    /// verification is not an authentication boundary: encoder ordering can
    /// differ across launch/runtime versions even when the value is unchanged.
    private struct ReviewedSaveEnvelope: Codable { let payload: Data; let tag: String }
    private enum Transaction: Codable { case save(ReviewedSaveReceipt); case remove
        private enum CodingKeys: String, CodingKey { case kind, receipt }
        private enum Kind: String, Codable { case save, remove }
        init(from decoder: Decoder) throws { let box = try decoder.container(keyedBy: CodingKeys.self); switch try box.decode(Kind.self, forKey: .kind) { case .save: self = .save(try box.decode(ReviewedSaveReceipt.self, forKey: .receipt)); case .remove: self = .remove } }
        func encode(to encoder: Encoder) throws { var box = encoder.container(keyedBy: CodingKeys.self); switch self { case let .save(receipt): try box.encode(Kind.save, forKey: .kind); try box.encode(receipt, forKey: .receipt); case .remove: try box.encode(Kind.remove, forKey: .kind) } }
    }
    private struct TransactionEnvelope: Codable { let transaction: Transaction; let tag: String }
    private func authorities(for checkpoint: OfflineContinuityCheckpoint) -> (availability: OfflineContinuityAvailabilityAuthority, freshness: OfflineContinuityFreshnessAuthority)? {
        guard let seal = OfflineContinuityRuntimeAuthority.persistenceSeal(),
              let receipt = Self.decode(url: reviewURL, seal: seal),
              receipt.checkpointDigest == checkpoint.canonicalDigest,
              receipt.sourceKeys == checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key).sorted(),
              receipt.viewBindings == checkpoint.views.map({ .init(viewID: $0.viewID, dayIdentity: $0.dayIdentity, dayKind: $0.dayKind) }).sorted(by: { $0.viewID < $1.viewID }),
              Self.valid(displays: receipt.displays, for: checkpoint),
              let issued = OfflineContinuityReviewedSaveAuthority.make(checkpoint: checkpoint, reviewedAt: receipt.issuedAt, expiresAt: receipt.expiresAt, policyVersion: receipt.policyVersion) else { return nil }
        return (issued.0, issued.1)
    }
    private static func valid(displays: [OfflineContinuityReviewedDisplay], for checkpoint: OfflineContinuityCheckpoint) -> Bool {
        let values = checkpoint.views.flatMap { $0.payloads.flatMap(\.values) }
        let targets = Set(values.map(\.exactTargetID))
        var sourceByTarget = [String: String]()
        for value in values {
            let sourceKey = OfflineContinuityCheckpointBuilder.key(value.provenance)
            if let existing = sourceByTarget[value.exactTargetID], existing != sourceKey { return false }
            sourceByTarget[value.exactTargetID] = sourceKey
        }
        guard displays.count == targets.count, Set(displays.map(\.exactTargetID)) == targets else { return false }
        return displays.allSatisfy { display in
            sourceByTarget[display.exactTargetID] == display.sourceKey
                && !display.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !display.sourceDisplayLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && !display.recoveryLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && display.start.timeIntervalSinceReferenceDate.isFinite && (display.end.map { $0.timeIntervalSinceReferenceDate.isFinite } ?? true)
                && (display.end.map { $0 >= display.start } ?? true)
        }
    }
    private static func encoded(receipt: ReviewedSaveReceipt, seal: OfflineContinuityPersistenceSeal) -> Data? {
        guard let payload = try? JSONEncoder().encode(receipt) else { return nil }
        let tag = Data(HMAC<SHA256>.authenticationCode(for: payload, using: seal.key)).base64EncodedString()
        return try? JSONEncoder().encode(ReviewedSaveEnvelope(payload: payload, tag: tag))
    }
    private static func decode(url: URL, seal: OfflineContinuityPersistenceSeal) -> ReviewedSaveReceipt? {
        guard let data = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(ReviewedSaveEnvelope.self, from: data), let tag = Data(base64Encoded: envelope.tag), HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: envelope.payload, using: seal.key) else { return nil }
        return try? JSONDecoder().decode(ReviewedSaveReceipt.self, from: envelope.payload)
    }
    private func writeReview(_ receipt: ReviewedSaveReceipt, seal: OfflineContinuityPersistenceSeal) -> Bool {
        guard let data = Self.encoded(receipt: receipt, seal: seal) else { return false }
        return fileWriter.write(data, to: reviewURL)
    }
    private func writeTransaction(_ transaction: Transaction, seal: OfflineContinuityPersistenceSeal) -> Bool {
        guard let payload = try? JSONEncoder().encode(transaction) else { return false }
        let tag = Data(HMAC<SHA256>.authenticationCode(for: payload, using: seal.key)).base64EncodedString()
        guard let bytes = try? JSONEncoder().encode(TransactionEnvelope(transaction: transaction, tag: tag)) else { return false }
        return fileWriter.write(bytes, to: transactionURL)
    }
    private func recoverTransaction(seal: OfflineContinuityPersistenceSeal) {
        guard let data = try? Data(contentsOf: transactionURL), let envelope = try? JSONDecoder().decode(TransactionEnvelope.self, from: data), let payload = try? JSONEncoder().encode(envelope.transaction), let tag = Data(base64Encoded: envelope.tag), HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: payload, using: seal.key) else { return }
        switch envelope.transaction {
        case let .save(receipt):
            // Only complete a save when the exact authenticated checkpoint is
            // present. Otherwise discard the incomplete authority; no cached
            // value can render without a matching receipt.
            if openOfflineStore()?.storedCheckpoint()?.canonicalDigest == receipt.checkpointDigest { _ = writeReview(receipt, seal: seal) }
        case .remove:
            _ = fileWriter.removeItem(at: reviewURL)
            _ = fileWriter.removeItem(at: offlineURL)
        }
        _ = fileWriter.removeItem(at: transactionURL)
    }
}

/// Keychain is local device storage. The data files are authenticated with this
/// key and cannot be opened with a different key after relaunch.
private final class TrustedDayDeviceKeyStore: OfflineContinuityPersistenceKeyStore, TransportReadinessPersistenceKeyStore, @unchecked Sendable {
    private let service = "com.nino.minder.trusted-day"
    private let lock = NSLock()

    func loadOrCreateKey(named: String) -> SymmetricKey? {
        lock.lock(); defer { lock.unlock() }
        if let existing = read(named) { return SymmetricKey(data: existing) }
        var bytes = Data(count: 32)
        guard bytes.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 32, $0.baseAddress!) }) == errSecSuccess,
              write(bytes, named: named) else { return nil }
        return SymmetricKey(data: bytes)
    }

    private func read(_ name: String) -> Data? {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var value: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess, let data = value as? Data, data.count == 32 else { return nil }
        return data
    }

    private func write(_ data: Data, named name: String) -> Bool {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: name, kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let status = SecItemAdd(query as CFDictionary, nil)
        if status == errSecSuccess { return true }
        return status == errSecDuplicateItem && read(name) != nil
    }
}
