import CloudKit
import Combine
import CryptoKit
import Foundation
import Security

/// The production record envelope contains only Minder's already-approved
/// private fields. Calendar, task-provider, and shared-household source data
/// never enter this transport.
nonisolated struct PersonalSyncCloudRecord: Codable, Equatable, Sendable {
    static let recordType = "MinderPrivateSyncEnvelope"
    static let schemaVersion = 1

    let operationID: PersonalSyncOperationID
    let scopeID: PersonalSyncScopeID
    let originDeviceID: PersonalSyncDeviceID
    let envelope: PersonalSyncEnvelope

    var recordName: String {
        // A deterministic opaque identifier gives CloudKit idempotency without
        // exposing a source title, calendar identifier, or account address.
        let material = "v\(Self.schemaVersion)|\(scopeID.opaqueValue)|\(originDeviceID.opaqueValue)|\(operationID.opaqueValue)"
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

nonisolated enum PersonalSyncCloudFailure: Error, Equatable, Sendable {
    case notConfigured
    case accountUnavailable
    case accountChanged
    case offline
    case rateLimited(retryAfter: TimeInterval?)
    case quotaExceeded
    case permissionDenied
    case zoneMissing
    case tokenExpired
    case schemaMismatch
    case partialFailure
    case corruptState
    case conflict
}

nonisolated enum PersonalSyncCloudReadiness: Equatable, Sendable {
    case notConfigured
    case off
    case checking
    case offline
    case syncing
    case upToDate
    case accountChanged
    case error(PersonalSyncCloudFailure)

    var label: String {
        switch self {
        case .notConfigured: "Not configured in this build"
        case .off: "Off"
        case .checking: "Checking iCloud"
        case .offline: "Offline — changes stay on this iPhone"
        case .syncing: "Syncing private Minder data"
        case .upToDate: "Up to date"
        case .accountChanged: "iCloud account changed"
        case .error: "Needs attention"
        }
    }

    var detail: String {
        switch self {
        case .notConfigured: "This build has no approved iCloud container. Minder is staying local on this iPhone."
        case .off: "Minder is local-only. Turning this on never changes Calendar events."
        case .checking: "Minder is checking whether private iCloud sync is available."
        case .offline: "Minder saved your changes locally and will retry only when you ask or iCloud becomes available."
        case .syncing: "Minder is exchanging only its approved private records with your iCloud account."
        case .upToDate: "Minder received a private iCloud receipt for the latest sync."
        case .accountChanged: "Minder stopped sync so one iCloud account cannot load another account’s data."
        case .error(let failure): "Minder kept your data local. \(failure.recoveryText)"
        }
    }
}

private extension PersonalSyncCloudFailure {
    var recoveryText: String {
        switch self {
        case .notConfigured: "This build is not configured for iCloud sync."
        case .accountUnavailable: "Sign in to iCloud, then try again."
        case .accountChanged: "Review the new iCloud account before enabling sync."
        case .offline: "Reconnect, then try again."
        case .rateLimited: "iCloud asked Minder to wait before trying again."
        case .quotaExceeded: "Your iCloud storage needs attention."
        case .permissionDenied: "Allow iCloud for Minder in Settings, then try again."
        case .zoneMissing: "Minder needs your confirmation before recreating its private sync area."
        case .tokenExpired: "Minder needs a full private refresh before it can say it is current."
        case .schemaMismatch: "This version cannot safely read the private sync data."
        case .partialFailure: "Some private changes were not confirmed; Minder will not call them synced."
        case .corruptState: "Local sync state needs recovery."
        case .conflict: "Minder found conflicting changes and kept the existing local version for review."
        }
    }
}

nonisolated protocol PersonalSyncCloudTransport: Sendable {
    func accountStatus() async throws -> CKAccountStatus
    func accountRecordName() async throws -> String
    func ensureZoneAndSubscription(allowCreate: Bool) async throws
    func upload(_ records: [PersonalSyncCloudRecord]) async throws
    func fetch(after token: Data?) async throws -> PersonalSyncCloudFetch
    func deleteCloudCopy() async throws
    func fetchMembershipLedger() async throws -> PersonalSyncMembershipLedger?
    /// Appends are compare-and-save operations. Implementations must preserve
    /// every existing ledger entry when a concurrent device writes.
    func saveMembershipLedger(_ ledger: PersonalSyncMembershipLedger) async throws
}

nonisolated struct PersonalSyncCloudFetch: Sendable {
    let records: [PersonalSyncCloudRecord]
    let deletedRecordNames: [String]
    let token: Data?
}

/// This is the only runtime that talks to CloudKit. It deliberately uses one
/// custom zone in `privateCloudDatabase`; no public or shared database APIs are
/// exposed. CKSyncEngine is Apple's iOS 17+ canonical scheduler, but we retain
/// a narrow operation boundary here because the existing durable queue already
/// owns deterministic conflict reconciliation and must observe each receipt.
/// The coordinator triggers this bounded adapter on lifecycle/push events; it
/// never polls continuously.
actor PersonalSyncCloudKitTransport: PersonalSyncCloudTransport {
    nonisolated static let zoneName = "minder-private-sync-v1"
    nonisolated static let subscriptionID = "minder-private-sync-v1"

    private let container: CKContainer
    private let database: CKDatabase
    private let zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: CKCurrentUserDefaultName)

    init(containerIdentifier: String) {
        // This initializer is unavailable to an unconfigured build. The owner
        // proves an entitlement-specific signed configuration before calling it.
        container = CKContainer(identifier: containerIdentifier)
        database = container.privateCloudDatabase
    }

    func accountStatus() async throws -> CKAccountStatus { try await container.accountStatus() }
    func accountRecordName() async throws -> String { try await container.userRecordID().recordName }

    func ensureZoneAndSubscription(allowCreate: Bool) async throws {
        guard allowCreate else { throw PersonalSyncCloudFailure.zoneMissing }
        let zone = CKRecordZone(zoneID: zoneID)
        _ = try await database.modifyRecordZones(saving: [zone], deleting: [])
        let subscription = CKRecordZoneSubscription(zoneID: zoneID, subscriptionID: Self.subscriptionID)
        let info = CKSubscription.NotificationInfo(); info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        _ = try await database.modifySubscriptions(saving: [subscription], deleting: [])
    }

    func upload(_ records: [PersonalSyncCloudRecord]) async throws {
        let ckRecords = try records.map(makeRecord)
        guard !ckRecords.isEmpty else { return }
        _ = try await database.modifyRecords(saving: ckRecords, deleting: [], savePolicy: .changedKeys, atomically: false)
    }

    func fetch(after token: Data?) async throws -> PersonalSyncCloudFetch {
        // The database token and record-zone token are persisted separately in
        // production state. The coordinator intentionally requests a full
        // refetch only after token expiry, rather than guessing from order.
        let options = CKFetchRecordZoneChangesOperation.ZoneConfiguration(previousServerChangeToken: token.flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: $0) })
        let operation = CKFetchRecordZoneChangesOperation(recordZoneIDs: [zoneID], configurationsByRecordZoneID: [zoneID: options])
        return try await withCheckedThrowingContinuation { continuation in
            var decoded: [PersonalSyncCloudRecord] = []
            var deleted: [String] = []
            var nextToken: Data?
            var malformedPayload = false
            operation.recordWasChangedBlock = { _, result in
                if case .success(let record) = result,
                   let data = record["payload"] as? Data,
                   let value = try? JSONDecoder().decode(PersonalSyncCloudRecord.self, from: data) { decoded.append(value) }
                else { malformedPayload = true }
            }
            operation.recordZoneFetchResultBlock = { _, result in
                if case .success(let value) = result {
                    nextToken = try? NSKeyedArchiver.archivedData(withRootObject: value.serverChangeToken, requiringSecureCoding: true)
                }
            }
            operation.recordWithIDWasDeletedBlock = { recordID, _ in deleted.append(recordID.recordName) }
            operation.fetchRecordZoneChangesResultBlock = { result in
                switch result { case .success where malformedPayload: continuation.resume(throwing: PersonalSyncCloudFailure.schemaMismatch); case .success: continuation.resume(returning: .init(records: decoded, deletedRecordNames: deleted, token: nextToken)); case .failure(let error): continuation.resume(throwing: error) }
            }
            self.database.add(operation)
        }
    }

    func deleteCloudCopy() async throws {
        try await database.deleteRecordZone(withID: zoneID)
    }

    func fetchMembershipLedger() async throws -> PersonalSyncMembershipLedger? {
        let id = CKRecord.ID(recordName: "membership-v1", zoneID: zoneID)
        do {
            let record = try await database.record(for: id)
            guard let data = record["payload"] as? Data else { throw PersonalSyncCloudFailure.schemaMismatch }
            return try JSONDecoder().decode(PersonalSyncMembershipLedger.self, from: data)
        } catch let error as CKError where error.code == .unknownItem { return nil }
    }

    func saveMembershipLedger(_ ledger: PersonalSyncMembershipLedger) async throws {
        // Read-modify-write is required here: two devices may request or
        // approve at once, and a later writer must append rather than replace
        // the immutable admission history. A server-change conflict is retried
        // from the latest ledger; duplicate operation IDs stay idempotent.
        let id = CKRecord.ID(recordName: "membership-v1", zoneID: zoneID)
        for _ in 0..<3 {
            var record: CKRecord
            var merged = ledger
            do {
                record = try await database.record(for: id)
                guard let data = record["payload"] as? Data,
                      let existing = try? JSONDecoder().decode(PersonalSyncMembershipLedger.self, from: data),
                      existing.scopeID == ledger.scopeID, existing.accountFingerprint == ledger.accountFingerprint else { throw PersonalSyncCloudFailure.schemaMismatch }
                guard let joined = PersonalSyncMembershipLedger.merging(existing, ledger) else { throw PersonalSyncCloudFailure.conflict }
                merged = joined
            } catch let error as CKError where error.code == .unknownItem {
                record = CKRecord(recordType: "MinderPrivateSyncMembership", recordID: id)
            }
            record["payload"] = try JSONEncoder().encode(merged) as NSData
            do {
                _ = try await database.modifyRecords(saving: [record], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
                return
            } catch let error as CKError where error.code == .serverRecordChanged { continue }
        }
        throw PersonalSyncCloudFailure.conflict
    }

    private func makeRecord(_ value: PersonalSyncCloudRecord) throws -> CKRecord {
        let record = CKRecord(recordType: PersonalSyncCloudRecord.recordType, recordID: .init(recordName: value.recordName, zoneID: zoneID))
        record["schema"] = PersonalSyncCloudRecord.schemaVersion as NSNumber
        record["payload"] = try JSONEncoder().encode(value) as NSData
        return record
    }
}

