import Foundation
import Testing
@testable import Minder

struct TrustedDayTransportReadinessTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private struct FixedClock: TransportReadinessClock { let value: Date; func now() -> Date { value } }

    @Test func rawDraftCannotMintReviewedAuthority() {
        let draft = fixture(id: "raw")
        #expect(TransportReadinessAuthority.review(draft, receipt: nil, into: .init(), now: now) == .rejected(.unreviewedDraft))
    }
    @Test func allModesAndRequiredGroundLegsNeedTheirOwnEvidence() {
        for kind in TransportRouteLegKind.allCases {
            let mode: TransportMode = switch kind { case .drive: .drive; case .transit: .transit; case .walk: .walk; case .cycle: .cycle; case .ride: .ride; default: .manual }
            let legs = mode == .manual && kind != .manual ? [leg(.manual, id: "manual-\(kind.rawValue)", destination: place("mid")), leg(kind, id: kind.rawValue, origin: place("mid"))] : [leg(kind, id: kind.rawValue)]
            // Ground legs are independently evidenced route time. They cannot
            // also carry the matching allowance, or their duration is counted twice.
            let draft = fixture(id: kind.rawValue, mode: mode, legs: legs)
            let result = review(withAllowances(draft, draft.allowances.filter {
                !((kind == .parking && $0.kind == .parkingOrDropOff) ||
                  (kind == .rentalPickup && $0.kind == .rentalPickup) ||
                  (kind == .terminalTransfer && $0.kind == .terminalTransfer))
            }), ledger: .init())
            guard case .accepted = result else { Issue.record("expected \(kind)"); continue }
        }
    }
    @Test func staleNoRouteInaccessibleAndWrongLegBindingFailClosed() {
        #expect(rejection(review(replacing(fixture(id: "stale"), legs: [leg(.drive, freshThrough: now)]), ledger: .init())) == .staleEvidence)
        #expect(rejection(review(replacing(fixture(id: "none"), legs: [leg(.drive, state: .noRoute)]), ledger: .init())) == .noRoute)
        #expect(rejection(review(replacing(fixture(id: "access"), legs: [leg(.drive, state: .inaccessible)]), ledger: .init())) == .inaccessible)
        var bad = leg(.drive); bad = .init(id: bad.id, kind: bad.kind, origin: bad.origin, destination: bad.destination, duration: bad.duration, evidence: .init(snapshotID: "s", sourceID: "source", sourceVersion: "v1", legID: "wrong", mode: .drive, originID: bad.origin.opaqueID, destinationID: bad.destination.opaqueID, constraintDigest: fixture(id: "digest").constraints.digest, constraintDisposition: .applied, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(600), expiresAt: now.addingTimeInterval(700), state: .available))
        #expect(rejection(review(replacing(fixture(id: "bad"), legs: [bad]), ledger: .init())) == .malformed)
    }
    @Test func airportOrderAndCrossZoneConnectionAreExact() {
        let airport = TransportAirportMilestones(timeZoneID: "America/Denver", airportArrivalAt: now.addingTimeInterval(3_600), checkInDeadlineAt: now.addingTimeInterval(3_900), securityCompleteAt: now.addingTimeInterval(4_100), boardingAt: now.addingTimeInterval(4_300), departureAt: now.addingTimeInterval(4_500))
        let connection = TransportConnectionMilestones(timeZoneID: "America/New_York", arrivalAt: now.addingTimeInterval(7_200), transferCompleteAt: now.addingTimeInterval(7_500), pickupCompleteAt: now.addingTimeInterval(7_800), checkInDeadlineAt: now.addingTimeInterval(8_100), boardingAt: now.addingTimeInterval(8_300), departureAt: now.addingTimeInterval(8_500))
        let origin = place("home", zone: "America/Chicago"); let destination = place("airport", zone: "America/Denver")
        let draft = fixture(id: "zones", legs: [leg(.drive, origin: origin, destination: destination)], airport: airport, connection: connection, origin: origin, destination: destination)
        guard case let .accepted(snapshot) = review(draft, ledger: .init()) else { Issue.record("expected accepted"); return }
        #expect(snapshot.deadline == .airportArrival); #expect(snapshot.leaveBy == now.addingTimeInterval(2_220))
        let bad = TransportAirportMilestones(timeZoneID: airport.timeZoneID, airportArrivalAt: airport.airportArrivalAt, checkInDeadlineAt: airport.boardingAt, securityCompleteAt: airport.securityCompleteAt, boardingAt: airport.boardingAt, departureAt: airport.departureAt)
        #expect(rejection(review(replacing(draft, airport: bad), ledger: .init())) == .invalidAirportOrder)
    }
    @Test func copiedLedgerSharesReplayCollisionAndCorrectionSupersession() {
        let ledger = TransportReadinessLedger(); let old = fixture(id: "old")
        guard case let .accepted(oldSnapshot) = review(old, ledger: ledger) else { Issue.record("expected old"); return }
        guard case .replay = review(old, ledger: ledger, retry: true) else { Issue.record("expected replay"); return }
        #expect(rejection(review(replacing(old, legs: [leg(.drive, duration: 1_201)]), ledger: ledger)) == .replayCollision)
        guard case let .accepted(newSnapshot) = review(fixture(id: "new", correction: "old"), ledger: ledger) else { Issue.record("expected correction"); return }
        #expect(!TransportReadinessAuthority.usable(oldSnapshot, in: ledger, at: now)); #expect(TransportReadinessAuthority.usable(newSnapshot, in: ledger, at: now))
    }
    @Test func manualFallbackIsExplicitAndHasNoFalsePrecision() {
        let base = fixture(id: "manual", mode: .manual, legs: [leg(.manual)])
        let manual = TransportReadinessDraft(version: base.version, requestID: base.requestID, correctionOfRequestID: nil, selectedMode: base.selectedMode, origin: base.origin, destination: base.destination, constraints: base.constraints, legs: base.legs, allowances: [], airport: nil, connection: nil, generatedAt: base.generatedAt, expiresAt: base.expiresAt)
        guard case let .accepted(snapshot) = review(manual, ledger: .init()) else { Issue.record("expected manual"); return }
        #expect(snapshot.leaveBy == nil); #expect(snapshot.deadline == nil)
        #expect(snapshot.legs.allSatisfy { $0.evidence.constraintDisposition == .manual })
    }
    @Test func unknownLegAndConflictingConstraintsFailClosedWithoutFalsePrecision() {
        let unknown = leg(.unknown)
        let draft = fixture(id: "unknown", mode: .manual, legs: [leg(.manual, id: "manual", destination: place("mid")), TransportRouteLeg(id: unknown.id, kind: unknown.kind, origin: place("mid"), destination: unknown.destination, duration: unknown.duration, evidence: TransportRouteEvidence(snapshotID: unknown.evidence.snapshotID, sourceID: unknown.evidence.sourceID, sourceVersion: unknown.evidence.sourceVersion, legID: unknown.id, mode: .unknown, originID: "mid", destinationID: unknown.destination.opaqueID, constraintDigest: unknown.evidence.constraintDigest, constraintDisposition: .manual, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_200), state: .unknown))])
        guard case let .accepted(snapshot) = review(draft, ledger: .init()) else { Issue.record("unknown leg should remain explicit"); return }
        #expect(snapshot.leaveBy == nil)
        let conflicting = TransportConstraints(mobility: [.stepFree], accessibility: [.elevator], vehicle: [.personalVehicle, .noVehicle], baggage: [.carryOnOnly, .checkedBag])
        #expect(rejection(review(replacing(fixture(id: "conflicting"), constraints: conflicting), ledger: .init())) == .conflictingConstraints)
    }
    @Test func controlCharactersAndRouteAllowanceDoubleCountAreRejected() {
        let badPlace = TransportPlace(opaqueID: "home\u{202E}", label: "home", timeZoneID: "America/Chicago")
        let base = fixture(id: "controls")
        let invalid = TransportReadinessDraft(version: base.version, requestID: base.requestID, correctionOfRequestID: base.correctionOfRequestID, selectedMode: base.selectedMode, origin: badPlace, destination: base.destination, constraints: base.constraints, legs: base.legs, allowances: base.allowances, airport: base.airport, connection: base.connection, generatedAt: base.generatedAt, expiresAt: base.expiresAt)
        #expect(rejection(review(invalid, ledger: .init())) == .malformed)
        let first = base.allowances[0]
        let bound = changing(first, routeLegID: "drive")
        #expect(rejection(review(withAllowances(base, [bound] + Array(base.allowances.dropFirst())), ledger: .init())) == .invalidAllowanceBinding)
    }
    @Test func sealedStoreSurvivesRelaunchAndRejectsTampering() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let ledger = TransportReadinessLedger(); let draft = fixture(id: "durable")
        guard case let .accepted(snapshot) = review(draft, ledger: ledger) else { Issue.record("review"); return }
        let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create)); #expect(store.append(snapshot))
        let reopened = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open)); #expect(reopened.snapshot(requestID: "durable", now: now)?.draftDigest == snapshot.draftDigest)
        var bytes = try Data(contentsOf: url); bytes[bytes.startIndex] ^= 0x01; try bytes.write(to: url)
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func durableReviewIsAtomicAndRelaunchRechecksFreshness() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-atomic-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let draft = fixture(id: "atomic")
        let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
        guard case let .accepted(snapshot) = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("durable review"); return }
        #expect(store.snapshot(requestID: draft.requestID, clock: FixedClock(value: now))?.draftDigest == snapshot.draftDigest)
        #expect(store.review(draft, receipt: receipt, clock: FixedClock(value: now)) == .rejected(.replayCollision))
        let reopened = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open))
        #expect(reopened.snapshot(requestID: draft.requestID, now: now.addingTimeInterval(901)) == nil)
    }
    @Test func concurrentLedgerHandlesConsumeOneReceiptOnce() throws {
        final class Outcomes: @unchecked Sendable {
            private let lock = NSLock(); private var values: [TransportReadinessOutcome] = []
            func append(_ value: TransportReadinessOutcome) { lock.lock(); defer { lock.unlock() }; values.append(value) }
            func snapshot() -> [TransportReadinessOutcome] { lock.lock(); defer { lock.unlock() }; return values }
        }
        let url = URL.temporaryDirectory.appending(path: "td62-concurrent-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let first = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create)); let second = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open)); let draft = fixture(id: "concurrent")
        let receipt = try #require(first.fixtureReceipt(for: draft, reviewedAt: now)); let outcomes = Outcomes()
        DispatchQueue.concurrentPerform(iterations: 2) { index in outcomes.append((index == 0 ? first : second).review(draft, receipt: receipt, clock: FixedClock(value: now))) }
        let values = outcomes.snapshot()
        #expect(values.count == 2)
        #expect(values.filter { if case .accepted = $0 { true } else { false } }.count == 1)
        #expect(values.filter { $0 == .rejected(.replayCollision) }.count == 1)
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open)?.snapshot(requestID: draft.requestID, now: now) != nil)
    }
    @Test func failedDurableWriteLeavesReceiptUsableForRetry() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-rollback-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let draft = fixture(id: "rollback")
        let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create)); let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
        TransportReadinessLedgerStore.debugFailNextFixtureWrite(url)
        #expect(store.review(draft, receipt: receipt, clock: FixedClock(value: now)) == .rejected(.malformed))
        guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("retry should retain authority"); return }
    }
    @Test func correctionChainCompactsToTheCurrentSealedHead() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-chain-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        var prior: String? = nil
        for index in 0..<96 {
            let draft = fixture(id: "chain-\(index)", correction: prior)
            let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
            guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("chain step \(index)"); return }
            prior = draft.requestID
        }
        let reopened = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open))
        #expect(reopened.snapshot(requestID: prior!, now: now) != nil)
        #expect(reopened.snapshot(requestID: "chain-0", now: now) == nil)
    }
    @Test func activeCorrectionHeadRequiresItsExactSealedAncestryCheckpoint() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-checkpoint-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        for draft in [fixture(id: "a"), fixture(id: "b"), fixture(id: "a1", correction: "a")] {
            let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
            guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected \(draft.requestID)"); return }
        }
        #expect(store.snapshot(requestID: "a1", now: now) != nil)
        #expect(store.debugReplaceFixtureCheckpoint("a1", from: "b"))
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func missingActiveHeadCheckpointFailsOpenImmediately() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-checkpoint-missing-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create)); let draft = fixture(id: "head")
        let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now)); guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected head"); return }
        #expect(store.debugRemoveFixtureCheckpoint("head"))
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func oneInvalidCheckpointMakesMixedActiveHeadsFailOpenImmediately() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-checkpoint-mixed-invalid-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        for draft in [fixture(id: "valid"), fixture(id: "invalid")] {
            let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now)); guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected \(draft.requestID)"); return }
        }
        #expect(store.debugRemoveFixtureCheckpoint("invalid"))
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func compactedLongChainRejectsSubstitutedCheckpointAtOpen() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-checkpoint-long-substitute-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        let side = fixture(id: "side"); let sideReceipt = try #require(store.fixtureReceipt(for: side, reviewedAt: now)); guard case .accepted = store.review(side, receipt: sideReceipt, clock: FixedClock(value: now)) else { Issue.record("expected side"); return }
        var prior: String? = nil
        for index in 0..<96 {
            let draft = fixture(id: "long-\(index)", correction: prior); let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
            guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected long \(index)"); return }
            prior = draft.requestID
        }
        #expect(store.debugReplaceFixtureCheckpoint(prior!, from: "side"))
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func compactedLongChainRejectsMissingCheckpointAtOpen() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-checkpoint-long-missing-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        var prior: String? = nil
        for index in 0..<96 {
            let draft = fixture(id: "long-missing-\(index)", correction: prior); let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
            guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected long \(index)"); return }
            prior = draft.requestID
        }
        #expect(store.debugRemoveFixtureCheckpoint(prior!))
        #expect(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open) == nil)
    }
    @Test func mixedCorrectionHeadsSurviveRelaunchWithoutCrossingLineage() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-mixed-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create))
        for draft in [fixture(id: "a"), fixture(id: "b"), fixture(id: "a1", correction: "a"), fixture(id: "b1", correction: "b"), fixture(id: "a2", correction: "a1")] {
            let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
            guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected \(draft.requestID)"); return }
        }
        let reopened = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open))
        #expect(reopened.snapshot(requestID: "a2", now: now) != nil)
        #expect(reopened.snapshot(requestID: "b1", now: now) != nil)
        #expect(reopened.snapshot(requestID: "a1", now: now) == nil)
        #expect(reopened.snapshot(requestID: "b", now: now) == nil)
    }
    @Test func expiredHeadsCompactWithoutResurrectingOnRelaunch() throws {
        let url = URL.temporaryDirectory.appending(path: "td62-expired-\(UUID()).json"); defer { try? FileManager.default.removeItem(at: url) }
        let seal = TransportReadinessFixturePersistenceIssuer.issue(); let store = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .create)); let draft = fixture(id: "expired")
        let receipt = try #require(store.fixtureReceipt(for: draft, reviewedAt: now))
        guard case .accepted = store.review(draft, receipt: receipt, clock: FixedClock(value: now)) else { Issue.record("expected accepted"); return }
        #expect(store.debugCompactForFixture(now: now.addingTimeInterval(1_801)))
        let reopened = try #require(TransportReadinessLedgerStore(url: url, seal: seal, mode: .open))
        #expect(reopened.snapshot(requestID: "expired", now: now.addingTimeInterval(1_801)) == nil)
    }
    @Test func durationBearingGroundLegCannotAlsoBeAllowance() {
        let base = fixture(id: "ground-double")
        let mid = place("terminal")
        let parking = TransportRouteLeg(id: "parking", kind: .parking, origin: base.origin, destination: base.destination, duration: 60, evidence: TransportRouteEvidence(snapshotID: "parking", sourceID: "source", sourceVersion: "v1", legID: "parking", mode: .parking, originID: base.origin.opaqueID, destinationID: base.destination.opaqueID, constraintDigest: base.constraints.digest, constraintDisposition: .applied, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_200), state: .available))
        let allowance = base.allowances.first { $0.kind == .parkingOrDropOff }!
        let onlyParking = TransportReadinessDraft(version: base.version, requestID: base.requestID, correctionOfRequestID: nil, selectedMode: .drive, origin: base.origin, destination: base.destination, constraints: base.constraints, legs: [parking], allowances: [allowance], airport: base.airport, connection: nil, generatedAt: now, expiresAt: base.expiresAt)
        #expect(rejection(review(onlyParking, ledger: .init())) == .invalidAllowanceBinding)
        let parkingAfterDrive = TransportRouteLeg(id: "parking", kind: .parking, origin: mid, destination: base.destination, duration: 60, evidence: TransportRouteEvidence(snapshotID: "parking", sourceID: "source", sourceVersion: "v1", legID: "parking", mode: .parking, originID: mid.opaqueID, destinationID: base.destination.opaqueID, constraintDigest: base.constraints.digest, constraintDisposition: .applied, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_200), state: .available))
        let legs = [leg(.drive, id: "drive", destination: mid), parkingAfterDrive]
        let driveThenParking = TransportReadinessDraft(version: base.version, requestID: base.requestID, correctionOfRequestID: nil, selectedMode: .drive, origin: base.origin, destination: base.destination, constraints: base.constraints, legs: legs, allowances: [changing(allowance, routeDigest: TransportReadinessAuthority.canonicalRouteDigest(legs))], airport: base.airport, connection: nil, generatedAt: now, expiresAt: base.expiresAt)
        #expect(rejection(review(driveThenParking, ledger: .init())) == .invalidAllowanceBinding)
    }
    @Test func everyAllowanceChangesLeaveAndTighterConnectionWins() {
        let base = fixture(id: "allowances")
        guard case let .accepted(full) = review(base, ledger: .init()) else { Issue.record("expected full"); return }
        for allowance in base.allowances where allowance.kind == .parkingOrDropOff || allowance.kind == .rentalPickup || allowance.kind == .personalBuffer {
            let reduced = withAllowances(base, base.allowances.filter { $0.id != allowance.id })
            guard case let .accepted(snapshot) = review(reduced, ledger: .init()) else { Issue.record("expected \(allowance.kind)"); continue }
            #expect(snapshot.leaveBy == full.leaveBy!.addingTimeInterval(allowance.duration))
        }
        let connection = TransportConnectionMilestones(timeZoneID: "America/New_York", arrivalAt: now.addingTimeInterval(1_000), transferCompleteAt: now.addingTimeInterval(1_100), pickupCompleteAt: now.addingTimeInterval(1_200), checkInDeadlineAt: now.addingTimeInterval(2_000), boardingAt: now.addingTimeInterval(2_100), departureAt: now.addingTimeInterval(2_200))
        guard case let .accepted(snapshot) = review(fixture(id: "connection", connection: connection), ledger: .init()) else { Issue.record("connection"); return }
        #expect(snapshot.deadline == .connectionArrival)
    }
    @Test func discontinuousInternallyBoundRouteIsRejected() {
        let first = leg(.drive, id: "first", destination: place("mid")); let second = leg(.parking, id: "second", origin: place("other"))
        #expect(rejection(review(fixture(id: "broken", mode: .drive, legs: [first, second]), ledger: .init())) == .discontinuousRoute)
    }
    @Test func receiptIsBoundToItsIssuingLedgerAndSnapshotRetainsConstraints() {
        let draft = fixture(id: "ledger-bound"); let issuer = TransportReadinessLedger(); let other = TransportReadinessLedger()
        let receipt = TransportReadinessFixtureReviewIssuer.issue(for: draft, ledger: issuer, reviewedAt: now)
        #expect(TransportReadinessAuthority.review(draft, receipt: receipt, into: other, now: now) == .rejected(.unreviewedDraft))
        guard case let .accepted(snapshot) = TransportReadinessAuthority.review(draft, receipt: receipt, into: issuer, now: now) else { Issue.record("expected issuer acceptance"); return }
        #expect(snapshot.constraints == draft.constraints)
        #expect(TransportReadinessAuthority.review(draft, receipt: receipt, into: issuer, now: now) == .rejected(.replayCollision))
        #expect(!TransportReadinessAuthority.usable(snapshot, in: issuer, at: now.addingTimeInterval(901)))
    }
    @Test func allowanceRequiresFullRouteAndMilestoneContext() {
        let base = fixture(id: "allowance-context")
        let first = base.allowances[0]
        expectAllowanceBinding("wrong request", base, changing(first, requestID: "other"))
        expectAllowanceBinding("same-zone unrelated route", base, changing(first, routeDigest: "unrelated"))
        expectAllowanceBinding("unknown leg", base, changing(first, routeLegID: "missing"))
        expectAllowanceBinding("valid but unrelated leg", base, changing(first, routeLegID: "drive"))
        expectAllowanceBinding("wrong zone", base, changing(first, timeZoneID: "America/Denver"))
        expectAllowanceBinding("wrong milestone", base, changing(first, milestone: .boarding, targetAt: base.airport!.boardingAt))
        expectAllowanceBinding("wrong milestone time", base, changing(first, targetAt: first.evidence.targetAt.addingTimeInterval(1)))
        expectAllowanceBinding("wrong kind", base, changing(first, kind: .security))
        expectAllowanceBinding("wrong deadline", base, changing(first, deadline: .connectionArrival))
        expectAllowanceBinding("wrong allowance id", base, changing(first, allowanceID: "other"))
        expectAllowanceBinding("empty source", base, changing(first, sourceID: ""))
        expectAllowanceBinding("empty source version", base, changing(first, sourceVersion: ""))
        let future = changing(first, observedAt: now.addingTimeInterval(1), issuedAt: now.addingTimeInterval(1))
        #expect(rejection(review(withAllowances(base, [future] + Array(base.allowances.dropFirst())), ledger: .init())) == .invalidAllowanceBinding)
        let duplicate = changing(first, id: "duplicate", allowanceID: "duplicate")
        #expect(rejection(review(withAllowances(base, base.allowances + [duplicate]), ledger: .init())) == .invalidAllowanceBinding)
        let duplicateOrder = changing(base.allowances[1], order: first.order)
        #expect(rejection(review(withAllowances(base, [first, duplicateOrder] + Array(base.allowances.dropFirst(2))), ledger: .init())) == .invalidAllowanceBinding)
    }
    @Test func unsupportedFutureAndUnappliedConstraintsFailClosed() {
        #expect(rejection(review(replacing(fixture(id: "unsupported"), legs: [leg(.drive, state: .unsupported)]), ledger: .init())) == .unsupported)
        let future = leg(.drive, freshThrough: now.addingTimeInterval(900)); let futureEvidence = TransportRouteEvidence(snapshotID: future.evidence.snapshotID, sourceID: future.evidence.sourceID, sourceVersion: future.evidence.sourceVersion, legID: future.id, mode: future.kind, originID: future.origin.opaqueID, destinationID: future.destination.opaqueID, constraintDigest: future.evidence.constraintDigest, constraintDisposition: .applied, observedAt: now.addingTimeInterval(1), issuedAt: now.addingTimeInterval(1), freshThrough: future.evidence.freshThrough, expiresAt: future.evidence.expiresAt, state: .available)
        let futureLeg = TransportRouteLeg(id: future.id, kind: future.kind, origin: future.origin, destination: future.destination, duration: future.duration, evidence: futureEvidence)
        #expect(rejection(review(replacing(fixture(id: "future"), legs: [futureLeg]), ledger: .init())) == .staleEvidence)
        let changedConstraints = TransportConstraints(mobility: [.limitedWalking], accessibility: [.accessibleEntrance], vehicle: [.noVehicle], baggage: [.carryOnOnly])
        #expect(rejection(review(replacing(fixture(id: "constraints"), constraints: changedConstraints), ledger: .init())) == .constraintsNotApplied)
    }
    @Test func everyNamedAirportAndConnectionMilestoneCanControlIncludingCrossZone() {
        let airportBase = fixture(id: "airport-controls")
        assertController(airportBase, changed: changing(airportBase.allowances.first { $0.kind == .checkInOrBagDrop }!, duration: 600), name: .checkInOrBagDrop, leaveBy: now.addingTimeInterval(1_920))
        assertController(airportBase, changed: changing(airportBase.allowances.first { $0.kind == .security }!, duration: 900), name: .securityComplete, leaveBy: now.addingTimeInterval(1_760))
        let security = airportBase.allowances.first { $0.kind == .security }!
        assertController(airportBase, changed: changing(security, milestone: .boarding, targetAt: airportBase.airport!.boardingAt, duration: 1_200), name: .boarding, leaveBy: now.addingTimeInterval(1_720))
        guard case let .accepted(arrival) = review(airportBase, ledger: .init()) else { Issue.record("airport arrival"); return }
        #expect(arrival.controllingMilestone == .airportArrival)
        let connection = TransportConnectionMilestones(timeZoneID: "America/New_York", arrivalAt: now.addingTimeInterval(4_000), transferCompleteAt: now.addingTimeInterval(4_200), pickupCompleteAt: now.addingTimeInterval(4_400), checkInDeadlineAt: now.addingTimeInterval(4_600), boardingAt: now.addingTimeInterval(4_800), departureAt: now.addingTimeInterval(5_000))
        let connectionBase = fixture(id: "connection-controls", connection: connection)
        let buffer = connectionBase.allowances.first { $0.kind == .connectionBuffer }!
        assertController(connectionBase, changed: changing(buffer, duration: 1_000), name: .connectionTransfer, leaveBy: now.addingTimeInterval(1_820))
        assertController(connectionBase, changed: changing(buffer, milestone: .connectionPickup, targetAt: connection.pickupCompleteAt, duration: 1_300), name: .connectionPickup, leaveBy: now.addingTimeInterval(1_720))
        assertController(connectionBase, changed: changing(buffer, milestone: .connectionCheckIn, targetAt: connection.checkInDeadlineAt, duration: 1_600), name: .connectionCheckIn, leaveBy: now.addingTimeInterval(1_620))
        assertController(connectionBase, changed: changing(buffer, milestone: .connectionBoarding, targetAt: connection.boardingAt, duration: 1_900), name: .connectionBoarding, leaveBy: now.addingTimeInterval(1_520))
    }

    private func review(_ draft: TransportReadinessDraft, ledger: TransportReadinessLedger, retry: Bool = false) -> TransportReadinessOutcome { TransportReadinessAuthority.review(draft, receipt: TransportReadinessFixtureReviewIssuer.issue(for: draft, ledger: ledger, reviewedAt: now), into: ledger, now: now, retry: retry) }
    private func fixture(id: String, mode: TransportMode = .drive, correction: String? = nil, legs: [TransportRouteLeg]? = nil, airport: TransportAirportMilestones? = nil, connection: TransportConnectionMilestones? = nil, origin: TransportPlace? = nil, destination: TransportPlace? = nil) -> TransportReadinessDraft { let constraints = TransportConstraints(mobility: [.stepFree], accessibility: [.elevator], vehicle: [.personalVehicle], baggage: [.checkedBag]); let routeLegs = legs ?? [leg(.drive, digest: constraints.digest)]; let airportValue = airport ?? .init(timeZoneID: "America/Chicago", airportArrivalAt: now.addingTimeInterval(3_600), checkInDeadlineAt: now.addingTimeInterval(3_900), securityCompleteAt: now.addingTimeInterval(4_100), boardingAt: now.addingTimeInterval(4_300), departureAt: now.addingTimeInterval(4_500)); return .init(version: 3, requestID: id, correctionOfRequestID: correction, selectedMode: mode, origin: origin ?? place("home"), destination: destination ?? place("airport"), constraints: constraints, legs: routeLegs, allowances: allowances(requestID: id, routeDigest: TransportReadinessAuthority.canonicalRouteDigest(routeLegs), airport: airportValue, connection: connection), airport: airportValue, connection: connection, generatedAt: now, expiresAt: now.addingTimeInterval(1_800)) }
    private func place(_ id: String, zone: String = "America/Chicago") -> TransportPlace { .init(opaqueID: id, label: id, timeZoneID: zone) }
    private func leg(_ kind: TransportRouteLegKind, id: String? = nil, state: TransportRouteState? = nil, freshThrough: Date? = nil, duration: TimeInterval? = nil, origin: TransportPlace? = nil, destination: TransportPlace? = nil, digest: String? = nil) -> TransportRouteLeg { let id = id ?? kind.rawValue; let origin = origin ?? place("home"); let destination = destination ?? place("airport"); let manual = kind == .manual || kind == .unknown; let chosenState = state ?? (kind == .unknown ? .unknown : (manual ? .manual : .available)); let constraints = TransportConstraints(mobility: [.stepFree], accessibility: [.elevator], vehicle: [.personalVehicle], baggage: [.checkedBag]); return .init(id: id, kind: kind, origin: origin, destination: destination, duration: duration ?? (manual ? nil : 1_200), evidence: .init(snapshotID: "snapshot-\(id)", sourceID: "source", sourceVersion: "v1", legID: id, mode: kind, originID: origin.opaqueID, destinationID: destination.opaqueID, constraintDigest: digest ?? constraints.digest, constraintDisposition: manual ? .manual : (chosenState == .unsupported ? .unsupported : .applied), observedAt: now, issuedAt: now, freshThrough: freshThrough ?? now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_200), state: chosenState)) }
    private func allowances(requestID: String, routeDigest: String, airport: TransportAirportMilestones, connection: TransportConnectionMilestones?) -> [TransportReviewedAllowance] { TransportAllowanceKind.allCases.filter { connection != nil || $0 != .connectionBuffer }.enumerated().map { offset, kind in let milestone: TransportMilestone = switch kind { case .checkInOrBagDrop: .checkInOrBagDrop; case .security, .terminalTransfer: .securityComplete; case .connectionBuffer: .connectionTransfer; default: .airportArrival }; let target: Date = switch milestone { case .airportArrival: airport.airportArrivalAt; case .checkInOrBagDrop: airport.checkInDeadlineAt; case .securityComplete: airport.securityCompleteAt; case .connectionTransfer: connection!.transferCompleteAt; default: airport.airportArrivalAt }; let zone: String = milestone == .connectionTransfer ? connection!.timeZoneID : airport.timeZoneID; return .init(id: kind.rawValue, kind: kind, deadline: milestone.rawValue.hasPrefix("connection") ? .connectionArrival : .airportArrival, order: offset, duration: 60, evidence: .init(snapshotID: "allowance-\(kind.rawValue)", sourceID: "review", sourceVersion: "v1", requestID: requestID, routeDigest: routeDigest, targetMilestone: milestone, targetAt: target, allowanceID: kind.rawValue, kind: kind, deadline: milestone.rawValue.hasPrefix("connection") ? .connectionArrival : .airportArrival, routeLegID: nil, targetTimeZoneID: zone, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_200))) } }
    private func replacing(_ value: TransportReadinessDraft, legs: [TransportRouteLeg]? = nil, airport: TransportAirportMilestones? = nil, constraints: TransportConstraints? = nil) -> TransportReadinessDraft { let rebuiltLegs = legs ?? value.legs; let rebuiltAirport = airport ?? value.airport; return .init(version: value.version, requestID: value.requestID, correctionOfRequestID: value.correctionOfRequestID, selectedMode: value.selectedMode, origin: value.origin, destination: value.destination, constraints: constraints ?? value.constraints, legs: rebuiltLegs, allowances: rebuiltAirport.map { allowances(requestID: value.requestID, routeDigest: TransportReadinessAuthority.canonicalRouteDigest(rebuiltLegs), airport: $0, connection: value.connection) } ?? value.allowances, airport: rebuiltAirport, connection: value.connection, generatedAt: value.generatedAt, expiresAt: value.expiresAt) }
    private func withAllowances(_ value: TransportReadinessDraft, _ allowances: [TransportReviewedAllowance]) -> TransportReadinessDraft { .init(version: value.version, requestID: value.requestID, correctionOfRequestID: value.correctionOfRequestID, selectedMode: value.selectedMode, origin: value.origin, destination: value.destination, constraints: value.constraints, legs: value.legs, allowances: allowances, airport: value.airport, connection: value.connection, generatedAt: value.generatedAt, expiresAt: value.expiresAt) }
    private func expectAllowanceBinding(_ name: String, _ base: TransportReadinessDraft, _ changed: TransportReviewedAllowance) { let outcome = review(withAllowances(base, [changed] + Array(base.allowances.dropFirst())), ledger: .init()); guard rejection(outcome) == .invalidAllowanceBinding else { Issue.record("\(name): \(outcome)"); return } }
    private func assertController(_ base: TransportReadinessDraft, changed: TransportReviewedAllowance, name: TransportMilestone, leaveBy: Date) { let draft = withAllowances(base, base.allowances.map { $0.id == changed.id ? changed : $0 }); guard case let .accepted(snapshot) = review(draft, ledger: .init()) else { Issue.record("expected \(name)"); return }; #expect(snapshot.controllingMilestone == name); #expect(snapshot.leaveBy == leaveBy) }
    private func changing(_ value: TransportReviewedAllowance, id: String? = nil, order: Int? = nil, requestID: String? = nil, routeDigest: String? = nil, routeLegID: String?? = nil, timeZoneID: String? = nil, milestone: TransportMilestone? = nil, targetAt: Date? = nil, kind: TransportAllowanceKind? = nil, deadline: TransportDeadline? = nil, allowanceID: String? = nil, sourceID: String? = nil, sourceVersion: String? = nil, duration: TimeInterval? = nil, observedAt: Date? = nil, issuedAt: Date? = nil) -> TransportReviewedAllowance { let evidence = value.evidence; let evidenceKind = kind ?? evidence.kind; let evidenceDeadline = deadline ?? evidence.deadline; let newID = id ?? value.id; let newEvidence = TransportAllowanceEvidence(snapshotID: evidence.snapshotID, sourceID: sourceID ?? evidence.sourceID, sourceVersion: sourceVersion ?? evidence.sourceVersion, requestID: requestID ?? evidence.requestID, routeDigest: routeDigest ?? evidence.routeDigest, targetMilestone: milestone ?? evidence.targetMilestone, targetAt: targetAt ?? evidence.targetAt, allowanceID: allowanceID ?? evidence.allowanceID, kind: evidenceKind, deadline: evidenceDeadline, routeLegID: routeLegID ?? evidence.routeLegID, targetTimeZoneID: timeZoneID ?? evidence.targetTimeZoneID, observedAt: observedAt ?? evidence.observedAt, issuedAt: issuedAt ?? evidence.issuedAt, freshThrough: evidence.freshThrough, expiresAt: evidence.expiresAt); return .init(id: newID, kind: kind ?? value.kind, deadline: evidenceDeadline, order: order ?? value.order, duration: duration ?? value.duration, evidence: newEvidence) }
    private func rejection(_ value: TransportReadinessOutcome) -> TransportReadinessRejection? { if case let .rejected(reason) = value { return reason }; return nil }
}
