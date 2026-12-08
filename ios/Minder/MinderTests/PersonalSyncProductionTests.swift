import CloudKit
import CryptoKit
import Foundation
import Testing
@testable import Minder

struct PersonalSyncProductionTests {
    @Test func unconfiguredBuildCannotClaimSyncOrStartACloudTransport() async {
        let transport = FakeCloudTransport()
        let coordinator = PersonalSyncCoordinator(
            queue: queue(),
            transport: transport,
            configuration: .init(containerIdentifier: nil),
            deviceID: .init(opaqueValue: "phone")
        )
        await coordinator.setEnabled(true)
        await coordinator.retry()
        #expect(await coordinator.readiness == .notConfigured)
        #expect(await transport.calls.isEmpty)
    }

    @Test func firstEnableRequiresAccountThenAReceiptBeforeUpToDate() async {
        let transport = FakeCloudTransport(status: .available)
        let coordinator = PersonalSyncCoordinator(queue: queue(), transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true)
        await coordinator.approveZoneRecreation()
        await coordinator.approveFirstDeviceBootstrap()
        await coordinator.retry()
        #expect(await coordinator.readiness == .upToDate)
        #expect(await transport.calls == [.zone, .upload, .fetch])
    }

    @Test func accountUnavailableAndOfflineStayLocalAndDoNotDrainPendingQueue() async {
        let url = URL.temporaryDirectory.appending(path: "personal-production-\(UUID().uuidString)")
        let queue = PersonalSyncLocalQueue(url: url, initialState: state())
        _ = queue.enqueue(envelope(), online: false, now: .now)
        let transport = FakeCloudTransport(status: .noAccount)
        let coordinator = PersonalSyncCoordinator(queue: queue, transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true)
        await coordinator.retry()
        #expect(await coordinator.readiness == .error(.accountUnavailable))
        #expect(queue.pending.count == 1)
    }

    @Test func zoneDeletionRequiresExplicitRecreationApproval() async {
        let transport = FakeCloudTransport(status: .available)
        let coordinator = PersonalSyncCoordinator(queue: queue(), transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true)
        await coordinator.retry()
        #expect(await coordinator.readiness == .error(.zoneMissing))
        #expect(await transport.calls.isEmpty)
    }

    @Test func deterministicRecordNameDoesNotContainSourceOrAccountContent() {
        let cloud = PersonalSyncCloudRecord(operationID: .init(opaqueValue: "op"), scopeID: .init(opaqueValue: "person"), originDeviceID: .init(opaqueValue: "phone"), envelope: envelope())
        #expect(cloud.recordName.count == 64)
        #expect(!cloud.recordName.contains("person"))
        #expect(PersonalSyncCloudRecord.recordType == "MinderPrivateSyncEnvelope")
    }

    @Test func membershipNeedsExistingApprovalAndRevocationWinsAfterRelaunch() {
        let a = PersonalSyncDeviceID(opaqueValue: "a"), b = PersonalSyncDeviceID(opaqueValue: "b")
        let scope = PersonalSyncScopeID(opaqueValue: "person")
        var ledger = PersonalSyncMembershipLedger(scopeID: scope, accountFingerprint: "account", entries: [
            .init(kind: .approve, device: a, actor: a, operationID: .init(opaqueValue: "bootstrap")),
            .init(kind: .request, device: b, actor: b, operationID: .init(opaqueValue: "request"))
        ])
        #expect(ledger.activeDevices() == [a])
        #expect(ledger.hasPendingRequest(b))
        ledger.entries.append(.init(kind: .approve, device: b, actor: a, operationID: .init(opaqueValue: "accept"), parentOperationID: .init(opaqueValue: "request")))
        #expect(ledger.activeDevices() == [a, b])
        ledger.entries.append(.init(kind: .revoke, device: b, actor: a, operationID: .init(opaqueValue: "revoke"), parentOperationID: .init(opaqueValue: "accept")))
        #expect(ledger.activeDevices() == [a])
        let relaunched = try? JSONDecoder().decode(PersonalSyncMembershipLedger.self, from: JSONEncoder().encode(ledger))
        #expect(relaunched?.activeDevices() == [a])
    }

