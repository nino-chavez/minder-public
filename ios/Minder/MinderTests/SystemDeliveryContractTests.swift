import Foundation
import Testing
@testable import Minder

struct SystemDeliveryContractTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func featureOffAndOptOutFailBeforeAnyClaim() {
        let candidate = makeCandidate()
        #expect(failure(policy: .init(), candidate: candidate) == .featureDisabled)
        #expect(failure(policy: .init(enabled: true), candidate: candidate) == .optOut)
    }

    @Test func createsBoundPrivacyFilteredCandidateAndScheduledReceipt() {
        let ledger = InMemoryTrustedDaySystemDeliveryFixtureLedger(); let candidate = makeCandidate(kind: .scheduleTravelConflict)
        let result = engine(ledger: ledger).validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now)
        let fixture = try! #require(try? result.get()); let payload = fixture.payload
        #expect(payload.title == "Your schedule needs attention")
        #expect(payload.body == "Review the current details before acting.")
        #expect(!payload.title.contains("Flight 123")); #expect(!payload.body.contains("Jane"))
        #expect(ledger.allReceipts.map(\.kind) == [.scheduled])
    }

    @Test func rejectsRouteMismatchStaleEvidenceAndUnsafeExpiry() {
        let candidate = makeCandidate()
        let wrongRoute = makeCandidate(route: .recovery(exactTarget: target("elsewhere"), evidenceSignature: "sig", opaqueRouteID: "route"))
        #expect(failure(candidate: wrongRoute) == .unroutable)
        #expect(failure(candidate: candidate, authority: authority(for: candidate, current: false)) == .staleEvidence)
        #expect(failure(candidate: makeCandidate(expires: now), authority: authority(for: candidate)) == .expired)
        #expect(failure(candidate: candidate, authority: authority(for: candidate, signature: "changed")) == .staleEvidence)
    }

    @Test func quietHoursRespectTimezoneBoundariesIncludingOvernight() {
        let overnight = TrustedDaySystemDeliveryQuietHours(startMinute: 22 * 60, endMinute: 6 * 60, timeZoneIdentifier: "UTC")
        #expect(overnight.contains(Date(timeIntervalSince1970: 22 * 3_600)) == true)
        #expect(overnight.contains(Date(timeIntervalSince1970: 6 * 3_600)) == false)
        let policy = TrustedDaySystemDeliveryFixturePolicy(enabled: true, optedInKinds: [.destination], quietHours: overnight)
        let candidate = makeCandidate(generated: Date(timeIntervalSince1970: 22 * 3_600 - 1), expires: Date(timeIntervalSince1970: 22 * 3_600 + 120))
        #expect(failure(policy: policy, candidate: candidate, at: Date(timeIntervalSince1970: 22 * 3_600)) == .quietHours)
    }

    @Test func invalidTimezoneAndClockRelevantQuietHoursFailClosed() {
        let policy = TrustedDaySystemDeliveryFixturePolicy(enabled: true, optedInKinds: [.destination], quietHours: .init(startMinute: 1, endMinute: 2, timeZoneIdentifier: "Missing/Zone"))
        #expect(failure(policy: policy, candidate: makeCandidate()) == .privacyUnsafe)
    }

    @Test func muteRestoreAndReplayCollisionAreDistinct() {
        let ledger = InMemoryTrustedDaySystemDeliveryFixtureLedger(); let candidate = makeCandidate(); let active = engine(ledger: ledger)
        ledger.mute(candidate, at: now); #expect(resultFailure(active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now)) == .muted)
        ledger.restore(candidate); #expect((try? active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now).get()) != nil)
        #expect(resultFailure(active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now)) == .duplicate)
        let mutated = makeCandidate(signature: "new")
        #expect(resultFailure(active.validateAndClaimFixture(mutated, authority: authority(for: mutated), now: now)) == .collision)
    }

    @Test func lifecycleRequiresExactFixtureClaimAndLegalTransition() {
        let ledger = InMemoryTrustedDaySystemDeliveryFixtureLedger(); let candidate = makeCandidate(); let active = engine(ledger: ledger)
        let fabricated = TrustedDaySystemDeliveryFixtureClaim(logicalKey: "missing", evidenceSignature: "sig", payloadFingerprint: "fake", expiresAt: now.addingTimeInterval(60), scheduledAt: now)
        let fabricatedPayload = TrustedDaySystemDeliveryPayload(logicalKey: "missing", title: "fake", body: "fake", route: candidate.route)
        #expect(resultFailure(ledger.transitionFixture(.delivered, claim: fabricated, candidate: candidate, payload: fabricatedPayload, at: now)) == .missingFixtureClaim)
        let accepted = try! #require(try? active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now).get())
        #expect(resultFailure(ledger.transitionFixture(.opened, claim: accepted.claim, candidate: candidate, payload: accepted.payload, at: now)) == .illegalLifecycleTransition)
        let wrong = TrustedDaySystemDeliveryFixtureClaim(logicalKey: accepted.claim.logicalKey, evidenceSignature: "wrong", payloadFingerprint: accepted.claim.payloadFingerprint, expiresAt: accepted.claim.expiresAt, scheduledAt: accepted.claim.scheduledAt)
        #expect(resultFailure(ledger.transitionFixture(.delivered, claim: wrong, candidate: candidate, payload: accepted.payload, at: now)) == .mismatchedFixtureClaim)
        #expect(resultFailure(ledger.transitionFixture(.delivered, claim: accepted.claim, candidate: candidate, payload: accepted.payload, at: now.addingTimeInterval(-1))) == .nonMonotonicLifecycleTime)
        #expect((try? ledger.transitionFixture(.delivered, claim: accepted.claim, candidate: candidate, payload: accepted.payload, at: now.addingTimeInterval(10)).get()) != nil)
        #expect((try? ledger.transitionFixture(.opened, claim: accepted.claim, candidate: candidate, payload: accepted.payload, at: now.addingTimeInterval(20)).get()) != nil)
        #expect(resultFailure(ledger.transitionFixture(.dismissed, claim: accepted.claim, candidate: candidate, payload: accepted.payload, at: now.addingTimeInterval(30))) == .illegalLifecycleTransition)
    }

    @Test func changedEvidenceCancelsOnlyAnExactExistingFixtureClaim() {
        let ledger = InMemoryTrustedDaySystemDeliveryFixtureLedger(); let candidate = makeCandidate(); let active = engine(ledger: ledger)
        let refreshed = makeCandidate(signature: "new")
        #expect(!active.cancelIfEvidenceChanged(refreshed, authority: authority(for: refreshed), now: now))
        _ = active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now)
        #expect(active.cancelIfEvidenceChanged(refreshed, authority: authority(for: refreshed, signature: "old"), now: now.addingTimeInterval(1)))
        let unrelated = makeCandidate(kind: .preparation, signature: "new")
        #expect(!active.cancelIfEvidenceChanged(unrelated, authority: authority(for: unrelated, signature: "old"), now: now.addingTimeInterval(2)))
        #expect(ledger.allReceipts.map(\.kind) == [.scheduled, .cancelled])
    }

    @Test func muteCancellationRequiresImmediatePriorTimeAndExpiryWindow() {
        let ledger = InMemoryTrustedDaySystemDeliveryFixtureLedger(); let candidate = makeCandidate(); let active = engine(ledger: ledger)
        _ = active.validateAndClaimFixture(candidate, authority: authority(for: candidate), now: now)
        #expect(!ledger.mute(candidate, at: now.addingTimeInterval(-1)))
        #expect(!ledger.mute(candidate, at: candidate.expiresAt.addingTimeInterval(1)))
        #expect(ledger.mute(candidate, at: now.addingTimeInterval(1)))
        #expect(ledger.allReceipts.map(\.kind) == [.scheduled, .cancelled])
    }

    @Test func runtimeCannotUseCallerEnabledPolicyCandidateOrCurrentness() {
        let enabled = TrustedDaySystemDeliveryFixturePolicy(enabled: true, optedInKinds: Set(TrustedDaySystemDeliveryKind.allCases))
        let candidate = makeCandidate(); let current = authority(for: candidate)
        #expect(enabled.enabled && current.sourceIsCurrent)
        #expect(TrustedDaySystemDeliveryRuntimeBoundary.currentState() == .unavailable(.trustedProjectionIntegrationMissing))
    }

    private func engine(ledger: InMemoryTrustedDaySystemDeliveryFixtureLedger = .init(), policy: TrustedDaySystemDeliveryFixturePolicy? = nil) -> TrustedDaySystemDeliveryFixtureValidator { .init(policy: policy ?? .init(enabled: true, optedInKinds: Set(TrustedDaySystemDeliveryKind.allCases)), ledger: ledger) }
    private func failure(policy: TrustedDaySystemDeliveryFixturePolicy? = nil, candidate: TrustedDaySystemDeliveryCandidate, authority: TrustedDaySystemDeliveryAuthority? = nil, at date: Date? = nil) -> TrustedDaySystemDeliveryFailure? { resultFailure(engine(policy: policy).validateAndClaimFixture(candidate, authority: authority ?? self.authority(for: candidate), now: date ?? now)) }
    private func resultFailure<T>(_ result: Result<T, TrustedDaySystemDeliveryFailure>) -> TrustedDaySystemDeliveryFailure? { if case let .failure(value) = result { value } else { nil } }
    private func makeCandidate(kind: TrustedDaySystemDeliveryKind = .destination, signature: String = "sig", generated: Date? = nil, expires: Date? = nil, route: TrustedDaySystemDeliveryRoute? = nil) -> TrustedDaySystemDeliveryCandidate { .init(id: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!, kind: kind, exactTarget: target("event"), evidenceSignature: signature, generatedAt: generated ?? now.addingTimeInterval(-1), expiresAt: expires ?? now.addingTimeInterval(120), route: route ?? .exactReview(.init(proposalID: .init(rawValue: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!), exactTarget: target("event"), evidenceSignature: signature))) }
    private func authority(for candidate: TrustedDaySystemDeliveryCandidate, signature: String? = nil, current: Bool = true) -> TrustedDaySystemDeliveryAuthority { .init(exactTarget: candidate.exactTarget, evidenceSignature: signature ?? candidate.evidenceSignature, sourceIsCurrent: current, reviewRoute: candidate.route, recoveryRoute: candidate.route, validThrough: now.addingTimeInterval(180)) }
    private func target(_ id: String) -> ExactTargetIdentity { .init(kind: .calendarEvent, opaqueID: id) }
}