/// Device identity is a random opaque value held in an accessibility-bound
/// Keychain item. It is not an iCloud account identifier and never leaves the
/// device except inside a Minder private sync envelope.
nonisolated final class PersonalSyncDeviceIdentityStore: @unchecked Sendable {
    private let service = "com.ninochavez.Minder.personal-sync"
    private let account = "device-id-v1"
    func loadOrCreate() -> PersonalSyncDeviceID? {
        let query: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account, kSecReturnData: true]
        var result: CFTypeRef?
        if SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
           let data = result as? Data, let value = String(data: data, encoding: .utf8), !value.isEmpty { return .init(opaqueValue: value) }
        let value = UUID().uuidString.lowercased()
        let add: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: account, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly, kSecValueData: Data(value.utf8)]
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess ? .init(opaqueValue: value) : nil
    }
}

nonisolated struct PersonalSyncBuildConfiguration: Equatable, Sendable {
    let containerIdentifier: String?
    static func current(bundle: Bundle = .main) -> Self {
        let value = bundle.object(forInfoDictionaryKey: "MinderCloudKitContainerIdentifier") as? String
        let candidate = value?.trimmingCharacters(in: .whitespacesAndNewlines)
        // Info.plist is display metadata, not authority. The signed task
        // entitlement is the only runtime proof that may enable CloudKit.
        #if os(macOS)
        let entitled = (SecTaskCreateFromSelf(nil)).flatMap {
            SecTaskCopyValueForEntitlement($0, "com.apple.developer.icloud-container-identifiers" as CFString, nil) as? [String]
        } ?? []
        #else
        // iOS does not expose SecTask entitlement inspection to an app. Do not
        // substitute Info.plist metadata: without an entitlement-attested
        // runtime source this build stays local-only.
        let entitled: [String] = []
        #endif
        return .init(containerIdentifier: candidate.flatMap { entitled.contains($0) ? $0 : nil })
    }
    var isConfigured: Bool { containerIdentifier != nil }
}

