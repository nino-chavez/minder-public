import CryptoKit
import Foundation
import Testing
@testable import Minder

@Suite(.serialized)
struct TrustedDayOfflineContinuityTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func rendersOnlyExactAuthorizedUnexpiredProvenance() throws {
        let input = fixture([source("work", "Work"), source("family", "Family", permission: .revoked), source("trip", "All", expiry: now)])
        let checkpoint = try checkpoint(input)
        #expect(try projection(checkpoint, kind: .today).values.map(\.exactTargetID) == ["target-work"])
        #expect(OfflineContinuityEvaluator.authority(.semanticRetrieval) == .denied)
    }

    @Test func rejectsMalformedSourcePayloadOrdinalAndFuture() throws {
        let future = fixture([source("work", "Work", observed: now.addingTimeInterval(1))])
        #expect(throws: OfflineContinuityError.malformed) { try checkpoint(future) }
        let duplicateOrdinal = OfflineContinuityCheckpointInput(contractCommit: "commit", createdAt: now, sources: [source("work", "Work")], payloads: OfflineContinuityProjectionKind.allCases.map { kind in
            .init(kind: kind, scopeID: "All", values: [value("work", "Work", ordinal: 0), value("work", "Work", target: "another", ordinal: 0)])
        })
        #expect(throws: OfflineContinuityError.malformed) { try checkpoint(duplicateOrdinal) }
    }

    @Test func storeFailsClosedForCorruptWrongKeyAndMissingReopen() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        let first = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(first.save(try checkpoint(fixture([source("work", "Work")]))))
        #expect(OfflineContinuityStore(url: url, seal: OfflineContinuityFixturePersistenceIssuer.issue(), mode: .open) == nil)
        try Data("corrupt".utf8).write(to: url)
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .open) == nil)
        let newURL = temporaryURL(); defer { try? FileManager.default.removeItem(at: newURL) }
        let empty = try #require(OfflineContinuityStore(url: newURL, seal: seal, mode: .create))
        try Data("{}".utf8).write(to: newURL)
        #expect(empty.queuedRead() == .corrupt)
    }

    @Test func authenticatedSchemaAndMalformedStateStillFailClosed() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(store.save(try checkpoint(fixture([source("work", "Work")]))))
        try OfflineContinuityFixtureCorruptor.substituteSchema(url: url, seal: seal)
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .open) == nil)
        try OfflineContinuityFixtureCorruptor.writeMalformedState(url: url, seal: seal)
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .open) == nil)
    }

    @Test func queueRelauchReplayCorrectionDiscardAndCollisionAreDurable() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let cp = try checkpoint(fixture([source("work", "Work")]))
        let first = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now))); #expect(first.save(cp))
        let create = intent(.createDraft, target: "target-work", text: String(repeating: "x", count: 4096), checkpoint: cp.canonicalDigest)
        #expect(first.enqueue(create, now: now) == .queued)
        let second = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now))); #expect(second.enqueue(create, now: now) == .replay)
        #expect(second.enqueue(intent(.createDraft, id: create.id, target: "target-work", text: "changed", checkpoint: cp.canonicalDigest), now: now) == .collision)
        let edit = intent(.editDraft, target: "target-work", text: "edited", correction: create.id, checkpoint: cp.canonicalDigest)
        #expect(second.enqueue(edit, now: now) == .superseded)
        let third = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now))); #expect(queued(third).map(\.id) == [edit.id])
        let discard = intent(.discardDraft, target: "target-work", text: "discard", correction: edit.id, checkpoint: cp.canonicalDigest)
        #expect(third.enqueue(discard, now: now) == .superseded)
        #expect(queued(third).isEmpty)
    }

    @Test func persistenceFailureRollsBackMemoryAndDiskThenRecovers() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let cp = try checkpoint(fixture([source("work", "Work")]))
        let writer = OfflineContinuityFixturePersistenceWriter()
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now), writer: writer)); #expect(store.save(cp))
        let bytesBefore = try Data(contentsOf: url)
        let draft = intent(.createDraft, target: "target-work", text: "draft", checkpoint: cp.canonicalDigest)
        writer.setFailing(true)
        #expect(store.enqueue(draft, now: now) == .rejected)
        #expect(queued(store).isEmpty)
        #expect(try Data(contentsOf: url) == bytesBefore)
        let reopened = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now))); #expect(queued(reopened).isEmpty)
        writer.setFailing(false)
        #expect(store.enqueue(draft, now: now) == .queued)
    }

    @Test func canonicalAuthenticatedBytesSurviveReopenAndReceiptHistory() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let cp = try checkpoint(fixture([source("work", "Work")]))
        let first = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now))); #expect(first.save(cp))
        let create = intent(.createDraft, target: "target-work", text: "draft", checkpoint: cp.canonicalDigest)
        #expect(first.enqueue(create, now: now) == .queued)
        let edit = intent(.editDraft, target: "target-work", text: "edited", correction: create.id, checkpoint: cp.canonicalDigest)
        #expect(first.enqueue(edit, now: now) == .superseded)
        let discard = intent(.discardDraft, target: "target-work", text: "discard", correction: edit.id, checkpoint: cp.canonicalDigest)
        #expect(first.enqueue(discard, now: now) == .superseded)
        let bytes = try Data(contentsOf: url)
        let reopened = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)))
        #expect(reopened.fixturePersistedBytes() == bytes)
        #expect(reopened.enqueue(create, now: now) == .replay)
        #expect(reopened.enqueue(intent(.createDraft, id: create.id, target: "target-work", text: "other", checkpoint: cp.canonicalDigest), now: now) == .collision)
    }

    @Test func creationReservesOneSealedFileAndRenderingFailsClosedForInvalidTimeOrDigest() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let resultLock = NSLock(); var winners = 0
        DispatchQueue.concurrentPerform(iterations: 2) { _ in
            if OfflineContinuityStore(url: url, seal: seal, mode: .create) != nil { resultLock.lock(); winners += 1; resultLock.unlock() }
        }
        #expect(winners == 1)
        let cp = try checkpoint(fixture([source("work", "Work")]))
        if case .corrupt = evaluate(cp, kind: .today, clock: OfflineContinuityFixtureClock(now.addingTimeInterval(-1))) {} else { Issue.record("future checkpoint must not render") }
        let json = try JSONEncoder().encode(cp)
        var object = try #require(JSONSerialization.jsonObject(with: json) as? [String: Any]); object["canonicalDigest"] = String(repeating: "0", count: 64)
        let fabricated = try JSONDecoder().decode(OfflineContinuityCheckpoint.self, from: JSONSerialization.data(withJSONObject: object))
        if case .corrupt = evaluate(fabricated, kind: .today, clock: OfflineContinuityFixtureClock(now)) {} else { Issue.record("fabricated checkpoint must not render") }
    }

    @Test func allWorkFamilyAndTripRenderAndReconnectFromStore() throws {
        let sources = [source("all", "All"), source("work", "Work"), source("family", "Family"), source("trip", "Trip")]
        let cp = try checkpoint(fixture(sources)); let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now))); #expect(store.save(cp))
        for kind in OfflineContinuityProjectionKind.allCases { #expect(try projection(cp, kind: kind).values.count == 4) }
        let upstream = [reconnect("all", "All", changed: []), reconnect("work", "Work", changed: []), reconnect("family", "Family", changed: []), reconnect("trip", "Trip", changed: [])]
        if case .unchanged = store.reconnect(upstream: upstream, now: now) {} else { Issue.record("all source scopes should reconnect unchanged") }
    }

    @Test func namedViewsNeverLeakAndAllAggregatesExactMembership() throws {
        let sources = [source("work", "Work"), source("family", "Family"), source("trip", "Trip")]
        let cp = try checkpoint(fixture(sources))
        guard case let .projection(work) = evaluate(cp, viewID: "Work", kind: .today, clock: OfflineContinuityFixtureClock(now)) else { throw OfflineContinuityError.corruptStore }
        #expect(work.values.map(\.exactTargetID) == ["target-work"])
        guard case let .projection(all) = evaluate(cp, viewID: "All", kind: .today, clock: OfflineContinuityFixtureClock(now)) else { throw OfflineContinuityError.corruptStore }
        #expect(Set(all.values.map(\.exactTargetID)) == ["target-work", "target-family", "target-trip"])
        #expect(evaluate(cp, viewID: "Missing", kind: .today, clock: OfflineContinuityFixtureClock(now)) == .corrupt)
    }

    @Test func namedViewsMaySelectArbitrarySourcesButAllIsTheExactUnion() throws {
        let sources = [source("personal", "Calendar"), source("shared", "Calendar"), source("trip", "Travel")]
        let base = fixture(sources)
        let all = try #require(base.views.first(where: { $0.viewID == "All" }))
        let workKeys = [OfflineContinuityCheckpointBuilder.key(sources[0]), OfflineContinuityCheckpointBuilder.key(sources[2])].sorted()
        let workPayloads = all.payloads.map { payload in OfflineContinuityProjectionPayload(kind: payload.kind, scopeID: "Work", values: payload.values.filter { workKeys.contains(OfflineContinuityCheckpointBuilder.key($0.provenance)) }) }
        let work = OfflineContinuityDayView(viewID: "Work", dayIdentity: all.dayIdentity, dayKind: .ordinary, memberSourceKeys: workKeys, payloads: workPayloads)
        let remaining = base.views.filter { $0.viewID != "Work" && $0.viewID != "All" }
        let input = OfflineContinuityCheckpointInput(contractCommit: base.contractCommit, createdAt: base.createdAt, sources: base.sources, payloads: all.payloads, views: [all, work] + remaining)
        let cp = try checkpoint(input)
        guard case let .projection(value) = evaluate(cp, viewID: "Work", kind: .today, clock: OfflineContinuityFixtureClock(now)) else { throw OfflineContinuityError.corruptStore }
        #expect(Set(value.values.map(\.exactTargetID)) == ["target-personal", "target-trip"])
        #expect(cp.views.map(\.dayIdentity).allSatisfy { $0 == "2027-01-15" })
    }

    @Test func rejectsContradictoryAllPayloadAndUsesExplicitTripKind() throws {
        let base = fixture([source("work", "Work"), source("family", "Family"), source("trip", "Trip")])
        let all = try #require(base.views.first(where: { $0.viewID == "All" }))
        let tripDayViews = base.views.map { OfflineContinuityDayView(viewID: $0.viewID, dayIdentity: $0.dayIdentity, dayKind: .trip, memberSourceKeys: $0.memberSourceKeys, payloads: $0.payloads) }
        let tripDay = try checkpoint(.init(contractCommit: base.contractCommit, createdAt: base.createdAt, sources: base.sources, payloads: all.payloads, views: tripDayViews))
        #expect(tripDay.views.allSatisfy { $0.dayKind == .trip })
        let contradiction = OfflineContinuityCheckpointInput(contractCommit: base.contractCommit, createdAt: base.createdAt, sources: base.sources, payloads: all.payloads.map { .init(kind: $0.kind, scopeID: "All", values: Array($0.values.dropLast())) }, views: base.views)
        #expect(throws: OfflineContinuityError.self) { try checkpoint(contradiction) }
    }

    @Test func rejectsDayKindDisagreementForOneDayIdentity() throws {
        let base = fixture([source("work", "Work"), source("family", "Family")])
        let mismatched = base.views.enumerated().map { index, view in
            OfflineContinuityDayView(viewID: view.viewID, dayIdentity: view.dayIdentity, dayKind: index == 0 ? .ordinary : .trip, memberSourceKeys: view.memberSourceKeys, payloads: view.payloads)
        }
        #expect(throws: OfflineContinuityError.self) { try checkpoint(.init(contractCommit: base.contractCommit, createdAt: base.createdAt, sources: base.sources, payloads: base.payloads, views: mismatched)) }
    }

    @Test func sealedFreshnessPolicyFailsClosedForWrongOrExpiredAuthority() throws {
        let cp = try checkpoint(fixture([source("work", "Work")]))
        let clock = OfflineContinuityFixtureClock(now)
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let wrongDigest = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), checkpointDigest: String(repeating: "a", count: 64))
        let wrongKeys = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), sourceKeys: ["other"])
        let badVersion = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), policyVersion: 0)
        let future = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(1), expiresAt: now.addingTimeInterval(60))
        let expired = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-60), expiresAt: now)
        for policy in [wrongDigest, wrongKeys, badVersion, future, expired] {
            guard case let .unavailable(markers) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("invalid freshness policy must not render values"); continue }
            #expect(markers.allSatisfy { $0.status == .stale })
        }
        #expect(OfflineContinuityRuntimeFreshnessAuthority.unavailable() == nil)
    }

    @Test func everyOfflineProjectionRequiresTheSealedReviewAuthority() throws {
        let cp = try checkpoint(fixture([source("work", "Work")]))
        let clock = OfflineContinuityFixtureClock(now)
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let freshness = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        for kind in OfflineContinuityProjectionKind.allCases {
            #expect(OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: kind, capacity: capacity, availability: nil, freshness: freshness, clock: clock) == .unavailable([]))
            if kind == .capacity {
                #expect(OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: kind, capacity: nil, availability: availability, freshness: freshness, clock: clock) == .unavailable([]))
            } else if case .projection = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: kind, capacity: capacity, availability: availability, freshness: freshness, clock: clock) {
                // Each non-capacity projection has now passed the same review gate.
            } else {
                Issue.record("reviewed projection should render: \(kind)")
            }
        }
    }

    @Test func deviceKeyCannotMintCapacityAvailabilityOrFreshnessAuthority() throws {
        OfflineContinuityRuntimeAuthority.resetForFixture()
        defer { OfflineContinuityRuntimeAuthority.resetForFixture() }
        let keys = FixtureRuntimeKeyStore()
        #expect(OfflineContinuityRuntimeAuthority.install(keyStore: keys))
        #expect(!OfflineContinuityRuntimeAuthority.install(keyStore: FixtureRuntimeKeyStore()))
        let input = fixture([source("work", "Work")])
        let authority = try #require(OfflineContinuityRuntimeAuthority.checkpointAuthority(for: input))
        let cp = try OfflineContinuityCheckpointBuilder.make(input: input, authority: authority, clock: OfflineContinuityFixtureClock(now))
        let seal = try #require(OfflineContinuityRuntimeAuthority.persistenceSeal())
        #expect(OfflineContinuityRuntimeCapacityAuthority.unavailable() == nil)
        #expect(OfflineContinuityRuntimeAvailabilityAuthority.unavailable() == nil)
        #expect(OfflineContinuityRuntimeFreshnessAuthority.unavailable() == nil)
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(store.save(cp))
        #expect(OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .relationships, capacity: nil, availability: nil, freshness: nil, clock: OfflineContinuityFixtureClock(now)) == .unavailable([]))
    }

    @Test func freshnessAuthorityRequiresTheExactCheckpointSourceSetAndWellOrderedFinitePolicy() throws {
        let cp = try checkpoint(fixture([source("work", "Work"), source("family", "Family")]))
        let clock = OfflineContinuityFixtureClock(now)
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let keys = Set(cp.sources.map(OfflineContinuityCheckpointBuilder.key))
        let subset = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), sourceKeys: Set(keys.dropFirst()))
        let superset = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), sourceKeys: keys.union(["extra"]))
        let negative = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: -1, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let unbounded = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: .infinity, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let reversed = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now, expiresAt: now)
        for policy in [subset, superset, negative, unbounded, reversed] {
            guard case let .unavailable(markers) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("invalid freshness policy must not render values"); continue }
            #expect(markers.allSatisfy { $0.status == .stale })
        }
    }

    @Test func evaluatorUsesOneInstantForAuthorityAndFreshnessBoundary() throws {
        let source = self.source("work", "Work", observed: now.addingTimeInterval(-60), expiry: now.addingTimeInterval(120))
        let cp = try checkpoint(fixture([source]))
        let clock = AdvancingClock(start: now, step: 1)
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120))
        let policy = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(120))
        guard case let .projection(result) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("one sampled instant keeps the exact boundary current"); return }
        #expect(result.sourceMarkers.first?.status == .current)
        #expect(clock.calls == 1)
    }

    @Test func failedInitialCreateLeavesNoHalfStoreAndASecondCreateCanPersist() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        let writer = OfflineContinuityFixturePersistenceWriter(); writer.setFailing(true)
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now), writer: writer) == nil)
        #expect(!FileManager.default.fileExists(atPath: url.path))
        writer.setFailing(false)
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now), writer: writer))
        #expect(store.save(try checkpoint(fixture([source("work", "Work")]))) )
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)) != nil)
    }

    @Test func reviewedSaveRecoversFromEveryJournalInterruptionWithoutInventingTrust() throws {
        for interruption in [
            TrustedDayOfflineTransactionInterruption.afterJournalIntent,
            .afterCheckpointWrite,
            .afterReviewWrite,
            .afterJournalClear
        ] {
            let directory = temporaryURL().deletingLastPathComponent().appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            OfflineContinuityRuntimeAuthority.resetForFixture()
            TransportReadinessRuntimeAuthority.resetForFixture()
            let clock = OfflineContinuityFixtureClock(now)
            let keys = FixtureRuntimeKeyStore()
            let interrupted = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys, interruption: interruption))
            let cp = try #require(interrupted.checkpoint(input: fixture([source("work", "Work")])))
            #expect(!interrupted.saveReviewedDay(cp, displays: displays(cp), now: now))

            // A relaunch can only complete the exact signed journal intent.
            OfflineContinuityRuntimeAuthority.resetForFixture()
            TransportReadinessRuntimeAuthority.resetForFixture()
            let recovered = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys))
            switch interruption {
            case .afterJournalIntent:
                #expect(recovered.offlineState() == .unavailable(.sourceLost))
            case .afterRemoveReview, .afterRemoveCheckpoint:
                Issue.record("save test passed a remove-only interruption")
            default:
                #expect(recovered.openOfflineStore()?.storedCheckpoint()?.canonicalDigest == cp.canonicalDigest)
                #expect(recovered.offlineProjection(viewID: "All", kind: .today) != .corrupt)
            }
        }
    }

    @Test func removeJournalRecoversFromBothPartialDeletePhases() throws {
        for interruption in [TrustedDayOfflineTransactionInterruption.afterRemoveReview, .afterRemoveCheckpoint] {
            let directory = temporaryURL().deletingLastPathComponent().appending(path: UUID().uuidString)
            defer { try? FileManager.default.removeItem(at: directory) }
            OfflineContinuityRuntimeAuthority.resetForFixture()
            TransportReadinessRuntimeAuthority.resetForFixture()
            let clock = OfflineContinuityFixtureClock(now)
            let keys = FixtureRuntimeKeyStore()
            let runtime = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys))
            let cp = try #require(runtime.checkpoint(input: fixture([source("work", "Work")])))
            #expect(runtime.saveReviewedDay(cp, displays: displays(cp), now: now))

            OfflineContinuityRuntimeAuthority.resetForFixture()
            TransportReadinessRuntimeAuthority.resetForFixture()
            let interrupted = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys, interruption: interruption))
            #expect(!interrupted.removeReviewedDay())
            OfflineContinuityRuntimeAuthority.resetForFixture()
            TransportReadinessRuntimeAuthority.resetForFixture()
            let recovered = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys))
            #expect(recovered.openOfflineStore()?.storedCheckpoint() == nil)
            #expect(recovered.offlineState() == .unavailable(.sourceLost))
        }
    }

    @Test func journalAndReviewWriteFailureNeverCreatesPresentationAuthority() throws {
        let directory = temporaryURL().deletingLastPathComponent().appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        OfflineContinuityRuntimeAuthority.resetForFixture()
        TransportReadinessRuntimeAuthority.resetForFixture()
        let writer = OfflineRuntimeFailingWriter()
        let runtime = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: OfflineContinuityFixtureClock(now), keyStore: FixtureRuntimeKeyStore(), fileWriter: writer))
        let cp = try #require(runtime.checkpoint(input: fixture([source("work", "Work")])))
        writer.failing = true
        #expect(!runtime.saveReviewedDay(cp, displays: displays(cp), now: now))
        #expect(runtime.offlineState() == .unavailable(.sourceLost))
    }

    @Test func reviewedDisplayReceiptSurvivesRelaunchAndRejectsTampering() throws {
        let directory = temporaryURL().deletingLastPathComponent().appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        OfflineContinuityRuntimeAuthority.resetForFixture(); TransportReadinessRuntimeAuthority.resetForFixture()
        let keys = FixtureRuntimeKeyStore(); let clock = OfflineContinuityFixtureClock(now)
        let runtime = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys))
        let checkpoint = try #require(runtime.checkpoint(input: fixture([source("work", "Work")])))
        let saved = displays(checkpoint)
        #expect(runtime.saveReviewedDay(checkpoint, displays: saved, now: now))
        OfflineContinuityRuntimeAuthority.resetForFixture(); TransportReadinessRuntimeAuthority.resetForFixture()
        let relaunched = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: clock, keyStore: keys))
        #expect(relaunched.reviewedDisplays() == saved)
        try Data("tampered".utf8).write(to: directory.appending(path: "trusted-day-offline-review.v1"), options: .atomic)
        #expect(relaunched.reviewedDisplays() == nil)
    }

    @Test func reviewedDisplayRejectsMissingOrSubstitutedTarget() throws {
        let directory = temporaryURL().deletingLastPathComponent().appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        OfflineContinuityRuntimeAuthority.resetForFixture(); TransportReadinessRuntimeAuthority.resetForFixture()
        let runtime = try #require(TrustedDayOfflineTransportRuntime(applicationSupportDirectory: directory, clock: OfflineContinuityFixtureClock(now), keyStore: FixtureRuntimeKeyStore()))
        let checkpoint = try #require(runtime.checkpoint(input: fixture([source("work", "Work")])))
        var substituted = displays(checkpoint)
        substituted[0] = .init(exactTargetID: "not-the-reviewed-target", sourceKey: substituted[0].sourceKey, title: substituted[0].title, start: substituted[0].start, end: substituted[0].end, isAllDay: substituted[0].isAllDay, sourceDisplayLabel: substituted[0].sourceDisplayLabel, recoveryLabel: substituted[0].recoveryLabel)
        #expect(!runtime.saveReviewedDay(checkpoint, displays: substituted, now: now))
    }

    @Test func freshnessClassificationUsesTheSealedPolicyAtItsExactBoundary() throws {
        let base = fixture([source("work", "Work", observed: now.addingTimeInterval(-60), expiry: now.addingTimeInterval(120))])
        let cp = try checkpoint(base); let clock = OfflineContinuityFixtureClock(now)
        let policy = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(200))
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(200)); let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(200))
        guard case let .projection(atBoundary) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("boundary source should be current"); return }
        #expect(atBoundary.sourceMarkers.first?.status == .current)
        clock.set(now.addingTimeInterval(0.001)); guard case let .unavailable(stale) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("policy age should go stale"); return }; #expect(stale.first?.status == .stale)
        clock.set(now.addingTimeInterval(120)); guard case let .unavailable(expired) = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: policy, clock: clock) else { Issue.record("source expiry should be shown"); return }; #expect(expired.first?.status == .expired)
    }

    @Test func lockFailureFailsClosedAndFormatControlsCannotEnterDrafts() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        OfflineContinuityFixtureFileLock.setFailing(true); defer { OfflineContinuityFixtureFileLock.setFailing(false) }
        #expect(OfflineContinuityStore(url: url, seal: seal, mode: .create) == nil)
        OfflineContinuityFixtureFileLock.setFailing(false)
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        let cp = try checkpoint(fixture([source("work", "Work")]))
        #expect(store.save(cp))
        let controlled = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: cp.canonicalDigest, targetID: "target-work", content: "bad\u{202E}", correctionOf: nil, createdAt: now)
        #expect(store.enqueue(controlled) == .rejected)
    }

    @Test func invalidationCapacityRevokesTheCheckpointAcrossRelaunchUntilReplacement() throws {
        let source = source("work", "Work")
        let allPayloads = OfflineContinuityProjectionKind.allCases.map { kind in OfflineContinuityProjectionPayload(kind: kind, scopeID: "All", values: (0..<100).map { value("work", "Work", target: "target-\($0)", ordinal: $0) }) }
        let key = OfflineContinuityCheckpointBuilder.key(source)
        let all = OfflineContinuityDayView(viewID: "All", dayIdentity: "2027-01-15", dayKind: .ordinary, memberSourceKeys: [key], payloads: allPayloads)
        let named = (0..<11).map { number in OfflineContinuityDayView(viewID: "View\(number)", dayIdentity: "2027-01-15", dayKind: .ordinary, memberSourceKeys: [key], payloads: allPayloads.map { .init(kind: $0.kind, scopeID: "View\(number)", values: $0.values) }) }
        let cp = try checkpoint(.init(contractCommit: "td61-capacity", createdAt: now, sources: [source], payloads: allPayloads, views: [all] + named))
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }; let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let writer = OfflineContinuityFixturePersistenceWriter()
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now), writer: writer)); #expect(store.save(cp))
        let targets = Set((0..<100).map { "target-\($0)" })
        for number in 0..<10 { #expect(store.invalidate(targets, viewID: "View\(number)")) }
        #expect(store.invalidate(targets, viewID: "View10"))
        let oldIntent = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: cp.canonicalDigest, viewID: "View10", targetID: "target-0", content: "draft", correctionOf: nil, createdAt: now)
        #expect(store.enqueue(oldIntent) == .rejected)
        let reopened = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now))); #expect(reopened.enqueue(oldIntent) == .rejected)
        let replacement = try checkpoint(.init(contractCommit: "td61-capacity-replacement", createdAt: now, sources: [source], payloads: allPayloads, views: [all] + named))
        let bytesBeforeReplacement = try Data(contentsOf: url)
        writer.setFailing(true)
        #expect(!store.replaceCheckpoint(replacement))
        #expect(try Data(contentsOf: url) == bytesBeforeReplacement)
        #expect(try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now))).enqueue(oldIntent) == .rejected)
        writer.setFailing(false)
        #expect(store.replaceCheckpoint(replacement))
        let replacementStore = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)))
        let replacementEpoch = try #require(replacementStore.receiptEpoch())
        let replacementIntent = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: replacement.canonicalDigest, viewID: "View10", targetID: "target-0", content: "draft", correctionOf: nil, createdAt: now, receiptEpoch: replacementEpoch)
        #expect(replacementStore.enqueue(replacementIntent) == .queued)
    }

    @Test func replacementCannotDiscardQueuedIntentAndAdvancesReplayLineageAfterReopen() throws {
        let cp = try checkpoint(fixture([source("work", "Work")]))
        let replacement = try checkpoint(.init(contractCommit: "td61-replacement", createdAt: now, sources: cp.sources, payloads: cp.payloads, views: cp.views))
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(store.save(cp))
        let old = intent(.createDraft, target: "target-work", text: "draft", checkpoint: cp.canonicalDigest)
        #expect(store.enqueue(old) == .queued)
        #expect(!store.replaceCheckpoint(replacement))
        #expect(queued(store) == [old])
        #expect(store.invalidate(["target-work"]))
        #expect(store.replaceCheckpoint(replacement))
        let reopened = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)))
        let replacementEpoch = try #require(reopened.receiptEpoch())
        #expect(replacementEpoch > old.receiptEpoch)
        let reissued = OfflineContinuityLocalIntent(id: old.id, kind: .createDraft, checkpointDigest: replacement.canonicalDigest, targetID: old.targetID, content: old.content, correctionOf: nil, createdAt: now, receiptEpoch: replacementEpoch)
        #expect(reopened.enqueue(reissued) == .collision)
    }

    @Test func sealedCapacityAndAvailabilityNeverGrantExpiredOrPartialAuthority() throws {
        let cp = try checkpoint(fixture([source("work", "Work")]))
        let clock = OfflineContinuityFixtureClock(now)
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now, expiresAt: now.addingTimeInterval(60))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, reviewedAt: now, expiresAt: now.addingTimeInterval(60))
        let freshness = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: cp, maximumAge: 60, issuedAt: now, expiresAt: now.addingTimeInterval(60))
        guard case .projection = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: freshness, clock: clock) else { Issue.record("complete sealed authorities must permit reviewed presentation"); return }
        let partial = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: cp.canonicalDigest, issuedAt: now, expiresAt: now.addingTimeInterval(60), complete: false)
        guard case .projection = OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: partial, availability: availability, freshness: freshness, clock: clock) else { Issue.record("Today presentation does not require capacity authority"); return }
        #expect(OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .capacity, capacity: partial, availability: availability, freshness: freshness, clock: clock) == .unavailable([]))
        clock.set(now.addingTimeInterval(60))
        #expect(OfflineContinuityEvaluator.evaluate(cp, viewID: "All", kind: .today, capacity: capacity, availability: availability, freshness: freshness, clock: clock) == .unavailable([]))
    }

    @Test func localIntentAndInvalidationAreBoundToTheirNamedView() throws {
        let cp = try checkpoint(fixture([source("work", "Work"), source("family", "Family")]))
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let store = try #require(OfflineContinuityStore(url: url, seal: OfflineContinuityFixturePersistenceIssuer.issue(), mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(store.save(cp))
        let wrongView = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: cp.canonicalDigest, viewID: "Work", targetID: "target-family", content: "draft", correctionOf: nil, createdAt: now)
        #expect(store.enqueue(wrongView) == .rejected)
        let work = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: cp.canonicalDigest, viewID: "Work", targetID: "target-work", content: "draft", correctionOf: nil, createdAt: now)
        #expect(store.enqueue(work) == .queued)
        #expect(!store.invalidate(["target-family"], viewID: "Work"))
        #expect(store.invalidate(["target-work"], viewID: "Work"))
        #expect(queued(store).isEmpty)
    }

    @Test func rejectsPersistenceLimitsBeforeWriting() throws {
        let tooManySources = fixture((0..<33).map { source("source-\($0)", "All") })
        #expect(throws: OfflineContinuityError.malformed) { try checkpoint(tooManySources) }
        let oversizedValues = OfflineContinuityCheckpointInput(contractCommit: "td61", createdAt: now, sources: [source("work", "Work")], payloads: OfflineContinuityProjectionKind.allCases.map { kind in
            .init(kind: kind, scopeID: "All", values: (0...100).map { value("work", "Work", target: "target-\($0)", ordinal: $0) })
        })
        #expect(throws: OfflineContinuityError.malformed) { try checkpoint(oversizedValues) }

        let cp = try wideCheckpoint(); let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now))); #expect(store.save(cp))
        let bytes = try Data(contentsOf: url)
        #expect(store.enqueue(intent(.createDraft, target: "target-0", text: String(repeating: "x", count: 4097), checkpoint: cp.canonicalDigest), now: now) == .rejected)
        #expect(try Data(contentsOf: url) == bytes)
        for number in 0..<32 { #expect(store.enqueue(intent(.createDraft, target: "target-\(number)", text: "draft", checkpoint: cp.canonicalDigest), now: now) == .queued) }
        #expect(store.enqueue(intent(.createDraft, target: "target-32", text: "draft", checkpoint: cp.canonicalDigest), now: now) == .rejected)
        for queued in queued(store) { #expect(store.enqueue(intent(.discardDraft, target: queued.targetID, text: "discard", correction: queued.id, checkpoint: cp.canonicalDigest), now: now) == .superseded) }
        #expect(store.enqueue(intent(.createDraft, target: "target-32", text: "draft", checkpoint: cp.canonicalDigest), now: now) == .replayWindowExpired)
        #expect(store.invalidate(Set((0..<32).map { "target-\($0)" })) )
        #expect(store.invalidate(["target-32"]))
        #expect(!store.invalidate(["missing-target"]))
        #expect(try Data(contentsOf: url) != bytes)
    }

    @Test func reconnectRequiresExactCurrentTimestampsAndRejectsFutureOrStale() throws {
        let cp = try checkpoint(fixture([source("work", "Work")]))
        let same = reconnect("work", "Work", changed: [])
        if case .unchanged = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [same], intents: [], now: now) {} else { Issue.record("exactly unchanged source must remain unchanged") }
        let future = OfflineContinuityReconnectSource(accountID: "account", sourceID: "work", scopeID: "Work", snapshotID: "snapshot-work-account", sourceVersion: "v1", evidenceVersion: "e1", permission: .authorized, coverage: .complete, changedTargets: [], observedAt: now.addingTimeInterval(1), expiresAt: now.addingTimeInterval(3600))
        if case .rejected = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [future], intents: [], now: now) {} else { Issue.record("future observation must be rejected") }
        let stale = OfflineContinuityReconnectSource(accountID: "account", sourceID: "work", scopeID: "Work", snapshotID: "snapshot-work-account", sourceVersion: "v1", evidenceVersion: "e1", permission: .authorized, coverage: .complete, changedTargets: [], observedAt: now.addingTimeInterval(-3600), expiresAt: now)
        if case .sourcesLost = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [stale], intents: [], now: now) {} else { Issue.record("expired source must be invalidated") }
    }

    @Test func rejectsInvalidIntentTransitionAndTargetAndInvalidatesAtomically() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue(); let cp = try checkpoint(fixture([source("work", "Work")]))
        let store = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now))); #expect(store.save(cp))
        #expect(store.enqueue(intent(.editDraft, target: "target-work", text: "edit", correction: UUID(), checkpoint: cp.canonicalDigest), now: now) == .rejected)
        #expect(store.enqueue(intent(.createDraft, target: "not-in-snapshot", text: "x", checkpoint: cp.canonicalDigest), now: now) == .rejected)
        #expect(store.enqueue(intent(.createDraft, target: "target-work", text: "x", correction: UUID(), checkpoint: cp.canonicalDigest), now: now) == .rejected)
        #expect(store.invalidate(["target-work"]))
        #expect(store.enqueue(intent(.createDraft, target: "target-work", text: "x", checkpoint: cp.canonicalDigest), now: now) == .rejected)
    }

    @Test func reconnectInvalidatesVersionChangeWithoutTargetsAndLimitsConflictToCheckpointLocalIntent() throws {
        let cp = try checkpoint(fixture([source("work", "Work"), source("trip", "All")]))
        let versionChanged = reconnect("work", "Work", version: "v2", changed: [])
        let unchangedTrip = reconnect("trip", "All", changed: [])
        let stale = OfflineContinuityLocalIntent(id: UUID(), kind: .createDraft, checkpointDigest: String(repeating: "a", count: 64), targetID: "target-work", content: "x", correctionOf: nil, createdAt: now)
        if case .changed(let targets, let invalidations) = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [versionChanged, unchangedTrip], intents: [stale], now: now) { #expect(targets.contains(.init(viewID: "Work", targetID: "target-work"))); #expect(invalidations == Set(OfflineContinuityInvalidation.allCases)) } else { Issue.record("version changes must invalidate snapshot targets") }
        let current = intent(.createDraft, target: "target-work", text: "x", checkpoint: cp.canonicalDigest)
        if case .conflict = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [versionChanged, unchangedTrip], intents: [current], now: now) {} else { Issue.record("only current checkpoint local intent conflicts") }
    }

    @Test func reconnectSourceLossPartialAndTupleCollisionAreNeverUnchanged() throws {
        let cp = try checkpoint(fixture([source("same", "Work", account: "personal"), source("same", "Family", account: "shared")]))
        let lost = OfflineContinuityReconnectSource(accountID: "personal", sourceID: "same", scopeID: "Work", snapshotID: "snapshot-same-personal", sourceVersion: "v1", evidenceVersion: "e1", permission: .denied, coverage: .partial, changedTargets: [], observedAt: now, expiresAt: now.addingTimeInterval(3600))
        let other = OfflineContinuityReconnectSource(accountID: "shared", sourceID: "same", scopeID: "Family", snapshotID: "snapshot-same-shared", sourceVersion: "v1", evidenceVersion: "e1", permission: .authorized, coverage: .complete, changedTargets: [], observedAt: now, expiresAt: now.addingTimeInterval(3600))
        if case .sourcesLost(let identities, let targets, _, let invalidations) = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [lost, other], intents: [], now: now) { #expect(identities == [.init(accountID: "personal", sourceID: "same", scopeID: "Work")]); #expect(targets.contains(.init(viewID: "Work", targetID: "target-same-personal-Work"))); #expect(invalidations == Set(OfflineContinuityInvalidation.allCases)) } else { Issue.record("permission or coverage loss must invalidate exact source") }
    }

    @Test func reconnectReportsAActuallyMissingSourceAndKeepsViewTargetIdentity() throws {
        let cp = try checkpoint(fixture([source("same", "Work"), source("same", "Family")]))
        let surviving = reconnect("same", "Family", changed: [])
        if case let .sourcesLost(identities, targets, _, _) = OfflineContinuityFixtureReconnect.compare(checkpoint: cp, upstream: [surviving], intents: [], now: now) {
            #expect(identities == [.init(accountID: "account", sourceID: "same", scopeID: "Work")])
            #expect(targets.contains(.init(viewID: "Work", targetID: "target-same-account-Work")))
            #expect(targets.contains(.init(viewID: "All", targetID: "target-same-account-Work")))
        } else { Issue.record("a missing source is loss, not a rejected refresh") }
    }

    @Test func concurrentStoreHandlesReloadUnderTheFileLock() throws {
        let url = temporaryURL(); defer { try? FileManager.default.removeItem(at: url) }
        let seal = OfflineContinuityFixturePersistenceIssuer.issue()
        let cp = try checkpoint(fixture([source("work", "Work"), source("family", "Family")]))
        let first = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .create, clock: OfflineContinuityFixtureClock(now)))
        #expect(first.save(cp))
        let second = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)))
        #expect(first.enqueue(intent(.createDraft, target: "target-work", text: "one", checkpoint: cp.canonicalDigest)) == .queued)
        #expect(second.enqueue(intent(.createDraft, target: "target-family", text: "two", checkpoint: cp.canonicalDigest)) == .queued)
        let reopened = try #require(OfflineContinuityStore(url: url, seal: seal, mode: .open, clock: OfflineContinuityFixtureClock(now)))
        #expect(Set(queued(reopened).map(\.targetID)) == ["target-work", "target-family"])
    }

    private func checkpoint(_ input: OfflineContinuityCheckpointInput) throws -> OfflineContinuityCheckpoint { try OfflineContinuityCheckpointBuilder.make(input: input, authority: OfflineContinuityFixtureAuthorityIssuer.issue(for: input), clock: OfflineContinuityFixtureClock(now)) }
    private func fixture(_ sources: [OfflineContinuitySourceState]) -> OfflineContinuityCheckpointInput {
        let sourceIDCounts = sources.reduce(into: [String: Int]()) { $0[$1.sourceID, default: 0] += 1 }
        let payloads = OfflineContinuityProjectionKind.allCases.map { kind in OfflineContinuityProjectionPayload(kind: kind, scopeID: "All", values: sources.enumerated().map { offset, source in
            let target = sourceIDCounts[source.sourceID] == 1 ? nil : "target-\(source.sourceID)-\(source.accountID)-\(source.scopeID)"
            return value(source.sourceID, source.scopeID, account: source.accountID, target: target, ordinal: offset)
        }) }
        return .init(contractCommit: "td61", createdAt: now, sources: sources, payloads: payloads, views: views(sources, payloads))
    }
    private func views(_ sources: [OfflineContinuitySourceState], _ payloads: [OfflineContinuityProjectionPayload]) -> [OfflineContinuityDayView] {
        let all = OfflineContinuityDayView(viewID: "All", dayIdentity: "2027-01-15", dayKind: .ordinary, memberSourceKeys: sources.map(OfflineContinuityCheckpointBuilder.key).sorted(), payloads: payloads)
        let named = Set(sources.map(\.scopeID)).sorted().map { scope in
            let keys = sources.filter { $0.scopeID == scope }.map(OfflineContinuityCheckpointBuilder.key).sorted()
            let viewID = scope == "All" ? "Shared" : scope
            return OfflineContinuityDayView(viewID: viewID, dayIdentity: "2027-01-15", dayKind: .ordinary, memberSourceKeys: keys, payloads: payloads.map { .init(kind: $0.kind, scopeID: viewID, values: $0.values.filter { keys.contains(OfflineContinuityCheckpointBuilder.key($0.provenance)) }) })
        }
        return [all] + named
    }
    private func value(_ id: String, _ scope: String, account: String = "account", target: String? = nil, ordinal: Int) -> OfflineContinuityRenderableValue { .init(exactTargetID: target ?? "target-\(id)", routeID: "route-\(id)", display: .reviewedFact, ordinal: ordinal, provenance: .init(accountID: account, sourceID: id, scopeID: scope, snapshotID: "snapshot-\(id)-\(account)", sourceVersion: "v1", evidenceVersion: "e1")) }
    private func queued(_ store: OfflineContinuityStore) -> [OfflineContinuityLocalIntent] { guard case let .values(values) = store.queuedRead() else { Issue.record("queue must report a typed read result"); return [] }; return values }
    private func evaluate(_ checkpoint: OfflineContinuityCheckpoint, viewID: String = "All", kind: OfflineContinuityProjectionKind, clock: OfflineContinuityFixtureClock) -> OfflineContinuityProjectionResult {
        let instant = clock.now()
        let capacity = OfflineContinuityFixtureCapacityAuthorityIssuer.issue(checkpointDigest: checkpoint.canonicalDigest, issuedAt: instant.addingTimeInterval(-1), expiresAt: instant.addingTimeInterval(3600))
        let availability = OfflineContinuityFixtureAvailabilityAuthorityIssuer.issue(checkpointDigest: checkpoint.canonicalDigest, reviewedAt: instant.addingTimeInterval(-1), expiresAt: instant.addingTimeInterval(3600))
        let freshness = OfflineContinuityFixtureFreshnessAuthorityIssuer.issue(checkpoint: checkpoint, maximumAge: 3600, issuedAt: instant.addingTimeInterval(-1), expiresAt: instant.addingTimeInterval(3600))
        return OfflineContinuityEvaluator.evaluate(checkpoint, viewID: viewID, kind: kind, capacity: capacity, availability: availability, freshness: freshness, clock: clock)
    }
    private func projection(_ checkpoint: OfflineContinuityCheckpoint, kind: OfflineContinuityProjectionKind) throws -> OfflineContinuityProjection { guard case let .projection(value) = evaluate(checkpoint, kind: kind, clock: OfflineContinuityFixtureClock(now)) else { throw OfflineContinuityError.corruptStore }; return value }
    private func source(_ id: String, _ scope: String, account: String = "account", observed: Date? = nil, expiry: Date? = nil, permission: OfflineContinuityPermission = .authorized) -> OfflineContinuitySourceState { .init(accountID: account, sourceID: id, scopeID: scope, snapshotID: "snapshot-\(id)-\(account)", observedAt: observed ?? now, expiresAt: expiry ?? now.addingTimeInterval(3600), coverage: .complete, permission: permission, sourceVersion: "v1", evidenceVersion: "e1") }
    private func intent(_ kind: OfflineContinuityIntentKind, id: UUID = UUID(), target: String, text: String, correction: UUID? = nil, checkpoint: String? = nil) -> OfflineContinuityLocalIntent { .init(id: id, kind: kind, checkpointDigest: checkpoint ?? String(repeating: "0", count: 64), targetID: target, content: text, correctionOf: correction, createdAt: now) }
    private func reconnect(_ id: String, _ scope: String, version: String = "v1", changed: Set<String>) -> OfflineContinuityReconnectSource { .init(accountID: "account", sourceID: id, scopeID: scope, snapshotID: "snapshot-\(id)-account", sourceVersion: version, evidenceVersion: "e1", permission: .authorized, coverage: .complete, changedTargets: changed, observedAt: now, expiresAt: now.addingTimeInterval(3600)) }
    private func wideCheckpoint() throws -> OfflineContinuityCheckpoint {
        let source = source("work", "Work")
        let payloads = OfflineContinuityProjectionKind.allCases.map { kind in OfflineContinuityProjectionPayload(kind: kind, scopeID: "All", values: (0...32).map { value("work", "Work", target: "target-\($0)", ordinal: $0) }) }
        return try checkpoint(.init(contractCommit: "td61", createdAt: now, sources: [source], payloads: payloads, views: views([source], payloads)))
    }
    private func displays(_ checkpoint: OfflineContinuityCheckpoint) -> [OfflineContinuityReviewedDisplay] {
        let values = Dictionary(grouping: checkpoint.views.flatMap { $0.payloads.flatMap(\.values) }, by: \.exactTargetID).compactMap { _, values in values.first }
        return values.map { value in
            .init(exactTargetID: value.exactTargetID, sourceKey: OfflineContinuityCheckpointBuilder.key(value.provenance), title: "Reviewed item", start: now, end: now.addingTimeInterval(60), isAllDay: false, sourceDisplayLabel: "Work", recoveryLabel: "Review selected Calendar source")
        }
    }
    private func temporaryURL() -> URL { .temporaryDirectory.appending(path: "td61-\(UUID()).json") }
}

