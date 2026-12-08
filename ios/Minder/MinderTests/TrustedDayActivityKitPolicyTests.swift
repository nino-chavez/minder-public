import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedDayActivityKitPolicyTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func preparesOnlyPrivacyFilteredExactCurrentFixture() throws {
        let candidate = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        #expect(candidate.content.statusCode == "Leave time is ready")
        #expect(candidate.content.deepLink.host == "trusted-day-review")
        #expect(!candidate.content.statusCode.contains("Flight"))
        #expect(candidate.staleDate == leavePlan().leaveBy)
    }

    @Test func optOutStaleEvidenceAndRouteMismatchFailClosed() {
        #expect(rejection(TrustedDayActivityKitFixtureValidator.prepare(authority(optedIn: false), now: now)) == .optOut)
        #expect(rejection(TrustedDayActivityKitFixtureValidator.prepare(authority(current: false), now: now)) == .stale)
        #expect(rejection(TrustedDayActivityKitFixtureValidator.prepare(authority(plan: leavePlan(signature: "changed"), request: request(signature: "sig")), now: now)) == .targetMismatch)
        #expect(rejection(TrustedDayActivityKitFixtureValidator.prepare(authority(plan: leavePlan(expiresAt: now)), now: now)) == .stale)
    }

    @Test func updatesRequireSameTargetEvidenceLineageAndCurrentLifetime() throws {
        let prior = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let changed = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(plan: leavePlan(signature: "new"), request: request(signature: "new")), now: now).get())
        #expect(rejection(TrustedDayActivityKitFixtureValidator.canUpdate(prior, with: changed, now: now)) == .updateCollision)
        #expect(rejection(TrustedDayActivityKitFixtureValidator.canUpdate(prior, with: prior, now: prior.staleDate)) == .stale)
        #expect((try? TrustedDayActivityKitFixtureValidator.canUpdate(prior, with: prior, now: now).get()) != nil)
    }

    @Test func pastLeaveAndExactLeaveBoundaryCannotRemainCurrent() {
        #expect(rejection(TrustedDayActivityKitFixtureValidator.prepare(authority(plan: leavePlan(leaveBy: now)), now: now)) == .stale)
        let candidate = try! #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        #expect(!TrustedDayActivityKitFixtureValidator.shouldEnd(candidate, at: candidate.staleDate.addingTimeInterval(-1)))
        #expect(TrustedDayActivityKitFixtureValidator.shouldEnd(candidate, at: candidate.staleDate))
    }

    @Test func updateCrossingLeaveDeadlineFailsAndEndsPriorActivity() throws {
        let prior = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        #expect(rejection(TrustedDayActivityKitFixtureValidator.canUpdate(prior, with: prior, now: prior.staleDate)) == .stale)
        #expect(TrustedDayActivityKitFixtureValidator.shouldEnd(prior, at: prior.staleDate))
    }

    @Test func coordinatorStartsOnePrivacyFilteredCurrentAction() async throws {
        let optIn = OptInResolver(value: true)
        let transport = FakeTransport()
        if #available(iOS 16.1, *) {
            let host = host(authority: authority(), optInResolver: optIn, transport: transport)
            #expect(await host.startFromTrustedProjection() == .started)
        }
        let snapshot = await transport.snapshot()
        #expect(snapshot.requests.count == 1)
        #expect(snapshot.active.count == 1)
        #expect(snapshot.active[0].candidate.content.statusCode == TrustedDayCurrentActionActivityCopy.leaveStatus)
        #expect(snapshot.active[0].candidate.content.deepLink.host == "trusted-day-review")
        #expect(!snapshot.active[0].candidate.content.statusCode.contains("Flight"))
    }

    @Test func reconciliationUpdatesOnlyTheSameTargetAndEvidenceLineage() async throws {
        let candidate = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let transport = FakeTransport(active: [.init(id: "relaunch", candidate: candidate)])
        if #available(iOS 16.1, *) {
            let host = host(authority: authority(), optInResolver: OptInResolver(value: true), transport: transport)
            #expect(await host.startFromTrustedProjection() == .updated)
        }
        let snapshot = await transport.snapshot()
        #expect(snapshot.requests.isEmpty)
        #expect(snapshot.updated == ["relaunch"])
        #expect(snapshot.active.count == 1)
    }

    @Test func nonSingularMatchingTargetsEndWithoutAnyInPlaceUpdate() async throws {
        let candidate = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let transport = FakeTransport(active: [.init(id: "one", candidate: candidate), .init(id: "two", candidate: candidate)])
        if #available(iOS 16.1, *) {
            let host = host(authority: authority(), optInResolver: OptInResolver(value: true), transport: transport)
            #expect(await host.updateFromTrustedProjection() == .updateUnavailable)
        }
        let snapshot = await transport.snapshot()
        #expect(snapshot.updated.isEmpty)
        #expect(snapshot.ended == ["one", "two"])
        #expect(snapshot.requests.isEmpty)
    }

    @Test func changedEvidenceNeverUpdatesAnExistingActionInPlace() async throws {
        let prior = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let changedPlan = leavePlan(signature: "new")
        let changedAuthority = authority(plan: changedPlan, request: request(signature: "new"))
        let transport = FakeTransport(active: [.init(id: "prior", candidate: prior)])
        if #available(iOS 16.1, *) {
            let host = host(authority: changedAuthority, optInResolver: OptInResolver(value: true), transport: transport)
            #expect(await host.updateFromTrustedProjection() == .updateUnavailable)
            #expect(await host.startFromTrustedProjection() == .started)
        }
        let snapshot = await transport.snapshot()
        #expect(snapshot.updated.isEmpty)
        #expect(snapshot.ended == ["prior"])
        #expect(snapshot.requests.count == 1)
    }

    @Test func updateRejectsChangedEvidenceAndDeadlineByEndingPriorAction() async throws {
        let prior = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let changedPlan = leavePlan(signature: "new")
        let changedTransport = FakeTransport(active: [.init(id: "changed", candidate: prior)])
        let expiredTransport = FakeTransport(active: [.init(id: "expired", candidate: prior)])
        if #available(iOS 16.1, *) {
            let changedHost = host(authority: authority(plan: changedPlan, request: request(signature: "new")), optInResolver: OptInResolver(value: true), transport: changedTransport)
            #expect(await changedHost.updateFromTrustedProjection() == .updateUnavailable)

            let expiredHost = TrustedDayActivityKitFixtureHostAdapterIssuer.make(
                authority: authority(),
                optInResolver: OptInResolver(value: true),
                transport: expiredTransport,
                clock: { self.now.addingTimeInterval(600) }
            )
            #expect(await expiredHost.updateFromTrustedProjection() == .updateUnavailable)
        }
        #expect((await changedTransport.snapshot()).updated.isEmpty)
        #expect((await changedTransport.snapshot()).ended == ["changed"])
        #expect((await expiredTransport.snapshot()).updated.isEmpty)
        #expect((await expiredTransport.snapshot()).ended == ["expired"])
    }

    @Test func optOutStaleAndAuthorizationFailureFailClosedAndEndPriorAction() async throws {
        let prior = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let optOutTransport = FakeTransport(active: [.init(id: "prior", candidate: prior)])
        if #available(iOS 16.1, *) {
            let optOutHost = host(authority: authority(), optInResolver: OptInResolver(value: false), transport: optOutTransport)
            #expect(await optOutHost.startFromTrustedProjection() == .requestUnavailable)

            let staleTransport = FakeTransport(active: [.init(id: "stale", candidate: prior)])
            let staleHost = host(authority: authority(current: false), optInResolver: OptInResolver(value: true), transport: staleTransport)
            #expect(await staleHost.startFromTrustedProjection() == .requestUnavailable)

            let denied = FakeTransport(authorization: .unavailable, active: [.init(id: "denied", candidate: prior)])
            let deniedHost = host(authority: authority(), optInResolver: OptInResolver(value: true), transport: denied)
            #expect(await deniedHost.startFromTrustedProjection() == .requestUnavailable)
            #expect((await denied.snapshot()).requests.isEmpty)
            #expect((await denied.snapshot()).ended == ["denied"])
            #expect((await staleTransport.snapshot()).ended == ["stale"])
        }
        #expect((await optOutTransport.snapshot()).ended == ["prior"])
    }

    @Test func endReconcilesAllAppOwnedCurrentActions() async throws {
        let candidate = try #require(try? TrustedDayActivityKitFixtureValidator.prepare(authority(), now: now).get())
        let transport = FakeTransport(active: [.init(id: "one", candidate: candidate), .init(id: "two", candidate: candidate)])
        if #available(iOS 16.1, *) {
            let host = host(authority: authority(), optInResolver: OptInResolver(value: true), transport: transport)
            #expect(await host.endFromTrustedProjection() == .ended)
        }
        let snapshot = await transport.snapshot()
        #expect(snapshot.ended == ["one", "two"])
        #expect(snapshot.active.isEmpty)
    }

    @Test func productionAuthorityHasNoMountedPublicRuntimePath() {
        #expect(TrustedDayActivityKitHostAdapter.currentUnavailableReasons() == [.featureFlagDisabled, .trustedProjectionIntegrationMissing, .currentLeavePlanResolutionMissing])
    }

    @Test func localOptInDefaultsOffAndPersistsOnlyTheExplicitSwitch() async throws {
        let store = ActivityKitOptInStore()
        let controller = try TrustedDayActivityKitLocalOptInController(store: store, endOwnedActivities: {})
        #expect(await controller.isCurrentLeaveActionOptedIn() == false)
        #expect(await controller.setCurrentLeaveActionEnabled(true))
        #expect(await controller.isCurrentLeaveActionOptedIn())

        let relaunched = try TrustedDayActivityKitLocalOptInController(store: store, endOwnedActivities: {})
        #expect(await relaunched.isCurrentLeaveActionOptedIn())
    }

    @Test func optOutEndsOwnedActivitiesBeforePersistingAndStoreFailureRollsBackState() async throws {
        let ended = ActivityKitEndRecorder()
        let healthyStore = ActivityKitOptInStore(initial: .init(currentLeaveActionEnabled: true))
        let controller = try TrustedDayActivityKitLocalOptInController(store: healthyStore, endOwnedActivities: { await ended.record() })
        #expect(await controller.setCurrentLeaveActionEnabled(false))
        #expect(await ended.count() == 1)
        #expect(await controller.isCurrentLeaveActionOptedIn() == false)

        let failingStore = ActivityKitOptInStore(initial: .init(currentLeaveActionEnabled: true), rejectsSave: true)
        let failed = try TrustedDayActivityKitLocalOptInController(store: failingStore, endOwnedActivities: { await ended.record() })
        #expect(await failed.setCurrentLeaveActionEnabled(false) == false)
        #expect(await ended.count() == 2)
        #expect(await failed.isCurrentLeaveActionOptedIn())
    }

    @Test func invalidPersistedPreferenceFailsClosed() async {
        let store = ActivityKitOptInStore(initial: .init(currentLeaveActionEnabled: true, version: 99))
        #expect((try? TrustedDayActivityKitLocalOptInController(store: store, endOwnedActivities: {})) == nil)
    }

    @Test func unavailableProductionMountCannotSaveAnOnPreference() async throws {
        let store = ActivityKitOptInStore()
        let controller = try TrustedDayActivityKitLocalOptInController(
            store: store,
            endOwnedActivities: {},
            productionAvailable: { false }
        )

        #expect(await controller.productionControlState() == .unavailable)
        #expect(await controller.setProductionCurrentLeaveActionEnabled(true) == false)
        #expect(await controller.isCurrentLeaveActionOptedIn() == false)
        #expect(store.savedValues().isEmpty)
    }

    @Test func productionTransitionsSerializeOptOutEndBeforeLaterWrites() async throws {
        let gate = ActivityKitTransitionGate()
        let store = ActivityKitOptInStore(initial: .init(currentLeaveActionEnabled: true))
        let controller = try TrustedDayActivityKitLocalOptInController(
            store: store,
            endOwnedActivities: { await gate.waitForRelease() },
            productionAvailable: { true }
        )

        let disable = Task { await controller.setProductionCurrentLeaveActionEnabled(false) }
        await gate.waitUntilStarted()
        let enable = Task { await controller.setProductionCurrentLeaveActionEnabled(true) }
        await Task.yield()
        #expect(store.savedValues().isEmpty)

        await gate.release()
        #expect(await disable.value)
        #expect(await enable.value)
        #expect(store.savedValues() == [false, true])
        #expect(await controller.productionControlState() == .on)
    }

    private func rejection<T>(_ value: Result<T, TrustedDayActivityKitFixtureRejection>) -> TrustedDayActivityKitFixtureRejection? { if case let .failure(reason) = value { reason } else { nil } }
    private func authority(optedIn: Bool = true, current: Bool = true, plan: TrustedDayCurrentLeavePlan? = nil, request: TrustedDayIntentRequest? = nil) -> TrustedDayActivityKitFixtureAuthority { let plan = plan ?? leavePlan(); return .init(optedIn: optedIn, projectionCurrent: current, leavePlan: plan, reviewRequest: request ?? self.request(signature: plan.evidenceSignature)) }
    private func leavePlan(signature: String = "sig", leaveBy: Date? = nil, expiresAt: Date? = nil) -> TrustedDayCurrentLeavePlan { .init(id: .init(rawValue: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!), exactTarget: .init(kind: .calendarEvent, opaqueID: "event-opaque"), leaveBy: leaveBy ?? now.addingTimeInterval(600), evidenceSignature: signature, evidenceIDs: [.init(rawValue: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!)], generatedAt: now.addingTimeInterval(-1), expiresAt: expiresAt ?? now.addingTimeInterval(1_200)) }
    private func request(signature: String = "sig") -> TrustedDayIntentRequest { .showCurrentLeavePlan(.init(id: .init(rawValue: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!), exactTarget: .init(kind: .calendarEvent, opaqueID: "event-opaque"), leaveBy: now.addingTimeInterval(600), evidenceSignature: signature, evidenceIDs: [.init(rawValue: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!)], generatedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(1_200))) }
    @available(iOS 16.1, *)
    private func host(authority: TrustedDayActivityKitFixtureAuthority, optInResolver: OptInResolver, transport: FakeTransport) -> TrustedDayActivityKitHostAdapter {
        TrustedDayActivityKitFixtureHostAdapterIssuer.make(authority: authority, optInResolver: optInResolver, transport: transport, clock: { self.now })
    }
}

