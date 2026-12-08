import CryptoKit
import Foundation
import Security

/// Device-owned key material is deliberately separate from the serialized
/// receipt. A Keychain implementation belongs at app bootstrap; this contract
/// fails closed until one is installed.
protocol TaskSourcePersistenceKeyStore: Sendable {
    func loadOrCreateKey(named: String) -> SymmetricKey?
    func highestAcceptedGeneration(named: String) -> Int?
    func recordHighestAcceptedGeneration(_ generation: Int, named: String) -> Bool
}

protocol TaskSourceLocalAuthorityStore: Sendable {
    func read() throws -> Data?
    func replaceAtomically(_ data: Data) throws
    func remove() throws
}

enum TaskSourceLocalAuthorityError: Error, Equatable {
    case unavailable
    case malformed
    case authenticationFailed
    case rollback
    case writeFailed
}

/// A small Codable representation of the read-only task contract. It omits
/// provider handles and every write/action capability by construction.
private nonisolated struct TaskSourceStoredEnvelope: Codable {
    let schema: Int
    let generation: Int
    let issuedAt: Date
    let expiresAt: Date
    let batches: [TaskSourceStoredBatch]
    let mac: Data
}

private nonisolated struct TaskSourceStoredUnsignedEnvelope: Codable {
    let schema: Int
    let generation: Int
    let issuedAt: Date
    let expiresAt: Date
    let batches: [TaskSourceStoredBatch]
}

private nonisolated struct TaskSourceStoredBatch: Codable {
    let scopeID, adapterKind, exactSource, displayName, account, list, source, disclosure: String
    let observedAt: Date
    let items: [TaskSourceStoredItem]
}

private nonisolated struct TaskSourceStoredItem: Codable {
    let record, occurrence, version, kind, role, title, fingerprint, status: String
    let dueAt, scheduledStart, scheduledEnd, meetingStart, completedAt: Date?
    let assigneeID, assigneeLabel: String?
    let reasons: [String]
    let evidenceID: UUID
    let evidenceObservedAt: Date
}

/// Created only by the authenticated local authority. The adapter file can
/// read it to mint its private snapshot type, while no caller can construct a
/// payload from arbitrary provider data.
struct TaskSourceAuthorityValidatedPayload: Sendable {
    let batches: [TaskSourceReadBatch]
    let issuedAt: Date
    let expiresAt: Date
    fileprivate init(batches: [TaskSourceReadBatch], issuedAt: Date, expiresAt: Date) {
        self.batches = batches; self.issuedAt = issuedAt; self.expiresAt = expiresAt
    }
}

/// The sole production owner for task-source persistence. It accepts the
/// reviewed adapter output type, not provider payloads, and only seals batches
/// that pass the existing exact-set/replay validator.
enum TaskSourceLocalAuthority {
    private static let lock = NSLock()
    private static let keyName = "minder.trusted-day.task-source.v1"
    private static var keyStore: (any TaskSourcePersistenceKeyStore)?
    private static var store: (any TaskSourceLocalAuthorityStore)?
    private static var cached: TaskSourceAuthorityValidatedPayload?