/// Actor serializes user-visible lifecycle work. A server receipt is required
/// before it changes `syncing` to `upToDate`.
actor PersonalSyncCoordinator {
    private let queue: PersonalSyncLocalQueue
    private let transport: any PersonalSyncCloudTransport
    private let configuration: PersonalSyncBuildConfiguration
    private let cloudStateStore: PersonalSyncAuthenticatedCloudStateStore?
    private let deviceID: PersonalSyncDeviceID
    private(set) var readiness: PersonalSyncCloudReadiness = .off
    private var enabled = false
    private var zoneCreationApproved = false
    private var boundAccountFingerprint: String?
    private var firstDeviceBootstrapApproved = false

    init(queue: PersonalSyncLocalQueue, transport: any PersonalSyncCloudTransport, configuration: PersonalSyncBuildConfiguration, cloudStateStore: PersonalSyncAuthenticatedCloudStateStore? = nil, deviceID: PersonalSyncDeviceID) {
        self.queue = queue; self.transport = transport; self.configuration = configuration; self.cloudStateStore = cloudStateStore; self.deviceID = deviceID
    }

    func setEnabled(_ enabled: Bool) { self.enabled = enabled; readiness = enabled ? .checking : .off }
    func approveZoneRecreation() { zoneCreationApproved = true }
    func approveFirstDeviceBootstrap() { firstDeviceBootstrapApproved = true }
    func retry(now: Date = .now) async { await sync(now: now, fullRefetch: false) }
    private func sync(now: Date, fullRefetch: Bool) async {
        guard enabled else { readiness = .off; return }
        guard configuration.isConfigured else { readiness = .notConfigured; return }
        readiness = .checking
        do {
            guard try await transport.accountStatus() == .available else { readiness = .error(.accountUnavailable); return }
            let account = Self.accountFingerprint(try await transport.accountRecordName())
            if let boundAccountFingerprint, boundAccountFingerprint != account {
                // CloudKit can change without a relaunch. Stop before any fetch
                // so one account's private records cannot cross-load locally.
                readiness = .accountChanged
                return
            }
            boundAccountFingerprint = account
            try await transport.ensureZoneAndSubscription(allowCreate: zoneCreationApproved)
            let device = deviceID
            var ledger = try await transport.fetchMembershipLedger()
            if ledger == nil {
                // Only an explicit enable on an account-private empty ledger
                // may bootstrap the first device. No later device can mint a
                // self-approval because a non-empty ledger has active members.
                guard firstDeviceBootstrapApproved else { readiness = .error(.permissionDenied); return }
                ledger = .init(scopeID: queue.state.scopeID, accountFingerprint: account, entries: [
                    .init(kind: .approve, device: device, actor: device, operationID: .init(opaqueValue: UUID().uuidString), parentOperationID: nil)
                ])
                try await transport.saveMembershipLedger(ledger!)
            }
            guard var ledger, ledger.scopeID == queue.state.scopeID, ledger.accountFingerprint == account else { readiness = .error(.permissionDenied); return }
            let activeDevices = ledger.activeDevices()
            guard !activeDevices.isEmpty else { readiness = .error(.permissionDenied); return }
            if !activeDevices.contains(device) {
                // Device B can request entry but cannot approve itself. Its
                // current local queue remains local until A approves.
                // A revoked device ID cannot silently start a new admission
                // chain. Re-enrollment requires an explicit new device ID.
                guard !ledger.isRevoked(device) else { readiness = .error(.permissionDenied); return }
                if !ledger.hasPendingRequest(device) {
                    ledger.entries.append(.init(kind: .request, device: device, actor: device, operationID: .init(opaqueValue: UUID().uuidString), parentOperationID: nil))
                    try await transport.saveMembershipLedger(ledger)
                }
                readiness = .error(.permissionDenied)
                return
            }
            guard queue.replaceActiveDevices(activeDevices) == .applied else { readiness = .error(.corruptState); return }
            readiness = .syncing
            let pending = queue.pending.map { PersonalSyncCloudRecord(operationID: $0.operationID, scopeID: $0.scopeID, originDeviceID: $0.originDeviceID, envelope: $0) }
            try await transport.upload(pending)
            let restored = cloudStateStore?.load(expectedAccountFingerprint: account)
            guard restored == nil || (restored?.scopeID == queue.state.scopeID && restored?.activeDevices == activeDevices) else { readiness = .error(.corruptState); return }
            let remote = try await transport.fetch(after: fullRefetch ? nil : restored?.zoneChangeToken)
            // A CloudKit deletion has no private payload. It is never ignored:
            // without an exact locally-owned tombstone mapping we fail closed.
            guard remote.deletedRecordNames.isEmpty else { readiness = .error(.partialFailure); return }
            for cloud in remote.records {
                guard cloud.scopeID == queue.state.scopeID, cloud.envelope.schemaVersion == PersonalSyncEnvelope.schemaVersion else { readiness = .error(.permissionDenied); return }
                // A locally recorded revocation fences this device's historical
                // envelopes as well as anything it tries to upload later. They
                // are never applied after the owner has revoked the device.
                guard !queue.state.removedDevices.contains(cloud.originDeviceID) else { continue }
                guard activeDevices.contains(cloud.originDeviceID) else { readiness = .error(.permissionDenied); return }
                let result = queue.enqueue(cloud.envelope, online: true, now: now)
                guard result == .applied || result == .replay else { readiness = .error(.conflict); return }
            }
            _ = queue.drain(online: true, now: now)
            guard cloudStateStore?.save(accountFingerprint: account, scopeID: queue.state.scopeID, activeDevices: activeDevices, zoneChangeToken: remote.token, databaseChangeToken: nil) ?? true else { readiness = .error(.corruptState); return }
            readiness = .upToDate
        } catch let failure as PersonalSyncCloudFailure { readiness = .error(failure) }
        catch let error as CKError where error.code == .changeTokenExpired && !fullRefetch {
            // A token is opaque. Clear only this zone token and make exactly
            // one nil-token full fetch; a second expiry remains visible.
            if let account = boundAccountFingerprint { _ = cloudStateStore?.clearZoneToken(expectedAccountFingerprint: account) }
            await sync(now: now, fullRefetch: true)
        }
        catch let error as CKError { readiness = .error(Self.map(error)) }
        catch { readiness = .error(.partialFailure) }
    }
    func disable() { enabled = false; readiness = .off }
    func handleAccountChange() { boundAccountFingerprint = nil; enabled = false; readiness = .accountChanged }
    func deleteCloudCopyAfterConfirmation(clearLocal: Bool) async {
        guard enabled, configuration.isConfigured else { readiness = .notConfigured; return }
        do {
            try await transport.deleteCloudCopy()
            if clearLocal { guard queue.clearScopedLocalState() == .applied else { readiness = .error(.corruptState); return } }
            enabled = false; readiness = .off
        } catch { readiness = .error(.partialFailure) }
    }
    func removeLocalCopyAfterConfirmation() { enabled = false; readiness = queue.clearScopedLocalState() == .applied ? .off : .error(.corruptState) }
    /// Explicit account-switch choice: retain only local Minder-owned records,
    /// clear every old account token/queue, then require a new empty-ledger
    /// bootstrap or an approval from an active device on the new account.
    func rebindToCurrentAccountKeepingLocalData() async {
        guard configuration.isConfigured else { readiness = .notConfigured; return }
        do {
            guard try await transport.accountStatus() == .available else { readiness = .error(.accountUnavailable); return }
            let account = Self.accountFingerprint(try await transport.accountRecordName())
            let scope = PersonalSyncScopeID(opaqueValue: "account-" + String(account.prefix(24)))
            guard queue.rebindForAccountChange(to: scope) == .applied else { readiness = .error(.corruptState); return }
            boundAccountFingerprint = account; enabled = false; firstDeviceBootstrapApproved = false; readiness = .off
        } catch { readiness = .error(.partialFailure) }
    }
    func approvePendingDevice(_ joiningDevice: PersonalSyncDeviceID) async {
        let actor = deviceID
        guard enabled, let account = boundAccountFingerprint, var ledger = try? await transport.fetchMembershipLedger(), ledger.accountFingerprint == account,
              ledger.activeDevices().contains(actor), ledger.hasPendingRequest(joiningDevice), actor != joiningDevice else { readiness = .error(.permissionDenied); return }
        guard let request = ledger.pendingRequest(for: joiningDevice) else { readiness = .error(.permissionDenied); return }
        ledger.entries.append(.init(kind: .approve, device: joiningDevice, actor: actor, operationID: .init(opaqueValue: UUID().uuidString), parentOperationID: request.operationID))
        do {
            try await transport.saveMembershipLedger(ledger)
            await sync(now: .now, fullRefetch: false)
        } catch let failure as PersonalSyncCloudFailure {
            readiness = .error(failure)
        } catch {
            readiness = .error(.partialFailure)
        }
    }
    func revokeDevice(_ device: PersonalSyncDeviceID) async {
        let actor = deviceID
        guard enabled, let account = boundAccountFingerprint, var ledger = try? await transport.fetchMembershipLedger(), ledger.accountFingerprint == account,
              ledger.activeDevices().contains(actor), ledger.activeDevices().contains(device), actor != device else { readiness = .error(.permissionDenied); return }
        guard let admission = ledger.activeAdmission(for: device) else { readiness = .error(.permissionDenied); return }
        ledger.entries.append(.init(kind: .revoke, device: device, actor: actor, operationID: .init(opaqueValue: UUID().uuidString), parentOperationID: admission.operationID))
        do {
            try await transport.saveMembershipLedger(ledger)
            queue.removeDevice(device)
            await sync(now: .now, fullRefetch: false)
        } catch { readiness = .error(.partialFailure) }
    }
    func rejectPendingDevice(_ joiningDevice: PersonalSyncDeviceID) async {
        let actor = deviceID
        guard enabled, let account = boundAccountFingerprint, var ledger = try? await transport.fetchMembershipLedger(), ledger.accountFingerprint == account,
              ledger.activeDevices().contains(actor), actor != joiningDevice, let request = ledger.pendingRequest(for: joiningDevice) else { readiness = .error(.permissionDenied); return }
        ledger.entries.append(.init(kind: .reject, device: joiningDevice, actor: actor, operationID: .init(opaqueValue: UUID().uuidString), parentOperationID: request.operationID))
        do { try await transport.saveMembershipLedger(ledger); readiness = .upToDate } catch { readiness = .error(.partialFailure) }
    }
    func membershipSnapshot() async -> PersonalSyncMembershipSnapshot {
        guard let ledger = try? await transport.fetchMembershipLedger(), !ledger.activeDevices().isEmpty else { return .init() }
        return .init(activeDeviceIDs: ledger.activeDevices().map(\.opaqueValue).sorted(), pendingDeviceIDs: ledger.entries.compactMap { $0.kind == .request && ledger.hasPendingRequest($0.device) ? $0.device.opaqueValue : nil }.sorted(), currentDeviceID: deviceID.opaqueValue)
    }
    private static func map(_ error: CKError) -> PersonalSyncCloudFailure {
        switch error.code {
        case .networkUnavailable, .networkFailure: .offline
        case .requestRateLimited, .serviceUnavailable, .zoneBusy: .rateLimited(retryAfter: error.retryAfterSeconds)
        case .quotaExceeded: .quotaExceeded
        case .notAuthenticated, .permissionFailure: .permissionDenied
        case .changeTokenExpired: .tokenExpired
        case .zoneNotFound: .zoneMissing
        case .serverRecordChanged: .conflict
        case .partialFailure: .partialFailure
        default: .partialFailure
        }
    }
    private static func accountFingerprint(_ recordName: String) -> String {
        SHA256.hash(data: Data(recordName.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

/// Seals account and change-token state with a device-only key. The key is
/// never serialized or synced; a copied/tampered file therefore fails closed.
nonisolated struct PersonalSyncAuthenticatedCloudState: Codable, Equatable, Sendable {
    let version: Int
    let accountFingerprint: String
    let scopeID: PersonalSyncScopeID
    let activeDevices: Set<PersonalSyncDeviceID>
    let zoneName: String
    let subscriptionID: String
    let zoneChangeToken: Data?
    let databaseChangeToken: Data?
    let mac: Data
}

/// The coordinator is this store's sole owner after construction, so its
/// Keychain-backed disk read/write sequence cannot race UI or CloudKit work.
nonisolated final class PersonalSyncAuthenticatedCloudStateStore: @unchecked Sendable {
    private let url: URL
    private let keyStore: PersonalSyncDeviceIdentityStore
    init(url: URL, keyStore: PersonalSyncDeviceIdentityStore = .init()) { self.url = url; self.keyStore = keyStore }
    func save(accountFingerprint: String, scopeID: PersonalSyncScopeID, activeDevices: Set<PersonalSyncDeviceID>, zoneChangeToken: Data?, databaseChangeToken: Data?) -> Bool {
        guard let identity = keyStore.loadOrCreate() else { return false }
        let zone = zoneChangeToken?.base64EncodedString() ?? ""
        let database = databaseChangeToken?.base64EncodedString() ?? ""
        let members = activeDevices.map(\.opaqueValue).sorted().joined(separator: ",")
        let unsigned = ["v=1", "account=\(accountFingerprint)", "scope=\(scopeID.opaqueValue)", "devices=\(members)", "zone=\(zone)", "database=\(database)"].joined(separator: "|")
        let key = SymmetricKey(data: SHA256.hash(data: Data(identity.opaqueValue.utf8)))
        let mac = Data(HMAC<SHA256>.authenticationCode(for: Data(unsigned.utf8), using: key))
        guard let data = try? JSONEncoder().encode(PersonalSyncAuthenticatedCloudState(version: 1, accountFingerprint: accountFingerprint, scopeID: scopeID, activeDevices: activeDevices, zoneName: PersonalSyncCloudKitTransport.zoneName, subscriptionID: PersonalSyncCloudKitTransport.subscriptionID, zoneChangeToken: zoneChangeToken, databaseChangeToken: databaseChangeToken, mac: mac)) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
    func load(expectedAccountFingerprint: String) -> PersonalSyncAuthenticatedCloudState? {
        guard let identity = keyStore.loadOrCreate(), let data = try? Data(contentsOf: url), let state = try? JSONDecoder().decode(PersonalSyncAuthenticatedCloudState.self, from: data), state.version == 1, state.accountFingerprint == expectedAccountFingerprint else { return nil }
        let zone = state.zoneChangeToken?.base64EncodedString() ?? ""
        let database = state.databaseChangeToken?.base64EncodedString() ?? ""
        guard state.zoneName == PersonalSyncCloudKitTransport.zoneName, state.subscriptionID == PersonalSyncCloudKitTransport.subscriptionID else { return nil }
        let members = state.activeDevices.map(\.opaqueValue).sorted().joined(separator: ",")
        let unsigned = ["v=1", "account=\(state.accountFingerprint)", "scope=\(state.scopeID.opaqueValue)", "devices=\(members)", "zone=\(zone)", "database=\(database)"].joined(separator: "|")
        let key = SymmetricKey(data: SHA256.hash(data: Data(identity.opaqueValue.utf8)))
        let expected = Data(HMAC<SHA256>.authenticationCode(for: Data(unsigned.utf8), using: key))
        return expected == state.mac ? state : nil
    }
    func clearZoneToken(expectedAccountFingerprint: String) -> Bool {
        guard let state = load(expectedAccountFingerprint: expectedAccountFingerprint) else { return false }
        return save(accountFingerprint: state.accountFingerprint, scopeID: state.scopeID, activeDevices: state.activeDevices, zoneChangeToken: nil, databaseChangeToken: state.databaseChangeToken)
    }
}

/// Lifecycle bridge intentionally has no timer. App activation, a silent
/// CloudKit subscription notification, or an explicit Retry is the only way
/// to start bounded work; deinit/cancel stops a queued run.
final class PersonalSyncLifecycleDriver {
    private var task: Task<Void, Never>?
    private var accountObserver: NSObjectProtocol?
    init(coordinator: PersonalSyncCoordinator, notificationCenter: NotificationCenter = .default) {
        accountObserver = notificationCenter.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { _ in
            Task { await coordinator.handleAccountChange() }
        }
    }
    func applicationBecameActive(coordinator: PersonalSyncCoordinator) { schedule(coordinator: coordinator) }
    func receivedCloudKitNotification(coordinator: PersonalSyncCoordinator) { schedule(coordinator: coordinator) }
    func cancel() { task?.cancel(); task = nil }
    deinit { cancel(); if let accountObserver { NotificationCenter.default.removeObserver(accountObserver) } }
    private func schedule(coordinator: PersonalSyncCoordinator) {
        guard task == nil else { return }
        task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await coordinator.retry()
            self?.task = nil
        }
    }
}

@MainActor
final class PersonalSyncSettingsModel: ObservableObject {
    @Published fileprivate(set) var readiness: PersonalSyncCloudReadiness
    @Published fileprivate(set) var enabled: Bool
    @Published fileprivate(set) var membership = PersonalSyncMembershipSnapshot()
    fileprivate init(configuration: PersonalSyncBuildConfiguration) { enabled = false; readiness = configuration.isConfigured ? .off : .notConfigured }
}

/// Deliberately sanitized: Settings gets opaque device labels only, never an
/// iCloud account name, envelope, source title, or CloudKit record payload.
nonisolated struct PersonalSyncMembershipSnapshot: Equatable, Sendable {
    let activeDeviceIDs: [String]
    let pendingDeviceIDs: [String]
    let currentDeviceID: String?
    init(activeDeviceIDs: [String] = [], pendingDeviceIDs: [String] = [], currentDeviceID: String? = nil) { self.activeDeviceIDs = activeDeviceIDs; self.pendingDeviceIDs = pendingDeviceIDs; self.currentDeviceID = currentDeviceID }
}

/// App-scoped owner. It has the one queue, sealed CloudKit state, lifecycle
/// driver, and observable settings model for this installed app process.
@MainActor
final class PersonalSyncRuntimeOwner: ObservableObject {
    let settings: PersonalSyncSettingsModel
    private let configuration: PersonalSyncBuildConfiguration
    private let coordinator: PersonalSyncCoordinator?
    private var lifecycle: PersonalSyncLifecycleDriver?

    init(configuration: PersonalSyncBuildConfiguration = .current(), fileManager: FileManager = .default) {
        self.configuration = configuration
        settings = PersonalSyncSettingsModel(configuration: configuration)
        guard let container = configuration.containerIdentifier else { coordinator = nil; return }
        let support = (try? fileManager.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true))?.appendingPathComponent("Minder/PersonalSync", isDirectory: true) ?? URL.temporaryDirectory.appending(path: "Minder/PersonalSync")
        try? fileManager.createDirectory(at: support, withIntermediateDirectories: true)
        let identity = PersonalSyncDeviceIdentityStore()
        let device = identity.loadOrCreate() ?? .init(opaqueValue: "unavailable-device")
        let scope = PersonalSyncScopeID(opaqueValue: "local-unbound")
        let queue = PersonalSyncLocalQueue(url: support.appendingPathComponent("queue-v1.json"), initialState: .init(scopeID: scope, activeDevices: [device]))
        let cloudState = PersonalSyncAuthenticatedCloudStateStore(url: support.appendingPathComponent("cloud-state-v1.json"), keyStore: identity)
        let coordinator = PersonalSyncCoordinator(queue: queue, transport: PersonalSyncCloudKitTransport(containerIdentifier: container), configuration: configuration, cloudStateStore: cloudState, deviceID: device)
        self.coordinator = coordinator
        lifecycle = PersonalSyncLifecycleDriver(coordinator: coordinator)
        // The sealed state store is intentionally created here, at the stable
        // Application Support path, not as a per-view temporary artifact.
    }

    func enable() { guard let coordinator else { settings.readiness = .notConfigured; return }; settings.enabled = true; settings.readiness = .checking; Task { await coordinator.setEnabled(true); await coordinator.approveFirstDeviceBootstrap(); await coordinator.retry(); await refresh() } }
    func disable() { settings.enabled = false; settings.readiness = configuration.isConfigured ? .off : .notConfigured; Task { await coordinator?.disable() } }
    func retry() { guard coordinator != nil else { settings.readiness = .notConfigured; return }; settings.readiness = .checking; Task { await coordinator?.retry(); await refresh() } }
    func approveZoneRecreationAndRetry() { Task { await coordinator?.approveZoneRecreation(); await coordinator?.retry(); await refresh() } }
    func deleteCloudCopyAfterConfirmation() { Task { await coordinator?.deleteCloudCopyAfterConfirmation(clearLocal: false); await refresh() } }
    func removeLocalCopyAfterConfirmation() { settings.enabled = false; Task { await coordinator?.removeLocalCopyAfterConfirmation(); await refresh() } }
    func rebindToCurrentAccountKeepingLocalData() { Task { await coordinator?.rebindToCurrentAccountKeepingLocalData(); await refresh() } }
    func approvePendingDevice(_ id: String) { Task { await coordinator?.approvePendingDevice(.init(opaqueValue: id)); await refresh() } }
    func rejectPendingDevice(_ id: String) { Task { await coordinator?.rejectPendingDevice(.init(opaqueValue: id)); await refresh() } }
    func revokeDevice(_ id: String) { Task { await coordinator?.revokeDevice(.init(opaqueValue: id)); await refresh() } }
    func applicationBecameActive() { guard let coordinator else { return }; lifecycle?.applicationBecameActive(coordinator: coordinator); Task { await refresh() } }
    func receivedCloudKitNotification() { guard let coordinator else { return }; lifecycle?.receivedCloudKitNotification(coordinator: coordinator); Task { await refresh() } }
    private func refresh() async { settings.readiness = await coordinator?.readiness ?? .notConfigured; settings.membership = await coordinator?.membershipSnapshot() ?? .init() }
}

@MainActor
final class PersonalSyncPushRouter {
    static let shared = PersonalSyncPushRouter()
    private weak var owner: PersonalSyncRuntimeOwner?
    private let isCloudKitNotification: ([AnyHashable: Any]) -> Bool
    private var testRefresh: (() -> Void)?

    init(
        isCloudKitNotification: @escaping ([AnyHashable: Any]) -> Bool = { CKNotification(fromRemoteNotificationDictionary: $0) != nil },
        testRefresh: (() -> Void)? = nil
    ) {
        self.isCloudKitNotification = isCloudKitNotification
        self.testRefresh = testRefresh
    }

    func install(owner: PersonalSyncRuntimeOwner) { self.owner = owner }
    /// Payload parsing is deliberately capability-free: a matching CloudKit
    /// notification only asks the one owner for a bounded refresh. It never
    /// reads or logs record fields from the push payload.
    func route(userInfo: [AnyHashable: Any]) -> Bool {
        guard isCloudKitNotification(userInfo) else { return false }
        if let testRefresh {
            testRefresh()
            return true
        }
        owner?.receivedCloudKitNotification()
        return owner != nil
    }
}

/// The account-private membership record is an append-only approval ledger.
/// Joining hardware can request admission, but only an already active device
/// can accept it. Revocation wins over all earlier approvals.
nonisolated struct PersonalSyncMembershipLedger: Codable, Equatable, Sendable {
    nonisolated enum EntryKind: String, Codable, Sendable { case request, approve, reject, revoke }
    nonisolated struct Entry: Codable, Equatable, Sendable {
        let kind: EntryKind
        let device: PersonalSyncDeviceID
        let actor: PersonalSyncDeviceID
        let operationID: PersonalSyncOperationID
        /// Causal parent, not upload order. Approval/rejection consumes one
        /// exact request; revocation consumes the admission it supersedes.
        let parentOperationID: PersonalSyncOperationID?
        init(kind: EntryKind, device: PersonalSyncDeviceID, actor: PersonalSyncDeviceID, operationID: PersonalSyncOperationID, parentOperationID: PersonalSyncOperationID? = nil) {
            self.kind = kind; self.device = device; self.actor = actor; self.operationID = operationID; self.parentOperationID = parentOperationID
        }
    }
    let scopeID: PersonalSyncScopeID
    let accountFingerprint: String
    var entries: [Entry]
    /// Returns nil for malformed histories and operation-ID collisions. It is
    /// order-independent: only an explicit causal parent can unlock a child.
    private func resolved() -> (active: Set<PersonalSyncDeviceID>, admissions: [PersonalSyncDeviceID: Entry], requests: [PersonalSyncDeviceID: Entry])? {
        var byID: [PersonalSyncOperationID: Entry] = [:]
        for entry in entries { if let prior = byID[entry.operationID], prior != entry { return nil }; byID[entry.operationID] = entry }
        let bootstrap = byID.values.filter { $0.kind == .approve && $0.parentOperationID == nil && $0.device == $0.actor }
        guard bootstrap.count == 1, let root = bootstrap.first else { return nil }
        var unresolved = Set(byID.keys)
        unresolved.remove(root.operationID)
        var active: Set<PersonalSyncDeviceID> = [root.device]
        var admissions: [PersonalSyncDeviceID: Entry] = [root.device: root]
        var requests: [PersonalSyncDeviceID: Entry] = [:]
        while !unresolved.isEmpty {
            var progressed = false
            for id in unresolved.sorted(by: { $0.opaqueValue < $1.opaqueValue }) {
                guard let entry = byID[id] else { return nil }
                if let parent = entry.parentOperationID, unresolved.contains(parent) { continue }
                switch entry.kind {
                case .request:
                    guard entry.actor == entry.device, entry.parentOperationID == nil, !active.contains(entry.device), requests[entry.device] == nil else { return nil }
                    requests[entry.device] = entry
                case .approve:
                    guard let parent = entry.parentOperationID,
                          let request = byID[parent],
                          request.kind == .request,
                          request.device == entry.device,
                          active.contains(entry.actor),
                          !active.contains(entry.device)
                    else { return nil }
                    active.insert(entry.device)
                    admissions[entry.device] = entry
                    requests.removeValue(forKey: entry.device)
                case .reject:
                    guard let request = byID[entry.parentOperationID ?? .init(opaqueValue: "")], request.kind == .request, request.device == entry.device, active.contains(entry.actor) else { return nil }; requests.removeValue(forKey: entry.device)
                case .revoke:
                    guard let admission = byID[entry.parentOperationID ?? .init(opaqueValue: "")], admission.kind == .approve, admission.device == entry.device, active.contains(entry.actor), active.contains(entry.device) else { return nil }; active.remove(entry.device); admissions.removeValue(forKey: entry.device)
                }
                unresolved.remove(id); progressed = true; break
            }
            if !progressed { return nil }
        }
        return (active, admissions, requests)
    }
    func activeDevices() -> Set<PersonalSyncDeviceID> { resolved()?.active ?? [] }
    func activeAdmission(for device: PersonalSyncDeviceID) -> Entry? { resolved()?.admissions[device] }
    func pendingRequest(for device: PersonalSyncDeviceID) -> Entry? { resolved()?.requests[device] }
    func hasPendingRequest(_ device: PersonalSyncDeviceID) -> Bool { pendingRequest(for: device) != nil }
    /// A revoked hardware identity stays fenced. A future enrollment must use
    /// a freshly generated device identity so an old device cannot re-open its
    /// own admission path after the owner has removed it.
    func isRevoked(_ device: PersonalSyncDeviceID) -> Bool {
        resolved() != nil && entries.contains { $0.kind == .revoke && $0.device == device }
    }
    static func merging(_ lhs: Self, _ rhs: Self) -> Self? {
        guard lhs.scopeID == rhs.scopeID, lhs.accountFingerprint == rhs.accountFingerprint else { return nil }
        var byID: [PersonalSyncOperationID: Entry] = [:]
        for entry in lhs.entries + rhs.entries { if let prior = byID[entry.operationID], prior != entry { return nil }; byID[entry.operationID] = entry }
        let merged = Self(scopeID: lhs.scopeID, accountFingerprint: lhs.accountFingerprint, entries: byID.values.sorted { $0.operationID.opaqueValue < $1.operationID.opaqueValue })
        return merged.resolved() == nil ? nil : merged
    }
}