private actor OptInResolver: TrustedDayActivityKitLocalOptInResolving {
    let value: Bool
    init(value: Bool) { self.value = value }
    func isCurrentLeaveActionOptedIn() async -> Bool { value }
}

private actor FakeTransport: TrustedDayActivityKitTransport {
    struct Snapshot: Sendable {
        let active: [TrustedDayActivityKitActiveActivity]
        let requests: [TrustedDayActivityKitFixtureCandidate]
        let updated: [String]
        let ended: [String]
    }

    let configuredAuthorization: TrustedDayActivityKitAuthorization
    var active: [TrustedDayActivityKitActiveActivity]
    var requests: [TrustedDayActivityKitFixtureCandidate] = []
    var updated: [String] = []
    var ended: [String] = []

    init(authorization: TrustedDayActivityKitAuthorization = .authorized, active: [TrustedDayActivityKitActiveActivity] = []) {
        configuredAuthorization = authorization
        self.active = active
    }

    func authorization() async -> TrustedDayActivityKitAuthorization { configuredAuthorization }
    func activeActivities() async -> [TrustedDayActivityKitActiveActivity] { active }
    func request(_ candidate: TrustedDayActivityKitFixtureCandidate) async throws -> String {
        let id = "requested-\(requests.count)"
        requests.append(candidate)
        active.append(.init(id: id, candidate: candidate))
        return id
    }
    func update(id: String, candidate: TrustedDayActivityKitFixtureCandidate) async {
        updated.append(id)
        guard let index = active.firstIndex(where: { $0.id == id }) else { return }
        active[index] = .init(id: id, candidate: candidate)
    }
    func end(id: String, candidate _: TrustedDayActivityKitFixtureCandidate) async {
        ended.append(id)
        active.removeAll { $0.id == id }
    }
    func snapshot() async -> Snapshot { .init(active: active, requests: requests, updated: updated, ended: ended) }
}