    @discardableResult
    static func install(
        keyStore candidateKeyStore: some TaskSourcePersistenceKeyStore,
        store candidateStore: some TaskSourceLocalAuthorityStore,
        now: Date
    ) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard keyStore == nil, store == nil,
              candidateKeyStore.loadOrCreateKey(named: keyName) != nil else { return false }
        keyStore = candidateKeyStore
        store = candidateStore
        cached = try? restoreLocked(now: now)
        return true
    }

    static func currentValidatedPayload(now: Date = .now) -> TaskSourceAuthorityValidatedPayload? {
        lock.lock(); defer { lock.unlock() }
        guard let cached, cached.issuedAt <= now, now < cached.expiresAt else { return nil }
        return cached
    }

    /// The current selected scopes are derived only from authenticated local
    /// receipts. A missing, expired, reset, or unauthenticated receipt has no
    /// selected scope and cannot silently re-select a provider source.
    static func currentConfiguredScopes(now: Date = .now) -> [TrustedTaskSourceProjectionAdapter.ConfiguredScope] {
        lock.lock(); defer { lock.unlock() }
        guard let payload = cached, payload.issuedAt <= now, now < payload.expiresAt else { return [] }
        return payload.batches.map { .init(selection: $0.selection) }
    }

    /// This takes only `TaskSourceAdapterOutput`, the established output from
    /// Minder's reviewed local source adapters. It has no overload accepting
    /// provider records, raw dictionaries, or arbitrary task candidates.
    @discardableResult
    @MainActor
    static func persistReviewedOutputs(
        reviewedOutputs: [TaskSourceAdapterOutput],
        configuredScopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope],
        now: Date,
        expiresAt: Date
    ) -> Result<TaskSourceAuthorityValidatedPayload, TaskSourceLocalAuthorityError> {
        lock.lock(); defer { lock.unlock() }
        guard let keyStore, let store, let key = keyStore.loadOrCreateKey(named: keyName),
              now < expiresAt else { return .failure(.unavailable) }
        let batches = reviewedOutputs.map(\.batch)
        guard exactCurrent(batches: batches, scopes: configuredScopes) else { return .failure(.malformed) }
        var ledger = TaskSourceIngestionLedger()
        for batch in batches {
            let result = TaskSourceFixtureValidator.validate(batch, against: ledger)
            guard result.outcome == .valid || result.outcome == .updated || result.outcome == .replay else { return .failure(.malformed) }
            ledger = result.ledger
        }
        let previous: TaskSourceStoredEnvelope?
        do { previous = try readEnvelope(store: store, key: key) }
        catch { return .failure(.authenticationFailed) }
        let highWater = keyStore.highestAcceptedGeneration(named: keyName)
        guard previous == nil || highWater != nil else { return .failure(.rollback) }
        guard previous.map({ highWater == $0.generation }) ?? true else { return .failure(.rollback) }
        let generation = max(previous?.generation ?? 0, highWater ?? 0) + 1
        let unsigned = TaskSourceStoredUnsignedEnvelope(schema: 1, generation: generation, issuedAt: now, expiresAt: expiresAt, batches: batches.map(TaskSourceStoredBatch.init))
        guard let data = try? encoded(unsigned), let mac = authenticate(data, key: key),
              let envelope = try? encoded(TaskSourceStoredEnvelope(schema: unsigned.schema, generation: unsigned.generation, issuedAt: unsigned.issuedAt, expiresAt: unsigned.expiresAt, batches: unsigned.batches, mac: mac)) else { return .failure(.writeFailed) }
        do { try store.replaceAtomically(envelope) } catch { return .failure(.writeFailed) }
        guard keyStore.recordHighestAcceptedGeneration(generation, named: keyName),
              keyStore.highestAcceptedGeneration(named: keyName) == generation else {
            // The file has already changed. Do not leave an earlier receipt
            // mounted in-process while its persisted high-water is unknown.
            cached = nil
            return .failure(.writeFailed)
        }
        let payload = TaskSourceAuthorityValidatedPayload(batches: batches, issuedAt: now, expiresAt: expiresAt)
        cached = payload
        return .success(payload)
    }

    @discardableResult
    static func reset() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let store else { return false }
        do { try store.remove(); cached = nil; return true } catch { return false }
    }

    private static func restoreLocked(now: Date) throws -> TaskSourceAuthorityValidatedPayload {
        guard let keyStore, let store, let key = keyStore.loadOrCreateKey(named: keyName),
              let envelope = try readEnvelope(store: store, key: key),
              envelope.schema == 1, envelope.generation > 0,
              envelope.issuedAt <= now, now < envelope.expiresAt,
              let highWater = keyStore.highestAcceptedGeneration(named: keyName),
              envelope.generation == highWater,
              keyStore.recordHighestAcceptedGeneration(envelope.generation, named: keyName) else { throw TaskSourceLocalAuthorityError.authenticationFailed }
        let batches = try envelope.batches.map { try $0.batch() }
        guard exactCurrent(batches: batches, scopes: batches.map { .init(selection: $0.selection) }) else { throw TaskSourceLocalAuthorityError.malformed }
        return .init(batches: batches, issuedAt: envelope.issuedAt, expiresAt: envelope.expiresAt)
    }

    private static func exactCurrent(batches: [TaskSourceReadBatch], scopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope]) -> Bool {
        let scopeIDs = scopes.map { $0.selection.configuredScope.id }
        guard !scopes.isEmpty, Set(scopeIDs).count == scopes.count,
              batches.count == scopes.count,
              Set(batches.map { $0.selection.configuredScope.id }) == Set(scopeIDs),
              scopes.allSatisfy(\.isWellFormed),
              batches.allSatisfy({ $0.isWellFormed && $0.adapterObservation.permission == .authorized && $0.adapterObservation.refresh == .current && $0.adapterObservation.issue == nil }) else { return false }
        return !Set(batches.map { "\($0.selection.accountIdentity.rawValue)|\($0.selection.sourceIdentity.rawValue)|\($0.selection.listIdentity.rawValue)" }).isEmpty
            && Set(batches.map { "\($0.selection.accountIdentity.rawValue)|\($0.selection.sourceIdentity.rawValue)|\($0.selection.listIdentity.rawValue)" }).count == batches.count
            && scopes.allSatisfy { scope in
                batches.filter { $0.selection == scope.selection }.count == 1
            }
    }

    private static func readEnvelope(store: any TaskSourceLocalAuthorityStore, key: SymmetricKey) throws -> TaskSourceStoredEnvelope? {
        guard let data = try store.read() else { return nil }
        let envelope = try JSONDecoder().decode(TaskSourceStoredEnvelope.self, from: data)
        let unsigned = TaskSourceStoredUnsignedEnvelope(schema: envelope.schema, generation: envelope.generation, issuedAt: envelope.issuedAt, expiresAt: envelope.expiresAt, batches: envelope.batches)
        guard let encoded = try? encoded(unsigned), authenticate(encoded, key: key) == envelope.mac else { throw TaskSourceLocalAuthorityError.authenticationFailed }
        return envelope
    }

    private static func encoded<T: Encodable>(_ value: T) throws -> Data { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return try encoder.encode(value) }
    private static func authenticate(_ data: Data, key: SymmetricKey) -> Data? { Data(HMAC<SHA256>.authenticationCode(for: data, using: key)) }