private final class AdvancingClock: OfflineContinuityClock, @unchecked Sendable {
    private let lock = NSLock()
    private let start: Date
    private let step: TimeInterval
    private(set) var calls = 0

    init(start: Date, step: TimeInterval) { self.start = start; self.step = step }
    func now() -> Date { lock.lock(); defer { lock.unlock() }; let value = start.addingTimeInterval(Double(calls) * step); calls += 1; return value }
}

private final class OfflineRuntimeFailingWriter: TrustedDayOfflineRuntimeFileWriting, @unchecked Sendable {
    var failing = false
    func write(_: Data, to _: URL) -> Bool { !failing }
    func removeItem(at _: URL) -> Bool { !failing }
}

private final class FixtureRuntimeKeyStore: OfflineContinuityPersistenceKeyStore, TransportReadinessPersistenceKeyStore, @unchecked Sendable {
    private let lock = NSLock()
    private var key: SymmetricKey?

    func loadOrCreateKey(named: String) -> SymmetricKey? {
        guard ["minder.trusted-day.offline-continuity.v1", "minder.trusted-day.transport-readiness.v1"].contains(named) else { return nil }
        lock.lock(); defer { lock.unlock() }
        if key == nil { key = SymmetricKey(size: .bits256) }
        return key
    }
}
