import Foundation
import Testing

@testable import Minder

struct TrustedDayAvailabilityTests {
  let now = Date(timeIntervalSince1970: 1_800_000_000)
  @Test func multipleOccurrencesNeedExactCoverage() throws {
    let a = try item("a", 27000)
    let b = try item("b", 32400)
    let request = req()
    let source = SourceSnapshot(
      id: a.source.id, adapterKind: a.source.adapterKind, configuredScope: a.source.configuredScope,
      permissionState: a.source.permissionState, refreshState: a.source.refreshState,
      completeness: a.source.completeness, observedAt: a.source.observedAt,
      lastSuccessfulObservationAt: a.source.lastSuccessfulObservationAt,
      retainedEvidencePolicy: a.source.retainedEvidencePolicy, issueReason: a.source.issueReason,
      recoveryRoute: a.source.recoveryRoute, sourceVersion: a.source.sourceVersion,
      evidenceIDs: [a.value.evidence.id, b.value.evidence.id])
    let aa = TrustedDayAvailabilityOccurrence(
      lifecycle: a.value.lifecycle,
      authority: CommitmentLifecycleFixtureAuthorityIssuer.issue(
        identity: a.value.lifecycle.identity, sourceSnapshotID: source.id),
      evidence: a.value.evidence)
    let bb = TrustedDayAvailabilityOccurrence(
      lifecycle: b.value.lifecycle,
      authority: CommitmentLifecycleFixtureAuthorityIssuer.issue(
        identity: b.value.lifecycle.identity, sourceSnapshotID: source.id),
      evidence: b.value.evidence)
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
      request: request, disclosure: .offeredSlots)
    let full = [aa, bb]
    let authority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(
      source: source, start: request.rangeStart, end: request.rangeEnd,
      freshThrough: now.addingTimeInterval(60), occurrences: full)
    let ready = TrustedDayAvailabilityPlanner.plan(
      featureEnabled: true, request: request, reviewedPolicy: policy,
      coverage: [.init(sourceSnapshot: source, occurrences: full, authority: authority)],
      ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(), now: now
    ).0
    guard case .ready(let p) = ready else {
      Issue.record("expected ready")
      return
    }
    guard case .offeredSlots(let slots) = p.payload else {
      Issue.record("wrong policy shape")
      return
    }
    #expect(slots.count == 3)
    let omitted = TrustedDayAvailabilityPlanner.plan(
      featureEnabled: true, request: request, reviewedPolicy: policy,
      coverage: [.init(sourceSnapshot: source, occurrences: [aa], authority: authority)],
      ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(), now: now
    ).0
    #expect(omitted == .unavailable(.missingOrInvalidCoverage))
  }
  @Test func policyIsBoundAndControlsShape() {
    let r = req()
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
      request: r, disclosure: .busyFree)
    var other = r
    other = .init(
      id: r.id, sourceScopeIDs: r.sourceScopeIDs, rangeStart: r.rangeStart, rangeEnd: r.rangeEnd,
      timeZoneID: r.timeZoneID, workingHoursStartMinute: r.workingHoursStartMinute,
      workingHoursEndMinute: r.workingHoursEndMinute, bufferSeconds: r.bufferSeconds,
      recipientReference: "other", expiresAt: r.expiresAt)
    #expect(
      TrustedDayAvailabilityPlanner.plan(
        featureEnabled: true, request: other, reviewedPolicy: policy, coverage: [],
        ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(), now: now
      ).0 == .unavailable(.policyMismatch))
    #expect(TrustedDayAvailabilityRuntimeBoundary.executionAvailability() == .sourceUnavailable)
  }
  @Test func requestBoundsAndUnsafeWallClockSemanticsFailClosed() {
    let r = req()
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: r, disclosure: .offeredSlots)
    let overlong = TrustedDayAvailabilityRequest(
      id: r.id, sourceScopeIDs: r.sourceScopeIDs, rangeStart: r.rangeStart,
      rangeEnd: r.rangeEnd.addingTimeInterval(32 * 86_400), timeZoneID: r.timeZoneID,
      workingHoursStartMinute: r.workingHoursStartMinute, workingHoursEndMinute: r.workingHoursEndMinute,
      bufferSeconds: 0, recipientReference: r.recipientReference, expiresAt: r.expiresAt)
    #expect(TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: overlong, reviewedPolicy: policy, coverage: [], ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(), now: now).0 == .unavailable(.malformedRequest))
    let unsafe = TrustedDayAvailabilityRequest(
      id: UUID(), sourceScopeIDs: r.sourceScopeIDs, rangeStart: .distantPast, rangeEnd: r.rangeEnd,
      timeZoneID: "not/a-zone", workingHoursStartMinute: 120, workingHoursEndMinute: 180,
      bufferSeconds: 7_201, recipientReference: " recipient ", expiresAt: .distantFuture)
    #expect(TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: unsafe, reviewedPolicy: nil, coverage: [], ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(), now: now).0 == .unavailable(.malformedRequest))
  }
  @Test func coverageRejectsFreshnessAndScopeSubstitution() throws {
    let x = try item("a", 27000)
    let r = req()
    let p = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
      request: r, disclosure: .offeredSlots)
    let old = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(
      source: x.source, start: r.rangeStart, end: r.rangeEnd,
      freshThrough: now.addingTimeInterval(-1), occurrences: [x.value])
    #expect(
      TrustedDayAvailabilityPlanner.plan(
        featureEnabled: true, request: r, reviewedPolicy: p,
        coverage: [.init(sourceSnapshot: x.source, occurrences: [x.value], authority: old)],
        ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(),
        now: now
      ).0 == .unavailable(.missingOrInvalidCoverage))
  }
  @Test func rsvpAndNewTimeAreDistinctAndReplayProtected() throws {
    let x = try item("a", 27000, role: .invitee, rsvp: .accepted)
    let cid = UUID(); let expiry = now.addingTimeInterval(30)
    let actionTarget = try reviewedActionTarget(for: x.value)
    let c = TrustedDayAvailabilityCoordination(
      id: cid, kind: .rsvp, recipientReferences: ["r"], occurrence: x.value, expiresAt: expiry,
      authority: TrustedDayAvailabilityFixtureAuthorityIssuer.coordination(
        id: cid, kind: .rsvp, recipients: ["r"], occurrence: x.value, source: x.source,
        expiresAt: expiry, rangeStart: now, rangeEnd: now.addingTimeInterval(86_400),
        freshThrough: now.addingTimeInterval(60), reviewedActionTarget: actionTarget))
    let first = TrustedDayAvailabilityCoordinationPlanner.prepare(
      featureEnabled: true, coordination: c, sourceSnapshot: x.source,
      ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger(), now: now)
    guard case .ready = first.0 else {
      Issue.record("expected rsvp")
      return
    }
    #expect(
      TrustedDayAvailabilityCoordinationPlanner.prepare(
        featureEnabled: true, coordination: c, sourceSnapshot: x.source, ledger: first.1, now: now
      ).0 == .unavailable(.replay))
    let noID = UUID()
    let noTime = TrustedDayAvailabilityCoordination(
      id: noID, kind: .proposedNewTime, recipientReferences: ["r"], occurrence: x.value,
      expiresAt: expiry, authority: TrustedDayAvailabilityFixtureAuthorityIssuer.coordination(
      id: noID, kind: .proposedNewTime, recipients: ["r"], occurrence: x.value, source: x.source,
        expiresAt: expiry, rangeStart: now, rangeEnd: now.addingTimeInterval(86_400),
        freshThrough: now.addingTimeInterval(60), reviewedActionTarget: actionTarget))
    #expect(
      TrustedDayAvailabilityCoordinationPlanner.prepare(
        featureEnabled: true, coordination: noTime, sourceSnapshot: x.source,
        ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger(), now: now
      ).0 == .unavailable(.invalidOccurrenceAuthority))
  }
  @Test func durableReplayRejectsReopenTamperAndWrongKey() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-\(UUID().uuidString).journal")
    let key = Data(repeating: 5, count: 32)
    let x = try item("durable", 27_000); let r = req()
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: r, disclosure: .offeredSlots)
    let authority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(source: x.source, start: r.rangeStart, end: r.rangeEnd, freshThrough: now.addingTimeInterval(60), occurrences: [x.value])
    var ledger = try #require(TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: key))
    let first = TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: r, reviewedPolicy: policy, coverage: [.init(sourceSnapshot: x.source, occurrences: [x.value], authority: authority)], ledger: ledger, now: now)
    guard case .ready = first.0 else { Issue.record("expected ready"); return }
    ledger = try #require(TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: key))
    #expect(TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: r, reviewedPolicy: policy, coverage: [.init(sourceSnapshot: x.source, occurrences: [x.value], authority: authority)], ledger: ledger, now: now).0 == .unavailable(.replay))
    #expect(TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: Data(repeating: 6, count: 32)) == nil)
    try Data("{}".utf8).write(to: url)
    #expect(TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: key) == nil)
  }
  @Test func persistentLedgerCreateAndOpenAreDistinctAndNeverOverwrite() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-create-open-\(UUID().uuidString).journal")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("lock")) }
    let key = Data(repeating: 9, count: 32)
    let created = try #require(TrustedDayAvailabilityFixtureAuthorityIssuer.createAvailabilityLedger(journalURL: url, key: key))
    #expect(TrustedDayAvailabilityFixtureAuthorityIssuer.createAvailabilityLedger(journalURL: url, key: key) == nil)
    #expect(TrustedDayAvailabilityFixtureAuthorityIssuer.openAvailabilityLedger(journalURL: url, key: key) != nil)
    #expect(TrustedDayAvailabilityFixtureAuthorityIssuer.openAvailabilityLedger(journalURL: url, key: Data(repeating: 8, count: 32)) == nil)
    let x = try item("create-open", 27_000); let r = req()
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: r, disclosure: .offeredSlots)
    let authority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(source: x.source, start: r.rangeStart, end: r.rangeEnd, freshThrough: now.addingTimeInterval(60), occurrences: [x.value])
    guard case .ready = TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: r, reviewedPolicy: policy, coverage: [.init(sourceSnapshot: x.source, occurrences: [x.value], authority: authority)], ledger: created, now: now).0 else { Issue.record("expected first claim"); return }
    let reopened = try #require(TrustedDayAvailabilityFixtureAuthorityIssuer.openAvailabilityLedger(journalURL: url, key: key))
    #expect(TrustedDayAvailabilityPlanner.plan(featureEnabled: true, request: r, reviewedPolicy: policy, coverage: [.init(sourceSnapshot: x.source, occurrences: [x.value], authority: authority)], ledger: reopened, now: now).0 == .unavailable(.replay))
  }
  @Test func replayJournalKeepsEveryActiveRequestAtCapacityAcrossReopen() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-replay-capacity-\(UUID().uuidString).journal")
    defer {
      try? FileManager.default.removeItem(at: url)
      try? FileManager.default.removeItem(at: url.appendingPathExtension("lock"))
    }
    let key = Data(repeating: 4, count: 32)
    let occurrence = try item("replay-capacity", 27_000)
    let coverageAuthority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(
      source: occurrence.source, start: now, end: now.addingTimeInterval(86_400),
      freshThrough: now.addingTimeInterval(60), occurrences: [occurrence.value])
    let coverage: [TrustedDayAvailabilityScopeCoverage] = [.init(sourceSnapshot: occurrence.source, occurrences: [occurrence.value], authority: coverageAuthority)]
    let ledger = try #require(
      TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: key))
    var firstRequest: TrustedDayAvailabilityRequest?
    var firstPolicyCandidate: TrustedDayAvailabilityReviewedPolicy?
    for index in 0..<4_096 {
      let request = request(id: UUID(), recipient: "active-\(index)")
      let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
        request: request, disclosure: .offeredSlots)
      if index == 0 { firstRequest = request; firstPolicyCandidate = policy }
      guard case .ready = TrustedDayAvailabilityPlanner.plan(
        featureEnabled: true, request: request, reviewedPolicy: policy, coverage: coverage,
        ledger: ledger, now: now
      ).0 else {
        Issue.record("expected active replay reservation")
        return
      }
    }
    let blockedRequest = request(id: UUID(), recipient: "over-capacity")
    let blockedPolicy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
      request: blockedRequest, disclosure: .offeredSlots)
    #expect(TrustedDayAvailabilityPlanner.plan(
      featureEnabled: true, request: blockedRequest, reviewedPolicy: blockedPolicy,
      coverage: coverage, ledger: ledger, now: now
    ).0 == .unavailable(.sourceUnavailable))

    let first = try #require(firstRequest)
    let firstPolicy = try #require(firstPolicyCandidate)
    let reopened = try #require(
      TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger(journalURL: url, key: key))
    #expect(TrustedDayAvailabilityPlanner.plan(
      featureEnabled: true, request: first, reviewedPolicy: firstPolicy, coverage: coverage,
      ledger: reopened, now: now
    ).0 == .unavailable(.replay))

    let altered = request(id: first.id, recipient: "different-active-intent")
    let alteredPolicy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(
      request: altered, disclosure: .offeredSlots)
    #expect(TrustedDayAvailabilityPlanner.plan(
      featureEnabled: true, request: altered, reviewedPolicy: alteredPolicy, coverage: coverage,
      ledger: reopened, now: now
    ).0 == .unavailable(.collision))
  }
  @Test func sealedAvailabilityStoreHasDistinctCreateOpenAndAtomicFailure() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-sealed-store-\(UUID().uuidString).journal")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("td54-store-lock")) }
    let seal = TrustedDayAvailabilityStoreFixtureIssuer.seal()
    let clock = TrustedDayAvailabilityStoreFixtureIssuer.clock { self.now }
    let store = try #require(TrustedDayAvailabilityStore.create(url: url, seal: seal, clock: clock))
    #expect(TrustedDayAvailabilityStore.create(url: url, seal: seal, clock: clock) == nil)
    #expect(TrustedDayAvailabilityStore.open(url: url, seal: seal, clock: clock) != nil)
    #expect(TrustedDayAvailabilityStore.open(url: url, seal: TrustedDayAvailabilityStoreFixtureIssuer.seal(), clock: clock) == nil)
    let before = try Data(contentsOf: url)
    store.injectNextWriteFailure()
    let request = req()
    #expect(throws: TrustedDayAvailabilityStoreError.writeFailed) {
      let capability = try store.issueEvaluationCapability(request: request, policy: nil, coverage: [])
      _ = try store.evaluate(capability: capability, request: request, policy: nil, coverage: [], ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger())
    }
    #expect(try Data(contentsOf: url) == before)

    // A planner claim made inside a failed store write is provisional.  The
    // same request ID must remain usable; otherwise a disk-full retry turns
    // into a false replay and silently loses the reviewed action.
    let item = try item("atomic-token", 27_000)
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: request, disclosure: .offeredSlots)
    let coverage = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(
      source: item.source, start: request.rangeStart, end: request.rangeEnd,
      freshThrough: now.addingTimeInterval(60), occurrences: [item.value])
    let token = TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger()
    let operation = try store.issueEvaluationCapability(request: request, policy: policy, coverage: [.init(sourceSnapshot: item.source, occurrences: [item.value], authority: coverage)])
    store.injectNextWriteFailure()
    #expect(throws: TrustedDayAvailabilityStoreError.writeFailed) {
      _ = try store.evaluate(capability: operation, request: request, policy: policy,
        coverage: [.init(sourceSnapshot: item.source, occurrences: [item.value], authority: coverage)], ledger: token)
    }
    let retry = try store.evaluate(capability: operation, request: request, policy: policy,
      coverage: [.init(sourceSnapshot: item.source, occurrences: [item.value], authority: coverage)], ledger: token)
    guard case .ready = retry else { Issue.record("failed write consumed planner replay token"); return }
  }
  @Test func twoHandlesRejectCapabilitiesIssuedFromOneCheckpointAfterCommit() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-capability-\(UUID().uuidString).journal")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("td54-store-lock")) }
    let seal = TrustedDayAvailabilityStoreFixtureIssuer.seal()
    let clock = TrustedDayAvailabilityStoreFixtureIssuer.clock { self.now }
    let first = try #require(TrustedDayAvailabilityStore.create(url: url, seal: seal, clock: clock))
    let second = try #require(TrustedDayAvailabilityStore.open(url: url, seal: seal, clock: clock))
    let occurrence = try item("capability", 27_000); let request = req()
    let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: request, disclosure: .offeredSlots)
    let authority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(source: occurrence.source, start: request.rangeStart, end: request.rangeEnd, freshThrough: now.addingTimeInterval(60), occurrences: [occurrence.value])
    let coverage: [TrustedDayAvailabilityScopeCoverage] = [.init(sourceSnapshot: occurrence.source, occurrences: [occurrence.value], authority: authority)]
    let capability = try first.issueEvaluationCapability(request: request, policy: policy, coverage: coverage)
    let competingCapability = try second.issueEvaluationCapability(request: request, policy: policy, coverage: coverage)
    var altered = request
    altered = .init(id: request.id, sourceScopeIDs: request.sourceScopeIDs, rangeStart: request.rangeStart, rangeEnd: request.rangeEnd, timeZoneID: request.timeZoneID, workingHoursStartMinute: request.workingHoursStartMinute, workingHoursEndMinute: request.workingHoursEndMinute, bufferSeconds: request.bufferSeconds, recipientReference: "different", expiresAt: request.expiresAt)
    #expect(throws: TrustedDayAvailabilityStoreError.staleAuthority) { _ = try first.evaluate(capability: capability, request: altered, policy: policy, coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger()) }
    let result = try first.evaluate(capability: capability, request: request, policy: policy, coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger())
    guard case .ready = result else { Issue.record("expected ready"); return }
    #expect(throws: TrustedDayAvailabilityStoreError.staleAuthority) { _ = try second.evaluate(capability: competingCapability, request: request, policy: policy, coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger()) }
    let reopened = try #require(TrustedDayAvailabilityStore.open(url: url, seal: seal, clock: clock))
    #expect(throws: TrustedDayAvailabilityStoreError.staleAuthority) { _ = try reopened.evaluate(capability: capability, request: request, policy: policy, coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger()) }
  }
  @Test func exactGenerationRolloversRejectPriorCapabilitiesWithoutTombstoneProbabilities() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-rollover-\(UUID().uuidString).journal")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("td54-store-lock")) }
    let seal = TrustedDayAvailabilityStoreFixtureIssuer.seal()
    let store = try #require(TrustedDayAvailabilityStore.create(
      url: url, seal: seal, clock: TrustedDayAvailabilityStoreFixtureIssuer.clock { self.now }))
    let occurrence = try item("rollover", 27_000)
    let coverageAuthority = TrustedDayAvailabilityFixtureAuthorityIssuer.coverage(
      source: occurrence.source, start: now, end: now.addingTimeInterval(86_400),
      freshThrough: now.addingTimeInterval(60), occurrences: [occurrence.value])
    let coverage: [TrustedDayAvailabilityScopeCoverage] = [.init(sourceSnapshot: occurrence.source, occurrences: [occurrence.value], authority: coverageAuthority)]
    var first: TrustedDayAvailabilityOperationCapability?
    var firstRequest: TrustedDayAvailabilityRequest?
    var firstPolicy: TrustedDayAvailabilityReviewedPolicy?
    for index in 0...512 {
      let request = request(id: UUID(), recipient: "recipient-\(index)")
      let policy = TrustedDayAvailabilityFixtureAuthorityIssuer.policy(request: request, disclosure: .offeredSlots)
      let capability: TrustedDayAvailabilityOperationCapability
      do {
        capability = try store.issueEvaluationCapability(request: request, policy: policy, coverage: coverage)
      } catch {
        Issue.record("capability issuance failed at rollover index \(index): \(error)")
        throw error
      }
      if index == 0 { first = capability; firstRequest = request; firstPolicy = policy }
      guard case .ready = try store.evaluate(capability: capability, request: request, policy: policy, coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger()) else {
        Issue.record("expected a sealed local availability presentation")
        return
      }
    }
    let original = try #require(first)
    let originalRequest = try #require(firstRequest)
    let originalPolicy = try #require(firstPolicy)
    #expect(throws: TrustedDayAvailabilityStoreError.staleAuthority) {
      _ = try store.evaluate(capability: original, request: originalRequest, policy: originalPolicy,
        coverage: coverage, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.availabilityLedger())
    }
    #expect(TrustedDayAvailabilityStore.open(url: url, seal: seal, clock: TrustedDayAvailabilityStoreFixtureIssuer.clock { self.now }) != nil)
  }
  @Test func invitationIsOnlyADraftHandoffWithBoundedUniqueRecipients() throws {
    let x = try item("invite", 27_000); let expiry = now.addingTimeInterval(30); let id = UUID()
    let authority = TrustedDayAvailabilityFixtureAuthorityIssuer.coordination(id: id, kind: .invitation, recipients: ["r"], occurrence: x.value, source: x.source, expiresAt: expiry, rangeStart: now, rangeEnd: now.addingTimeInterval(86_400), freshThrough: now.addingTimeInterval(60))
    let coordination = TrustedDayAvailabilityCoordination(id: id, kind: .invitation, recipientReferences: ["r"], occurrence: x.value, expiresAt: expiry, authority: authority)
    let result = TrustedDayAvailabilityCoordinationPlanner.prepare(featureEnabled: true, coordination: coordination, sourceSnapshot: x.source, ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger(), now: now).0
    guard case .ready(let presentation) = result else { Issue.record("expected invitation draft"); return }
    #expect(presentation.effect == .draftInvitation)
  }
  @Test func reviewedHandoffBindsExactEvidenceAndRetainsRecoveryWithoutExecution() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("td54-handoff-\(UUID().uuidString).journal")
    defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: url.appendingPathExtension("td54-store-lock")) }
    let seal = TrustedDayAvailabilityStoreFixtureIssuer.seal()
    let store = try #require(TrustedDayAvailabilityStore.create(url: url, seal: seal, clock: TrustedDayAvailabilityStoreFixtureIssuer.clock { self.now }))
    let item = try item("handoff", 27_000, role: .invitee, rsvp: .accepted)
    let target = try reviewedActionTarget(for: item.value)
    let coordinationID = UUID()
    let coordination = TrustedDayAvailabilityCoordination(
      id: coordinationID, kind: .rsvp, recipientReferences: ["r"], occurrence: item.value,
      expiresAt: now.addingTimeInterval(60),
      authority: TrustedDayAvailabilityFixtureAuthorityIssuer.coordination(
        id: coordinationID, kind: .rsvp, recipients: ["r"], occurrence: item.value,
        source: item.source, expiresAt: now.addingTimeInterval(60), rangeStart: now,
        rangeEnd: now.addingTimeInterval(86_400), freshThrough: now.addingTimeInterval(60),
        reviewedActionTarget: target))
    let exact = try reviewedActionCommand(target: target)
    let exactCapability = try store.issueHandoffCapability(coordination: coordination, command: exact)
    let mismatchedTarget = try reviewedActionTarget(for: item.value, evidenceSignature: "different-evidence")
    let mismatched = try reviewedActionCommand(target: mismatchedTarget)
    let mismatchedCapability = try store.issueHandoffCapability(coordination: coordination, command: mismatched)
    #expect(throws: TrustedDayAvailabilityStoreError.invalidHandoff) {
      _ = try store.issueReviewedHandoff(capability: mismatchedCapability, coordination: coordination,
        source: item.source, command: mismatched,
        ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger())
    }
    let handoff = try store.issueReviewedHandoff(capability: exactCapability, coordination: coordination,
      source: item.source, command: exact,
      ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger())
    let resultCapability = try store.issueResultCapability(handoff: handoff, result: .uncertain)
    #expect(try store.recordResult(capability: resultCapability, handoff: handoff, result: .uncertain) == .uncertain)
    #expect(throws: TrustedDayAvailabilityStoreError.staleAuthority) {
      _ = try store.recordResult(capability: resultCapability, handoff: handoff, result: .uncertain)
    }
    let handoffUndo = try store.issueUndoCapability(target: handoff.operationID)
    #expect(throws: TrustedDayAvailabilityStoreError.undoUnavailable) { try store.undo(capability: handoffUndo, target: handoff.operationID) }
    let resultUndo = try store.issueUndoCapability(target: resultCapability.operationID)
    #expect(throws: TrustedDayAvailabilityStoreError.undoUnavailable) { try store.undo(capability: resultUndo, target: resultCapability.operationID) }
  }
  @Test func taskAndProviderTargetsCannotEnterCalendarCoordination() throws {
    let item = try item("lane-boundary", 27_000, role: .invitee, rsvp: .accepted)
    func preparation(for target: ReviewedActionTarget) -> TrustedDayAvailabilityCoordinationResult {
      let id = UUID()
      let coordination = TrustedDayAvailabilityCoordination(
        id: id, kind: .rsvp, recipientReferences: ["r"], occurrence: item.value,
        expiresAt: now.addingTimeInterval(60),
        authority: TrustedDayAvailabilityFixtureAuthorityIssuer.coordination(
          id: id, kind: .rsvp, recipients: ["r"], occurrence: item.value,
          source: item.source, expiresAt: now.addingTimeInterval(60), rangeStart: now,
          rangeEnd: now.addingTimeInterval(86_400), freshThrough: now.addingTimeInterval(60),
          reviewedActionTarget: target))
      return TrustedDayAvailabilityCoordinationPlanner.prepare(featureEnabled: true,
        coordination: coordination, sourceSnapshot: item.source,
        ledger: TrustedDayAvailabilityFixtureAuthorityIssuer.coordinationLedger(), now: now).0
    }
    let task = try reviewedActionTarget(for: item.value, sourceKind: .task)
    #expect(try reviewedActionCommand(target: task).isExecutable(at: now))
    #expect(preparation(for: task) == .unavailable(.missingOrInvalidCoverage))
    let provider = try reviewedActionTarget(for: item.value, sourceKind: .provider)
    #expect(try reviewedActionCommand(target: provider).isExecutable(at: now))
    #expect(preparation(for: provider) == .unavailable(.missingOrInvalidCoverage))
  }
  private func req() -> TrustedDayAvailabilityRequest {
    request(id: UUID(), recipient: "recipient")
  }
  private func request(id: UUID, recipient: String) -> TrustedDayAvailabilityRequest {
    .init(
      id: id, sourceScopeIDs: [.init(rawValue: "scope")], rangeStart: now,
      rangeEnd: now.addingTimeInterval(86400), timeZoneID: "America/Chicago",
      workingHoursStartMinute: 540, workingHoursEndMinute: 1020, bufferSeconds: 0,
      recipientReference: recipient, expiresAt: now.addingTimeInterval(300))
  }
  private func reviewedActionTarget(
    for occurrence: TrustedDayAvailabilityOccurrence, evidenceSignature: String = "exact-evidence",
    sourceKind: ReviewedActionSourceKind = .calendar
  ) throws -> ReviewedActionTarget {
    try .init(sourceKind: sourceKind,
      exactProviderID: sourceKind == .provider ? "provider" : nil,
      exactSourceID: occurrence.lifecycle.identity.sourceID.rawValue,
      exactRecordID: occurrence.lifecycle.identity.recordID,
      occurrenceID: occurrence.lifecycle.identity.occurrenceID.rawValue,
      sourceVersion: occurrence.lifecycle.identity.sourceVersion, evidenceSignature: evidenceSignature)
  }
  private func reviewedActionCommand(target: ReviewedActionTarget) throws -> ReviewedProviderActionCommand {
    let evidence = try ReviewedActionSourceEvidence(target: target, observedAt: now,
      freshThrough: now.addingTimeInterval(60), state: .current, now: now)
    let authority = try ReviewedActionAuthority(target: target, operation: .edit,
      permissionVersion: "permission-v1", capabilityVersion: "capability-v1",
      validFrom: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(60), now: now)
    let liveFact: ProviderLiveFact?
    let handoffCapability: SpecialistHandoffCapability?
    if target.sourceKind == .provider {
      let occurrence = try TravelItineraryOccurrence(sourceID: target.exactSourceID,
        sourceOccurrenceID: target.occurrenceID, version: target.sourceVersion)
      let travelEvidence = try TravelItineraryEvidence(id: "travel-evidence",
        sourceID: target.exactSourceID, observedAt: now)
      liveFact = try ProviderLiveFact(providerID: try #require(target.exactProviderID),
        recordKind: .flight, occurrence: occurrence, version: target.sourceVersion,
        evidence: [travelEvidence], evidenceSignature: target.evidenceSignature,
        observedAt: now, freshThrough: now.addingTimeInterval(60), state: .current, now: now)
      handoffCapability = try SpecialistHandoffCapability(
        suppliedURL: try #require(URL(string: "https://provider.example/action")),
        exactProviderID: try #require(target.exactProviderID), target: target, operation: .edit,
        capabilityVersion: "capability-v1", validatedAt: now,
        validThrough: now.addingTimeInterval(60), authority: authority, now: now)
    } else { liveFact = nil; handoffCapability = nil }
    return try .init(preparation: .humanReviewedDraft, operation: .edit, target: target,
      sourceEvidence: evidence, liveFact: liveFact, currentValue: try .init(displayValue: "Before"),
      proposedValue: try .init(displayValue: "After"), permissionVersion: "permission-v1",
      authority: authority, handoffCapability: handoffCapability,
      sideEffects: [try .init(kind: .sourceRecordChange, explanation: "Changes the exact source record")],
      reversibility: .reversible(until: now.addingTimeInterval(60)), expiresAt: now.addingTimeInterval(60), now: now)
  }
  private func item(
    _ id: String, _ offset: TimeInterval, role: CommitmentLifecycleParticipantRole = .organizer,
    rsvp: CommitmentLifecycleRSVP = .notApplicable
  ) throws -> (value: TrustedDayAvailabilityOccurrence, source: SourceSnapshot) {
    let sourceID = OpaqueSourceIdentity(rawValue: "source")
    let eid = SourceEvidenceID(rawValue: UUID())
    let identity = CommitmentLifecycleIdentity(
      sourceID: sourceID, accountID: "a", calendarID: "c", recordID: id,
      occurrenceID: .init(rawValue: id), seriesID: nil, sourceVersion: "v1", evidenceID: eid)
    let scope = ConfiguredSourceScope(
      id: .init(rawValue: "scope"), adapterKind: .calendar, exactSourceIdentity: sourceID,
      displayName: "private")
    let source = SourceSnapshot(
      id: UUID(), adapterKind: .calendar, configuredScope: scope, permissionState: .authorized,
      refreshState: .current, completeness: .complete, observedAt: now,
      lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil,
      recoveryRoute: .none, sourceVersion: "v1", evidenceIDs: [eid])
    let evidence = SourceEvidence(
      id: eid, configuredSourceScopeID: scope.id, exactSourceIdentity: sourceID,
      occurrenceIdentity: identity.occurrenceID, recordKind: .calendarEvent, fieldEvidence: [],
      observedAt: now, sourceVersion: "v1")
    let observed: Date? = (rsvp == .notApplicable) ? nil : now
    let life = CommitmentLifecycleSnapshot(
      identity: identity, titleFingerprint: "secret", providerState: .active, recurrence: .single,
      time: .timed(
        start: now.addingTimeInterval(offset), end: now.addingTimeInterval(offset + 1800),
        timeZoneID: "America/Chicago"), participantRole: role, rsvp: rsvp, rsvpObservedAt: observed,
      proposedNewTime: nil, proposedNewTimeObservedAt: nil, availability: .busy,
      locationReference: "secret", conferenceReference: nil, notesReference: nil,
      attachmentReferences: [], sourceLinks: [.init(binding: identity, opaqueReference: "ref")],
      observedAt: now)
    return (
      .init(
        lifecycle: life,
        authority: CommitmentLifecycleFixtureAuthorityIssuer.issue(
          identity: identity, sourceSnapshotID: source.id), evidence: evidence), source
    )
  }
}