#if DEBUG
    static func resetForFixture() { lock.lock(); defer { lock.unlock() }; keyStore = nil; store = nil; cached = nil }
#endif
}

/// Concrete iOS implementation. The key is a device-only Keychain item: it
/// never syncs, never appears in the receipt file, and is unavailable before
/// first device unlock. The receipt file is local Application Support data.
final class TaskSourceDeviceKeyStore: TaskSourcePersistenceKeyStore, @unchecked Sendable {
    static let shared = TaskSourceDeviceKeyStore()

    func loadOrCreateKey(named: String) -> SymmetricKey? {
        if let existing = read(account: named) { return SymmetricKey(data: existing) }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let data = Data(bytes)
        let attributes: [CFString: Any] = [
            kSecClass: kSecClassGenericPassword,
            kSecAttrService: "Minder.TrustedDay.TaskSource",
            kSecAttrAccount: named,
            kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
            kSecAttrSynchronizable: kCFBooleanFalse as Any,
            kSecValueData: data,
        ]
        let status = SecItemAdd(attributes as CFDictionary, nil)
        if status == errSecSuccess { return SymmetricKey(data: data) }
        return read(account: named).map(SymmetricKey.init(data:))
    }

    func highestAcceptedGeneration(named: String) -> Int? {
        guard let data = read(account: "\(named).generation"),
              let value = String(data: data, encoding: .utf8), let generation = Int(value), generation >= 0 else { return nil }
        return generation
    }

    func recordHighestAcceptedGeneration(_ generation: Int, named: String) -> Bool {
        guard generation >= 0 else { return false }
        let account = "\(named).generation"
        let data = Data(String(generation).utf8)
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "Minder.TrustedDay.TaskSource", kSecAttrAccount: account, kSecAttrSynchronizable: kCFBooleanFalse as Any]
        let update: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        if let current = highestAcceptedGeneration(named: named), current > generation { return false }
        let updated = SecItemUpdate(query as CFDictionary, update as CFDictionary)
        if updated == errSecSuccess { return highestAcceptedGeneration(named: named) == generation }
        if updated != errSecItemNotFound { return false }
        var create = query
        create[kSecValueData] = data
        create[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(create as CFDictionary, nil) == errSecSuccess && highestAcceptedGeneration(named: named) == generation
    }

    private func read(account: String) -> Data? {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: "Minder.TrustedDay.TaskSource", kSecAttrAccount: account, kSecAttrSynchronizable: kCFBooleanFalse as Any, kSecReturnData: kCFBooleanTrue as Any, kSecMatchLimit: kSecMatchLimitOne]
        var value: CFTypeRef?
        return SecItemCopyMatching(query as CFDictionary, &value) == errSecSuccess ? value as? Data : nil
    }
}

struct TaskSourceApplicationSupportStore: TaskSourceLocalAuthorityStore {
    private let url: URL

    init(fileManager: FileManager = .default) throws {
        let root = try fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let bundle = Bundle.main.bundleIdentifier ?? "Minder"
        let directory = root.appendingPathComponent(bundle, isDirectory: true).appendingPathComponent("TrustedDay", isDirectory: true)
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication])
        url = directory.appendingPathComponent("task-source-authority-v1.json", isDirectory: false)
    }

    func read() throws -> Data? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        return try Data(contentsOf: url, options: .mappedIfSafe)
    }

    func replaceAtomically(_ data: Data) throws {
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication], ofItemAtPath: url.path)
    }

    func remove() throws {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        try FileManager.default.removeItem(at: url)
    }
}