@MainActor
struct SystemDeliveryRuntimeTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func schedulesOnlyAfterPermissionQueryWithFixedOpaquePayload() async throws {
        let fixture = try makeFixture()
        let transport = DeliveryTransport()
        let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store)
        let candidate = makeCandidate()

        let result = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)

        #expect((try? result.get()) != nil)
        let snapshot = await transport.snapshot()
        #expect(snapshot.permissionQueries == 1)
        #expect(snapshot.authorizationRequests == 0)
        #expect(snapshot.schedules.count == 1)
        #expect(snapshot.schedules[0].title == "Check a destination")
        #expect(snapshot.schedules[0].body == "Review the current details before acting.")
        #expect(snapshot.schedules[0].userInfo == ["route": "event", "evidence": "sig"])
    }

    @Test func optInMuteQuietHoursDuplicateAndCollisionStayDistinct() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let optOut = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [], quietHours: nil), now: now)
        #expect(failure(optOut) == .optOut)
        let quiet = TrustedDaySystemDeliveryQuietHours(startMinute: utcMinute(now), endMinute: (utcMinute(now) + 1) % (24 * 60), timeZoneIdentifier: "UTC")
        let quietResult = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: quiet), now: now)
        #expect(failure(quietResult) == .quietHours)
        let scheduled = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        #expect((try? scheduled.get()) != nil)
        let duplicate = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        #expect(failure(duplicate) == .duplicate)
        let changed = makeCandidate(signature: "new")
        let collision = await coordinator.schedule(changed, mounted: mounted(changed), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        #expect(failure(collision) == .collision)
        await coordinator.mute(candidate, now: now.addingTimeInterval(1))
        let mutedSnapshot = await transport.snapshot()
        #expect(mutedSnapshot.cancelled == [(try! scheduled.get()).identifier])
        let muted = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now.addingTimeInterval(2))
        #expect(failure(muted) == .muted)
    }

    @Test func changedEvidenceAndExpiryCancelOnlyTheBoundReceipt() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let first = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        await coordinator.cancelIfChanged(candidate, mounted: mounted(candidate), now: now.addingTimeInterval(1))
        let unchangedSnapshot = await transport.snapshot()
        #expect(unchangedSnapshot.cancelled.isEmpty)

        let changedTarget = makeCandidate(id: candidate.id, targetID: "elsewhere", signature: "new")
        await coordinator.cancelIfChanged(changedTarget, mounted: mounted(candidate), now: now.addingTimeInterval(2))
        let rejectedCollisionSnapshot = await transport.snapshot()
        #expect(rejectedCollisionSnapshot.cancelled.isEmpty)

        let changed = makeCandidate(id: candidate.id, signature: "new")
        await coordinator.cancelIfChanged(changed, mounted: mounted(changed), now: now.addingTimeInterval(3))
        let changedSnapshot = await transport.snapshot()
        #expect(changedSnapshot.cancelled == [(try! first.get()).identifier])

        let targetOriginal = makeCandidate(kind: .preparation, targetID: "event-2")
        let targetReceipt = await coordinator.schedule(targetOriginal, mounted: mounted(targetOriginal), optIn: .init(enabledKinds: [.preparation], quietHours: nil), now: now.addingTimeInterval(4))
        let validTargetChange = makeCandidate(id: targetOriginal.id, kind: .preparation, targetID: "elsewhere", signature: "target-new")
        await coordinator.cancelIfChanged(validTargetChange, mounted: mounted(validTargetChange), now: now.addingTimeInterval(5))
        let targetChangeSnapshot = await transport.snapshot()
        #expect(targetChangeSnapshot.cancelled == [(try! first.get()).identifier, (try! targetReceipt.get()).identifier])

        let second = makeCandidate(kind: .preparation, expires: now.addingTimeInterval(7))
        let secondReceipt = await coordinator.schedule(second, mounted: mounted(second), optIn: .init(enabledKinds: [.preparation], quietHours: nil), now: now.addingTimeInterval(6))
        await coordinator.reconcileExpiry(now: now.addingTimeInterval(7))
        let expirySnapshot = await transport.snapshot()
        #expect(expirySnapshot.cancelled.contains((try! secondReceipt.get()).identifier))
    }

    @Test func recordsOnlyLegalExactPlatformLifecycleEventsAndRestoresAcrossRelaunch() async throws {
        let fixture = try makeFixture(); let firstTransport = DeliveryTransport(); let candidate = makeCandidate(); let first = TrustedDaySystemDeliveryCoordinator(transport: firstTransport, journal: fixture.store)
        let scheduled = await first.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        let key = try scheduled.get().identifier
        let invalidOpened = await first.recordPlatformEvent(.opened, identifier: key, now: now.addingTimeInterval(1))
        #expect(invalidOpened == .illegalLifecycleTransition)
        let delivered = await first.recordPlatformEvent(.delivered, identifier: key, now: now.addingTimeInterval(1))
        #expect(delivered == nil)

        let relaunchTransport = DeliveryTransport(); let relaunched = TrustedDaySystemDeliveryCoordinator(transport: relaunchTransport, journal: fixture.store)
        let duplicate = await relaunched.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now.addingTimeInterval(3))
        #expect(failure(duplicate) == .duplicate)
        let opened = await relaunched.recordPlatformEvent(.opened, identifier: key, now: now.addingTimeInterval(4))
        #expect(opened == nil)

        let dismissible = makeCandidate(kind: .preparation)
        let dismissibleSchedule = await relaunched.schedule(dismissible, mounted: mounted(dismissible), optIn: .init(enabledKinds: [.preparation], quietHours: nil), now: now.addingTimeInterval(5))
        let dismissibleID = try dismissibleSchedule.get().identifier
        let dismissibleDelivered = await relaunched.recordPlatformEvent(.delivered, identifier: dismissibleID, now: now.addingTimeInterval(6))
        #expect(dismissibleDelivered == nil)
        let dismissed = await relaunched.recordPlatformEvent(.dismissed, identifier: dismissibleID, now: now.addingTimeInterval(7))
        #expect(dismissed == nil)

        let reopened = TrustedDaySystemDeliveryCoordinator(transport: DeliveryTransport(), journal: fixture.store)
        let rescheduled = await reopened.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now.addingTimeInterval(8))
        #expect((try? rescheduled.get()) != nil)
    }

    @Test func journalWriteFailureRollsBackBeforeTransportSchedule() async throws {
        let fixture = try makeFixture(); fixture.store.failNextWriteForFixture()
        let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let result = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        #expect(failure(result) == .privacyUnsafe)
        let snapshot = await transport.snapshot()
        #expect(snapshot.schedules.isEmpty)
    }

    @Test func transportFailureIsJournalledAsTerminalAndDoesNotSurviveRelaunch() async throws {
        let fixture = try makeFixture(); let candidate = makeCandidate()
        let failing = DeliveryTransport(shouldFailSchedule: true)
        let coordinator = TrustedDaySystemDeliveryCoordinator(transport: failing, journal: fixture.store)
        let failed = await coordinator.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now)
        #expect(failure(failed) == .unroutable)
        let failureSnapshot = await failing.snapshot()
        #expect(failureSnapshot.schedules.isEmpty)

        let restored = TrustedDaySystemDeliveryCoordinator(transport: DeliveryTransport(), journal: fixture.store)
        let retry = await restored.schedule(candidate, mounted: mounted(candidate), optIn: .init(enabledKinds: [.destination], quietHours: nil), now: now.addingTimeInterval(1))
        #expect((try? retry.get()) != nil)
    }

    @Test func reconciliationCancelsOnOptOutOrMuteAndDoesNotReschedule() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let current = (candidate: candidate, mounted: mounted(candidate))
        let policy = TrustedDaySystemDeliveryOptIn(enabledKinds: [.destination], quietHours: nil)
        await coordinator.reconcile(current: current, optIn: policy, mutedKeys: [], now: now)
        #expect((await transport.snapshot()).schedules.count == 1)
        await coordinator.reconcile(current: current, optIn: nil, mutedKeys: [], now: now.addingTimeInterval(1))
        #expect((await transport.snapshot()).cancelled.count == 1)
        await coordinator.reconcile(current: current, optIn: policy, mutedKeys: [logicalKey(candidate)], now: now.addingTimeInterval(2))
        #expect((await transport.snapshot()).schedules.count == 1)
    }

    @Test func reconciliationRotatesChangedEvidenceWithoutKeepingOldReceipt() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let first = makeCandidate()
        await coordinator.reconcile(current: (candidate: first, mounted: mounted(first)), optIn: .init(enabledKinds: [.destination], quietHours: nil), mutedKeys: [], now: now)
        let changed = makeCandidate(id: first.id, signature: "changed")
        await coordinator.reconcile(current: (candidate: changed, mounted: mounted(changed)), optIn: .init(enabledKinds: [.destination], quietHours: nil), mutedKeys: [], now: now.addingTimeInterval(1))
        let snapshot = await transport.snapshot()
        #expect(snapshot.cancelled.count == 1)
        #expect(snapshot.schedules.count == 2)
    }

    @Test func reconciliationCancelsMatchingReceiptWhenQuietHoursOrMuteChanges() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let current = (candidate: candidate, mounted: mounted(candidate))
        await coordinator.reconcile(current: current, optIn: .init(enabledKinds: [.destination], quietHours: nil), mutedKeys: [], now: now)
        let quiet = TrustedDaySystemDeliveryQuietHours(startMinute: utcMinute(now), endMinute: (utcMinute(now) + 1) % 1_440, timeZoneIdentifier: "UTC")
        await coordinator.reconcile(current: current, optIn: .init(enabledKinds: [.destination], quietHours: quiet), mutedKeys: [], now: now.addingTimeInterval(1))
        #expect((await transport.snapshot()).cancelled.count == 1)
        #expect(fixture.store.activeReceipts().isEmpty)
        let relaunched = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store)
        await relaunched.reconcile(current: current, optIn: .init(enabledKinds: [.destination], quietHours: quiet), mutedKeys: [], now: now.addingTimeInterval(2))
        #expect((await transport.snapshot()).schedules.count == 1)
        await relaunched.reconcile(current: current, optIn: .init(enabledKinds: [.destination], quietHours: nil), mutedKeys: [], now: now.addingTimeInterval(3))
        #expect((await transport.snapshot()).schedules.count == 2)
    }

    @Test func persistedMuteCancelsActiveReceiptAndBlocksRelaunchReschedule() async throws {
        let fixture = try makeFixture(); let transport = DeliveryTransport(); let coordinator = TrustedDaySystemDeliveryCoordinator(transport: transport, journal: fixture.store); let candidate = makeCandidate()
        let current = (candidate: candidate, mounted: mounted(candidate)); let policy = TrustedDaySystemDeliveryOptIn(enabledKinds: [.destination], quietHours: nil)
        await coordinator.reconcile(current: current, optIn: policy, mutedKeys: [], now: now)
        let receipt = try #require((await transport.snapshot()).schedules.first).identifier
        let persistedMute: Set<String> = [logicalKey(candidate)]
        await coordinator.reconcile(current: current, optIn: policy, mutedKeys: persistedMute, now: now.addingTimeInterval(1))
        #expect((await transport.snapshot()).cancelled == [receipt])
        #expect(fixture.store.activeReceipts().isEmpty)
        let relaunchTransport = DeliveryTransport(); let relaunched = TrustedDaySystemDeliveryCoordinator(transport: relaunchTransport, journal: fixture.store)
        await relaunched.reconcile(current: current, optIn: policy, mutedKeys: persistedMute, now: now.addingTimeInterval(2))
        #expect((await relaunchTransport.snapshot()).schedules.isEmpty)
        await relaunched.reconcile(current: current, optIn: policy, mutedKeys: [], now: now.addingTimeInterval(3))
        #expect((await relaunchTransport.snapshot()).schedules.count == 1)
    }

    private func failure<T>(_ value: Result<T, TrustedDaySystemDeliveryFailure>) -> TrustedDaySystemDeliveryFailure? { if case let .failure(value) = value { value } else { nil } }
    private func makeFixture() throws -> (store: TrustedDaySystemDeliveryLifecycleStore, url: URL) { let url = FileManager.default.temporaryDirectory.appendingPathComponent("minder-system-delivery-\(UUID().uuidString)"); return (try #require(TrustedDaySystemDeliveryLifecycleStore.createFixture(url: url, key: Data(repeating: 7, count: 32))), url) }
    private func makeCandidate(id: UUID = UUID(), kind: TrustedDaySystemDeliveryKind = .destination, targetID: String = "event", signature: String = "sig", expires: Date? = nil) -> TrustedDaySystemDeliveryCandidate { let target = ExactTargetIdentity(kind: .calendarEvent, opaqueID: targetID); return .init(id: id, kind: kind, exactTarget: target, evidenceSignature: signature, generatedAt: now.addingTimeInterval(-1), expiresAt: expires ?? now.addingTimeInterval(120), route: .exactReview(.init(proposalID: .init(rawValue: UUID()), exactTarget: target, evidenceSignature: signature))) }
    private func mounted(_ candidate: TrustedDaySystemDeliveryCandidate) -> TrustedDaySystemDeliveryMountedAuthority { TrustedDaySystemDeliveryFixtureMountedAuthorityIssuer.issue(.init(exactTarget: candidate.exactTarget, evidenceSignature: candidate.evidenceSignature, sourceIsCurrent: true, reviewRoute: candidate.route, recoveryRoute: candidate.route, validThrough: candidate.expiresAt.addingTimeInterval(1))) }
    private func logicalKey(_ candidate: TrustedDaySystemDeliveryCandidate) -> String { "\(candidate.kind.rawValue)|\(candidate.exactTarget.kind.rawValue)|\(candidate.exactTarget.opaqueID)" }
    private func utcMinute(_ date: Date) -> Int { var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .gmt; let components = calendar.dateComponents([.hour, .minute], from: date); return (components.hour ?? 0) * 60 + (components.minute ?? 0) }
}

@MainActor private final class DeliveryTransport: TrustedDaySystemDeliveryTransport {
    struct Scheduled: Sendable { let identifier: String; let title: String; let body: String; let userInfo: [String: String] }
    struct Snapshot: Sendable { let permissionQueries: Int; let authorizationRequests: Int; let schedules: [Scheduled]; let cancelled: [String] }
    private let shouldFailSchedule: Bool
    var permissionQueries = 0; var authorizationRequests = 0; var schedules: [Scheduled] = []; var cancelled: [String] = []
    init(shouldFailSchedule: Bool = false) { self.shouldFailSchedule = shouldFailSchedule }
    func permission() async -> TrustedDaySystemDeliveryPermission { permissionQueries += 1; return .authorized }
    func schedule(identifier: String, title: String, body: String, userInfo: [String: String], at _: Date) async throws { if shouldFailSchedule { throw DeliveryFailure.failed }; schedules.append(.init(identifier: identifier, title: title, body: body, userInfo: userInfo)) }
    func cancel(identifier: String) async { cancelled.append(identifier) }
    func snapshot() async -> Snapshot { .init(permissionQueries: permissionQueries, authorizationRequests: authorizationRequests, schedules: schedules, cancelled: cancelled) }
}

private enum DeliveryFailure: Error { case failed }