    @Test func ledgerMergeIsOrderIndependentAndRejectsOperationCollision() {
        let a = PersonalSyncDeviceID(opaqueValue: "a"), b = PersonalSyncDeviceID(opaqueValue: "b"), scope = PersonalSyncScopeID(opaqueValue: "scope")
        let bootstrap = PersonalSyncMembershipLedger.Entry(kind: .approve, device: a, actor: a, operationID: .init(opaqueValue: "0"))
        let request = PersonalSyncMembershipLedger.Entry(kind: .request, device: b, actor: b, operationID: .init(opaqueValue: "1"))
        let approval = PersonalSyncMembershipLedger.Entry(kind: .approve, device: b, actor: a, operationID: .init(opaqueValue: "2"), parentOperationID: .init(opaqueValue: "1"))
        let one = PersonalSyncMembershipLedger(scopeID: scope, accountFingerprint: "account", entries: [bootstrap, request])
        let two = PersonalSyncMembershipLedger(scopeID: scope, accountFingerprint: "account", entries: [approval, bootstrap])
        #expect(PersonalSyncMembershipLedger.merging(one, two)?.activeDevices() == [a, b])
        let collision = PersonalSyncMembershipLedger(scopeID: scope, accountFingerprint: "account", entries: [.init(kind: .revoke, device: b, actor: a, operationID: .init(opaqueValue: "1"), parentOperationID: .init(opaqueValue: "2"))])
        #expect(PersonalSyncMembershipLedger.merging(one, collision) == nil)
    }

    @Test func joiningDeviceCannotImpersonateOwnerToApproveItself() async throws {
        let a = PersonalSyncDeviceID(opaqueValue: "owner-a"), b = PersonalSyncDeviceID(opaqueValue: "joiner-b")
        let scope = PersonalSyncScopeID(opaqueValue: "person")
        let transport = FakeCloudTransport(status: .available)
        try await transport.saveMembershipLedger(.init(scopeID: scope, accountFingerprint: fingerprint("test-account"), entries: [
            .init(kind: .approve, device: a, actor: a, operationID: .init(opaqueValue: "bootstrap")),
            .init(kind: .request, device: b, actor: b, operationID: .init(opaqueValue: "request"))
        ]))
        let queue = PersonalSyncLocalQueue(url: URL.temporaryDirectory.appending(path: "personal-owner-guard-\(UUID().uuidString)"), initialState: .init(scopeID: scope, activeDevices: [b]))
        let coordinator = PersonalSyncCoordinator(queue: queue, transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true)
        await coordinator.approveZoneRecreation()
        await coordinator.retry()
        await coordinator.approvePendingDevice(b)
        #expect(await coordinator.readiness == .error(.permissionDenied))
        #expect((try? await transport.fetchMembershipLedger())?.activeDevices() == [a])
    }