enum TaskSourceLocalAuthorityBootstrap {
    @discardableResult
    static func installIfNeeded(now: Date = .now) -> Bool {
        guard let store = try? TaskSourceApplicationSupportStore() else { return false }
        return TaskSourceLocalAuthority.install(keyStore: TaskSourceDeviceKeyStore.shared, store: store, now: now)
    }
}

private extension TaskSourceStoredBatch {
    init(_ batch: TaskSourceReadBatch) {
        scopeID = batch.selection.configuredScope.id.rawValue; adapterKind = batch.selection.configuredScope.adapterKind.rawValue; exactSource = batch.selection.configuredScope.exactSourceIdentity.rawValue; displayName = batch.selection.configuredScope.displayName; account = batch.selection.accountIdentity.rawValue; list = batch.selection.listIdentity.rawValue; source = batch.selection.sourceIdentity.rawValue
        disclosure = batch.selection.permissionDisclosure == .remindersSystemGrantMayPermitReadAndWrite ? "reminders" : "provider"
        observedAt = batch.observedAt; items = batch.items.map(TaskSourceStoredItem.init)
    }
    func batch() throws -> TaskSourceReadBatch {
        guard let adapter = SourceAdapterKind(rawValue: adapterKind) else { throw TaskSourceLocalAuthorityError.malformed }
        let selection = TaskSourceSelection(configuredScope: .init(id: .init(rawValue: scopeID), adapterKind: adapter, exactSourceIdentity: .init(rawValue: exactSource), displayName: displayName, contractVersion: .current), accountIdentity: .init(rawValue: account), listIdentity: .init(rawValue: list), sourceIdentity: .init(rawValue: source), permissionDisclosure: disclosure == "reminders" ? .remindersSystemGrantMayPermitReadAndWrite : .providerDeclaredScope)
        let mapped = try items.map { try $0.item(selection: selection) }
        return .init(selection: selection, adapterObservation: .init(permission: .authorized, refresh: .current, issue: nil), observedAt: observedAt, items: mapped)
    }
}

private extension TaskSourceStoredItem {
    init(_ item: TaskSourceItem) {
        record = item.identity.recordIdentity.rawValue; occurrence = item.identity.occurrenceIdentity.rawValue; version = item.identity.sourceVersion; kind = item.identity.recordKind.rawValue; role = item.role.rawValue; title = item.displayTitle; fingerprint = item.contentFingerprint; status = item.providerStatus.opaqueValue; dueAt = item.temporalFacts.dueAt; scheduledStart = item.temporalFacts.scheduledBlock?.start; scheduledEnd = item.temporalFacts.scheduledBlock?.end; meetingStart = item.temporalFacts.meetingStart
        if case let .completed(at) = item.completion { completedAt = at } else { completedAt = nil }
        assigneeID = item.assignee?.opaqueIdentity; assigneeLabel = item.assignee?.displayLabel; reasons = item.appearanceReasons.map(\.rawValue).sorted(); evidenceID = item.provenance.evidenceID.rawValue; evidenceObservedAt = item.provenance.observedAt
    }
    func item(selection: TaskSourceSelection) throws -> TaskSourceItem {
        guard let recordKind = SourceRecordKind(rawValue: kind), let recordRole = TaskSourceRecordRole(rawValue: role), let reasonSet = Optional(Set(reasons.compactMap(TaskSourceAppearanceReason.init(rawValue:)))) , reasonSet.count == reasons.count else { throw TaskSourceLocalAuthorityError.malformed }
        let identity = TaskSourceItemIdentity(selection: selection, recordIdentity: .init(rawValue: record), occurrenceIdentity: .init(rawValue: occurrence), sourceVersion: version, recordKind: recordKind)
        let completion: TaskCompletionState = completedAt.map(TaskCompletionState.completed) ?? .open
        let block: TaskScheduledBlock?
        if let scheduledStart, let scheduledEnd {
            block = .init(start: scheduledStart, end: scheduledEnd)
        } else {
            block = nil
        }
        let assignee: TaskSourceAssignee?
        if let assigneeID, let assigneeLabel {
            assignee = .init(opaqueIdentity: assigneeID, displayLabel: assigneeLabel)
        } else {
            assignee = nil
        }
        return .init(identity: identity, role: recordRole, displayTitle: title, contentFingerprint: fingerprint, temporalFacts: .init(dueAt: dueAt, scheduledBlock: block, meetingStart: meetingStart), completion: completion, assignee: assignee, providerStatus: .init(opaqueValue: status, observedAt: evidenceObservedAt), appearanceReasons: reasonSet, provenance: .init(configuredScopeID: selection.configuredScope.id, sourceIdentity: selection.sourceIdentity, evidenceID: .init(rawValue: evidenceID), observedAt: evidenceObservedAt, sourceVersion: version))
    }
}