private final class ActivityKitOptInStore: TrustedDayActivityKitOptInStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var state: TrustedDayActivityKitOptInState
    private var saved: [Bool] = []
    let rejectsSave: Bool

    init(initial: TrustedDayActivityKitOptInState = .init(), rejectsSave: Bool = false) {
        state = initial
        self.rejectsSave = rejectsSave
    }

    func load() throws -> TrustedDayActivityKitOptInState {
        lock.lock()
        defer { lock.unlock() }
        return try state.validated()
    }

    func save(_ state: TrustedDayActivityKitOptInState) throws {
        lock.lock()
        defer { lock.unlock() }
        guard !rejectsSave else { throw ActivityKitStoreFailure.rejected }
        self.state = try state.validated()
        saved.append(state.currentLeaveActionEnabled)
    }

    func savedValues() -> [Bool] {
        lock.lock()
        defer { lock.unlock() }
        return saved
    }
}

private enum ActivityKitStoreFailure: Error { case rejected }

private final class ActivityKitEndRecorder: @unchecked Sendable {
    private let lock = NSLock()
    private var value = 0
    func record() { lock.lock(); defer { lock.unlock() }; value += 1 }
    func count() -> Int { lock.lock(); defer { lock.unlock() }; return value }
}

private actor ActivityKitTransitionGate {
    private var started = false
    private var startWaiters: [CheckedContinuation<Void, Never>] = []
    private var releaseWaiter: CheckedContinuation<Void, Never>?

    func waitForRelease() async {
        started = true
        startWaiters.forEach { $0.resume() }
        startWaiters.removeAll()
        await withCheckedContinuation { releaseWaiter = $0 }
    }

    func waitUntilStarted() async {
        guard !started else { return }
        await withCheckedContinuation { startWaiters.append($0) }
    }

    func release() {
        releaseWaiter?.resume()
        releaseWaiter = nil
    }
}