    @Test func tokenExpiryMakesOneFullRefetchButSecondExpiryStaysVisible() async {
        let transport = FakeCloudTransport(status: .available, fetchErrors: [.changeTokenExpired])
        let coordinator = PersonalSyncCoordinator(queue: queue(), transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true); await coordinator.approveZoneRecreation(); await coordinator.approveFirstDeviceBootstrap(); await coordinator.retry()
        #expect(await transport.fetchTokens == [nil, nil])
        #expect(await coordinator.readiness == .upToDate)
        let twice = FakeCloudTransport(status: .available, fetchErrors: [.changeTokenExpired, .changeTokenExpired])
        let second = PersonalSyncCoordinator(queue: queue(), transport: twice, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await second.setEnabled(true); await second.approveZoneRecreation(); await second.approveFirstDeviceBootstrap(); await second.retry()
        #expect(await second.readiness == .error(.tokenExpired))
    }

    @Test func malformedDeletionAndOfflineNeverClaimUpToDateOrDrainQueue() async {
        let url = URL.temporaryDirectory.appending(path: "personal-failure-\(UUID().uuidString)")
        let queue = PersonalSyncLocalQueue(url: url, initialState: state())
        _ = queue.enqueue(envelope(), online: false, now: .now)
        let transport = FakeCloudTransport(status: .available, deleted: ["unknown"])
        let coordinator = PersonalSyncCoordinator(queue: queue, transport: transport, configuration: .init(containerIdentifier: "iCloud.example.minder"), deviceID: .init(opaqueValue: "phone"))
        await coordinator.setEnabled(true); await coordinator.approveZoneRecreation(); await coordinator.approveFirstDeviceBootstrap(); await coordinator.retry()
        #expect(await coordinator.readiness == .error(.partialFailure)); #expect(queue.pending.count == 1)
    }

    @Test func twoDevicesRequireOwnerAdmissionThenExchangeOnlyApprovedEnvelopesAcrossRelaunch() async {
        let a = PersonalSyncDeviceID(opaqueValue: "owner-a")
        let b = PersonalSyncDeviceID(opaqueValue: "joiner-b")
        let scope = PersonalSyncScopeID(opaqueValue: "person")
        let cloud = SharedPersonalSyncCloud()
        let aQueue = PersonalSyncLocalQueue(url: temporaryURL("owner"), initialState: .init(scopeID: scope, activeDevices: [a]))
        let bURL = temporaryURL("joiner")
        let bQueue = PersonalSyncLocalQueue(url: bURL, initialState: .init(scopeID: scope, activeDevices: [b]))
        let owner = PersonalSyncCoordinator(queue: aQueue, transport: SharedCloudTransport(cloud: cloud), configuration: configured(), deviceID: a)
        let joiner = PersonalSyncCoordinator(queue: bQueue, transport: SharedCloudTransport(cloud: cloud), configuration: configured(), deviceID: b)

        await owner.setEnabled(true); await owner.approveZoneRecreation(); await owner.approveFirstDeviceBootstrap(); await owner.retry()
        await joiner.setEnabled(true); await joiner.approveZoneRecreation(); await joiner.retry()
        #expect(await joiner.readiness == .error(.permissionDenied))
        await owner.approvePendingDevice(b)
        #expect(await owner.readiness == .upToDate)

        let aEnvelope = change(scope: scope, device: a, operation: "a-to-b", recordID: "owner-note")
        #expect(aQueue.enqueue(aEnvelope, online: false, now: .now) == .queuedOffline)
        await owner.retry()
        let relaunchedB = PersonalSyncLocalQueue(url: bURL, initialState: .init(scopeID: scope, activeDevices: [b]))
        let relaunchedJoiner = PersonalSyncCoordinator(queue: relaunchedB, transport: SharedCloudTransport(cloud: cloud), configuration: configured(), deviceID: b)
        await relaunchedJoiner.setEnabled(true); await relaunchedJoiner.approveZoneRecreation(); await relaunchedJoiner.retry()
        #expect(await relaunchedJoiner.membershipSnapshot().currentDeviceID == b.opaqueValue)
        #expect(relaunchedB.state.records["preference:owner-note"]?.fields["value"]?.value == "a-to-b")

        let bEnvelope = change(scope: scope, device: b, operation: "b-to-a", recordID: "joiner-note")
        #expect(relaunchedB.enqueue(bEnvelope, online: false, now: .now) == .queuedOffline)
        await relaunchedJoiner.retry(); await owner.retry()
        #expect(aQueue.state.records["preference:joiner-note"]?.fields["value"]?.value == "b-to-a")

        await owner.revokeDevice(b)
        #expect(await owner.readiness == .upToDate)
        await relaunchedJoiner.retry()
        #expect(await relaunchedJoiner.readiness != .upToDate)
        let blocked = change(scope: scope, device: b, operation: "blocked-after-revoke", recordID: "blocked")
        _ = relaunchedB.enqueue(blocked, online: false, now: .now)
        await relaunchedJoiner.retry()
        #expect(await relaunchedJoiner.readiness == .error(.permissionDenied))
        let ownerContinues = change(scope: scope, device: a, operation: "owner-after-revoke", recordID: "owner-after")
        _ = aQueue.enqueue(ownerContinues, online: false, now: .now)
        await owner.retry()
        #expect(await owner.readiness == .upToDate)
    }

    @Test func membershipCompareAndSaveReloadsMergesAndRejectsConflictingOperationPayload() async throws {
        let a = PersonalSyncDeviceID(opaqueValue: "owner-a"), b = PersonalSyncDeviceID(opaqueValue: "joiner-b")
        let scope = PersonalSyncScopeID(opaqueValue: "person")
        let cloud = SharedPersonalSyncCloud(serverRecordChangedOnce: true)
        let transport = SharedCloudTransport(cloud: cloud)
        let base = PersonalSyncMembershipLedger(scopeID: scope, accountFingerprint: fingerprint("test-account"), entries: [.init(kind: .approve, device: a, actor: a, operationID: .init(opaqueValue: "bootstrap"))])
        await cloud.seed(ledger: base)
        var request = base
        request.entries.append(.init(kind: .request, device: b, actor: b, operationID: .init(opaqueValue: "request-b")))
        try await transport.saveMembershipLedger(request)
        #expect((await cloud.ledger())?.activeDevices() == [a])
        #expect((await cloud.ledger())?.hasPendingRequest(b) == true)
        #expect(await cloud.membershipReloads == 1)
        var collision = request
        collision.entries.removeLast()
        collision.entries.append(.init(kind: .revoke, device: b, actor: a, operationID: .init(opaqueValue: "request-b"), parentOperationID: .init(opaqueValue: "bootstrap")))
        await #expect(throws: PersonalSyncCloudFailure.conflict) { try await transport.saveMembershipLedger(collision) }
    }

    @Test func pushRouterOnlyRoutesMountedCloudKitPayloadAndBoundsDuplicateRefreshes() async {
        let refreshes = await MainActor.run { PushRefreshCounter() }
        let router = await MainActor.run { PersonalSyncPushRouter(isCloudKitNotification: { $0["cloud"] as? Bool == true }, testRefresh: { refreshes.count += 1 }) }
        let first = await MainActor.run { router.route(userInfo: ["cloud": true]) }
        let nonCloud = await MainActor.run { router.route(userInfo: ["cloud": false]) }
        let duplicate = await MainActor.run { router.route(userInfo: ["cloud": true]) }
        let unmounted = await MainActor.run { PersonalSyncPushRouter(isCloudKitNotification: { _ in true }).route(userInfo: [:]) }
        let refreshCount = await MainActor.run { refreshes.count }
        #expect(first && duplicate); #expect(!nonCloud && !unmounted); #expect(refreshCount == 2)
    }

    @Test func accountRebindAndDeletionChoicesKeepTheChosenAuthorityBoundary() async {
        let device = PersonalSyncDeviceID(opaqueValue: "phone")
        let scope = PersonalSyncScopeID(opaqueValue: "person")
        let queue = PersonalSyncLocalQueue(url: temporaryURL("rebind"), initialState: .init(scopeID: scope, activeDevices: [device]))
        let local = change(scope: scope, device: device, operation: "local", recordID: "kept")
        _ = queue.enqueue(local, online: true, now: .now)
        let transport = FakeCloudTransport(status: .available)
        let coordinator = PersonalSyncCoordinator(queue: queue, transport: transport, configuration: configured(), deviceID: device)
        await coordinator.rebindToCurrentAccountKeepingLocalData()
        #expect(queue.state.records["preference:kept"] != nil)
        #expect(queue.pending.isEmpty && queue.state.appliedOperations.isEmpty)
        #expect(queue.state.scopeID != scope)
        #expect(await transport.calls.isEmpty)

        await coordinator.removeLocalCopyAfterConfirmation()
        #expect(await transport.calls.isEmpty)
        let cloudOnlyQueue = PersonalSyncLocalQueue(url: temporaryURL("cloud-delete"), initialState: .init(scopeID: scope, activeDevices: [device]))
        _ = cloudOnlyQueue.enqueue(local, online: true, now: .now)
        let cloudOnly = PersonalSyncCoordinator(queue: cloudOnlyQueue, transport: transport, configuration: configured(), deviceID: device)
        await cloudOnly.setEnabled(true); await cloudOnly.approveZoneRecreation(); await cloudOnly.approveFirstDeviceBootstrap(); await cloudOnly.retry()
        await cloudOnly.deleteCloudCopyAfterConfirmation(clearLocal: false)
        #expect(await transport.calls.last == .delete)
        #expect(cloudOnlyQueue.state.records["preference:kept"] != nil)
    }

    private func queue() -> PersonalSyncLocalQueue { .init(url: URL.temporaryDirectory.appending(path: "personal-production-\(UUID().uuidString)"), initialState: state()) }
    private func configured() -> PersonalSyncBuildConfiguration { .init(containerIdentifier: "iCloud.example.minder") }
    private func temporaryURL(_ name: String) -> URL { URL.temporaryDirectory.appending(path: "personal-\(name)-\(UUID().uuidString)") }
    private func state() -> PersonalSyncState { .init(scopeID: .init(opaqueValue: "person"), activeDevices: [.init(opaqueValue: "phone")]) }
    private func envelope() -> PersonalSyncEnvelope { .init(scopeID: .init(opaqueValue: "person"), originDeviceID: .init(opaqueValue: "phone"), operationID: .init(opaqueValue: "op"), mutations: []) }
    private func fingerprint(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
    private func change(scope: PersonalSyncScopeID, device: PersonalSyncDeviceID, operation: String, recordID: String) -> PersonalSyncEnvelope {
        let revision = PersonalSyncRevision(counter: 1, deviceID: device)
        let record = PersonalSyncRecord(entityKind: .preference, opaqueLocalID: recordID, fields: ["value": .init(value: operation, revision: revision)])
        return .init(scopeID: scope, originDeviceID: device, operationID: .init(opaqueValue: operation), mutations: [.init(kind: .upsert, record: record)])
    }
}

private actor FakeCloudTransport: PersonalSyncCloudTransport {
    enum Call: Equatable { case zone, upload, fetch, delete }
    var status: CKAccountStatus
    var calls: [Call] = []
    var fetchErrors: [CKError.Code]
    var deleted: [String]
    private(set) var fetchTokens: [Data?] = []
    init(status: CKAccountStatus = .available, fetchErrors: [CKError.Code] = [], deleted: [String] = []) { self.status = status; self.fetchErrors = fetchErrors; self.deleted = deleted }
    func accountStatus() async throws -> CKAccountStatus { status }
    func accountRecordName() async throws -> String { "test-account" }
    func ensureZoneAndSubscription(allowCreate: Bool) async throws { guard allowCreate else { throw PersonalSyncCloudFailure.zoneMissing }; calls.append(.zone) }
    func upload(_ records: [PersonalSyncCloudRecord]) async throws { calls.append(.upload) }
    func fetch(after token: Data?) async throws -> PersonalSyncCloudFetch { calls.append(.fetch); fetchTokens.append(token); if !fetchErrors.isEmpty { throw CKError(fetchErrors.removeFirst()) }; return .init(records: [], deletedRecordNames: deleted, token: nil) }
    func deleteCloudCopy() async throws { calls.append(.delete) }
    var ledger: PersonalSyncMembershipLedger?
    func fetchMembershipLedger() async throws -> PersonalSyncMembershipLedger? { ledger }
    func saveMembershipLedger(_ ledger: PersonalSyncMembershipLedger) async throws { self.ledger = ledger }
}

/// Deterministic private-zone stand-in shared by two coordinator instances.
/// It retains only opaque Minder envelopes and ledger entries, mirroring the
/// production boundary without contacting CloudKit.
private actor SharedPersonalSyncCloud {
    private var storedLedger: PersonalSyncMembershipLedger?
    private var storedRecords: [String: PersonalSyncCloudRecord] = [:]
    private var shouldSimulateServerRecordChanged: Bool
    private(set) var membershipReloads = 0

    init(serverRecordChangedOnce: Bool = false) { shouldSimulateServerRecordChanged = serverRecordChangedOnce }
    func seed(ledger: PersonalSyncMembershipLedger) { storedLedger = ledger }
    func ledger() -> PersonalSyncMembershipLedger? { storedLedger }
    func ensureZone(allowCreate: Bool) throws { if !allowCreate { throw PersonalSyncCloudFailure.zoneMissing } }
    func upload(_ records: [PersonalSyncCloudRecord]) { for record in records { storedRecords[record.recordName] = record } }
    func fetch() -> [PersonalSyncCloudRecord] { storedRecords.values.sorted { $0.recordName < $1.recordName } }
    func save(_ proposed: PersonalSyncMembershipLedger) throws {
        let current = storedLedger
        if shouldSimulateServerRecordChanged {
            shouldSimulateServerRecordChanged = false
            membershipReloads += 1
        }
        guard let current else { storedLedger = proposed; return }
        guard let merged = PersonalSyncMembershipLedger.merging(current, proposed) else { throw PersonalSyncCloudFailure.conflict }
        storedLedger = merged
    }
}

private actor SharedCloudTransport: PersonalSyncCloudTransport {
    private let cloud: SharedPersonalSyncCloud
    init(cloud: SharedPersonalSyncCloud) { self.cloud = cloud }
    func accountStatus() async throws -> CKAccountStatus { .available }
    func accountRecordName() async throws -> String { "test-account" }
    func ensureZoneAndSubscription(allowCreate: Bool) async throws { try await cloud.ensureZone(allowCreate: allowCreate) }
    func upload(_ records: [PersonalSyncCloudRecord]) async throws { await cloud.upload(records) }
    func fetch(after token: Data?) async throws -> PersonalSyncCloudFetch { .init(records: await cloud.fetch(), deletedRecordNames: [], token: nil) }
    func deleteCloudCopy() async throws {}
    func fetchMembershipLedger() async throws -> PersonalSyncMembershipLedger? { await cloud.ledger() }
    func saveMembershipLedger(_ ledger: PersonalSyncMembershipLedger) async throws { try await cloud.save(ledger) }
}

@MainActor
private final class PushRefreshCounter {
    var count = 0
}
