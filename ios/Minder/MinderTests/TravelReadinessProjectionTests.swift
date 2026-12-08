import Foundation
import Testing
@testable import Minder

@MainActor
struct TravelReadinessProjectionTests {
    private let now = Date(timeIntervalSince1970: 1_803_000_000)

    @Test(arguments: [
        TravelItinerarySegmentKind.flight,
        .lodging,
        .rail,
        .rentalCar,
        .groundTransfer
    ])
    func allTravelFamiliesRequireReviewedTransportRatherThanGuessing(_ kind: TravelItinerarySegmentKind) throws {
        let segment = try makeSegment(kind: kind)
        let outcome = resolver.resolve(
            segment: segment,
            transportSnapshot: nil,
            transportLedger: nil,
            transportBinding: nil,
            transportBindingLedger: nil,
            weather: .unavailable(.unavailable),
            clock: FixedClock(now: now)
        )
        guard case let .manualFallback(category, reasons) = outcome else { Issue.record("Expected manual fallback"); return }
        #expect(category == TravelReadinessCategory(kind))
        #expect(reasons.contains(.noReviewedTransport))
        #expect(reasons.contains(.weatherUnavailable(.unavailable)))
    }

    @Test func reviewedBoardingRouteUsesBoardingAndAllowancesNotDeparture() throws {
        let segment = try makeSegment(kind: .flight)
        let ledger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let snapshot = try reviewedSnapshot(ledger: ledger, controllingMilestone: .boarding, securityAllowance: 1_000)
        let binding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: snapshot, into: bindingLedger))
        let outcome = resolver.resolve(
            segment: segment,
            transportSnapshot: snapshot,
            transportLedger: ledger,
            transportBinding: binding,
            transportBindingLedger: bindingLedger,
            weather: .unavailable(.available),
            clock: FixedClock(now: now)
        )
        guard case let .ready(projection) = outcome else { Issue.record("Expected trusted projection"); return }
        #expect(projection.controllingMilestone == .boarding)
        #expect(projection.leaveBy == now.addingTimeInterval(1_980))
        #expect(projection.leaveBy! < snapshot.airport!.boardingAt)
        #expect(snapshot.airport!.boardingAt < snapshot.airport!.departureAt)
        #expect(projection.transportMode == .drive)
    }

    @Test func changedAndConflictingItineraryEvidenceCannotRemainReady() throws {
        let ledger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let snapshot = try reviewedSnapshot(ledger: ledger, controllingMilestone: .boarding)
        let original = try makeSegment(kind: .flight)
        let binding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: original, snapshot: snapshot, into: bindingLedger))

        let changed = try makeSegment(kind: .flight, status: .changed)
        let conflict = try makeSegment(kind: .flight, reviewState: .conflicting)
        for segment in [changed, conflict] {
            let outcome = resolver.resolve(segment: segment, transportSnapshot: snapshot, transportLedger: ledger, transportBinding: binding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
            guard case let .manualFallback(_, reasons) = outcome else { Issue.record("Expected fallback"); continue }
            #expect(reasons.contains(segment.status == .changed ? .changedSource : .conflictingSource))
        }
    }

    @Test func mismatchedBindingOrExpiredTransportCannotSilentlyReplaceFacts() throws {
        let ledger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let snapshot = try reviewedSnapshot(ledger: ledger, controllingMilestone: .boarding)
        let original = try makeSegment(kind: .flight)
        let changedEvidence = try makeSegment(kind: .flight, evidenceID: "evidence-v2")
        let binding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: original, snapshot: snapshot, into: bindingLedger))
        let mismatch = resolver.resolve(segment: changedEvidence, transportSnapshot: snapshot, transportLedger: ledger, transportBinding: binding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, mismatchReasons) = mismatch else { Issue.record("Expected binding fallback"); return }
        #expect(mismatchReasons == [.transportEvidenceChanged])

        let expired = resolver.resolve(segment: original, transportSnapshot: snapshot, transportLedger: ledger, transportBinding: binding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now.addingTimeInterval(1_801)))
        guard case let .manualFallback(_, expiredReasons) = expired else { Issue.record("Expected expiry fallback"); return }
        #expect(expiredReasons == [.transportUnavailable])
    }

    @Test func substitutedOrRevokedBindingAuthorityFailsClosedDistinctly() throws {
        let transportLedger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let segment = try makeSegment(kind: .flight)
        let snapshot = try reviewedSnapshot(ledger: transportLedger, controllingMilestone: .boarding)
        let binding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: snapshot, into: bindingLedger))
        let substituted = ReviewedTransportTravelBindingAuthority.substituteFixtureAuthority(binding)
        let collision = resolver.resolve(segment: segment, transportSnapshot: snapshot, transportLedger: transportLedger, transportBinding: substituted, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, collisionReasons) = collision else { Issue.record("Expected collision fallback"); return }
        #expect(collisionReasons == [.transportCollision])

        ReviewedTransportTravelBindingAuthority.revokeFixture(binding, from: bindingLedger)
        let revoked = resolver.resolve(segment: segment, transportSnapshot: snapshot, transportLedger: transportLedger, transportBinding: binding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, revokedReasons) = revoked else { Issue.record("Expected revocation fallback"); return }
        #expect(revokedReasons == [.transportBindingRevoked])
    }

    @Test func rotatedBindingGenerationRejectsAFormerlyValidBinding() throws {
        let transportLedger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let segment = try makeSegment(kind: .flight)
        let snapshot = try reviewedSnapshot(ledger: transportLedger, controllingMilestone: .boarding)
        let binding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: snapshot, into: bindingLedger))
        ReviewedTransportTravelBindingAuthority.invalidateFixtureGeneration(in: bindingLedger)
        let outcome = resolver.resolve(segment: segment, transportSnapshot: snapshot, transportLedger: transportLedger, transportBinding: binding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, reasons) = outcome else { Issue.record("Expected generation collision fallback"); return }
        #expect(reasons == [.transportCollision])
    }

    @Test func correctionAndReplayRemainVisibleInsteadOfReplacingCurrentFacts() throws {
        let transportLedger = TransportReadinessLedger()
        let bindingLedger = ReviewedTransportTravelBindingLedger()
        let segment = try makeSegment(kind: .flight)
        let original = try reviewedSnapshot(ledger: transportLedger, controllingMilestone: .boarding)
        _ = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: original, into: bindingLedger))
        let correction = try reviewedSnapshot(ledger: transportLedger, controllingMilestone: .boarding, requestID: "route-v2", correctionOf: original.requestID)
        let correctionBinding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: correction, into: bindingLedger))
        let correctionOutcome = resolver.resolve(segment: segment, transportSnapshot: correction, transportLedger: transportLedger, transportBinding: correctionBinding, transportBindingLedger: bindingLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, correctionReasons) = correctionOutcome else { Issue.record("Expected correction fallback"); return }
        #expect(correctionReasons == [.transportCorrection])

        let replayLedger = ReviewedTransportTravelBindingLedger()
        let replayBinding = try #require(ReviewedTransportTravelBindingAuthority.issueFixture(segment: segment, snapshot: correction, into: replayLedger))
        ReviewedTransportTravelBindingAuthority.markFixtureRequestSeen(original.requestID, in: replayLedger)
        let replay = resolver.resolve(segment: segment, transportSnapshot: original, transportLedger: transportLedger, transportBinding: replayBinding, transportBindingLedger: replayLedger, weather: .unavailable(.available), clock: FixedClock(now: now))
        guard case let .manualFallback(_, replayReasons) = replay else { Issue.record("Expected replay fallback"); return }
        #expect(replayReasons == [.transportReplay])
    }

    @Test func liveProviderIsUnavailableUntilAnAuthorityOwnedSelectionExists() {
        #expect(LiveTravelProviderRuntimeBoundary.selectedProvider() == nil)
    }

    private var resolver: TravelReadinessProjectionResolver { .init() }

    private func makeSegment(
        kind: TravelItinerarySegmentKind,
        status: TravelItineraryStatus = .scheduled,
        reviewState: TravelItineraryReviewState = .current,
        evidenceID: String = "evidence-v1"
    ) throws -> TravelItinerarySegment {
        let tripID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let evidence = try TravelItineraryEvidence(id: evidenceID, sourceID: "calendar.shared", observedAt: now, version: evidenceID)
        let occurrence = try TravelItineraryOccurrence(sourceID: "calendar.shared", sourceOccurrenceID: "occurrence-1", version: evidenceID)
        func moment(_ kind: TravelItineraryMomentKind, _ offset: TimeInterval) throws -> TravelItineraryMoment {
            try .init(kind: kind, instant: now.addingTimeInterval(offset), timeZoneIdentifier: "America/Chicago", evidenceID: evidenceID)
        }
        let moments: [TravelItineraryMoment] = switch kind {
        case .flight: [try moment(.boarding, 4_000)]
        case .lodging: [try moment(.checkInOpens, 3_000), try moment(.checkOut, 5_000)]
        case .rail: [try moment(.departure, 4_000), try moment(.arrival, 5_000)]
        case .rentalCar: [try moment(.pickup, 4_000), try moment(.returnAt, 5_000)]
        case .groundTransfer: [try moment(.pickup, 4_000), try moment(.arrival, 5_000)]
        default: [try moment(.start, 4_000)]
        }
        return try .init(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            tripID: tripID,
            kind: kind,
            title: kind.rawValue,
            status: status,
            reviewState: reviewState,
            sortOrdinal: 0,
            occurrence: occurrence,
            sourceEvidence: [evidence],
            facts: [try .init(kind: .status, value: status.rawValue, evidenceID: evidenceID)],
            moments: moments
        )
    }

    private func reviewedSnapshot(
        ledger: TransportReadinessLedger,
        controllingMilestone: TransportMilestone,
        requestID: String = "route-v1",
        correctionOf: String? = nil,
        securityAllowance: TimeInterval = 600
    ) throws -> TransportReadinessSnapshot {
        let airport = TransportAirportMilestones(
            timeZoneID: "America/Chicago",
            airportArrivalAt: now.addingTimeInterval(3_600),
            checkInDeadlineAt: now.addingTimeInterval(3_900),
            securityCompleteAt: now.addingTimeInterval(4_100),
            boardingAt: now.addingTimeInterval(4_300),
            departureAt: now.addingTimeInterval(4_500)
        )
        let constraints = TransportConstraints(mobility: [.stepFree], accessibility: [.elevator], vehicle: [.personalVehicle], baggage: [.checkedBag])
        let origin = TransportPlace(opaqueID: "home", label: "Home", timeZoneID: "America/Chicago")
        let destination = TransportPlace(opaqueID: "airport", label: "Airport", timeZoneID: "America/Chicago")
        let leg = TransportRouteLeg(
            id: "drive", kind: .drive, origin: origin, destination: destination, duration: 1_200,
            evidence: .init(snapshotID: requestID, sourceID: "review", sourceVersion: "v1", legID: "drive", mode: .drive, originID: "home", destinationID: "airport", constraintDigest: constraints.digest, constraintDisposition: .applied, observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_800), state: .available)
        )
        let routeDigest = TransportReadinessAuthority.canonicalRouteDigest([leg])
        let allowances = [
            allowance("parking", .parkingOrDropOff, .airportArrival, airport.airportArrivalAt, 60, routeDigest, requestID),
            allowance("personal", .personalBuffer, .airportArrival, airport.airportArrivalAt, 60, routeDigest, requestID),
            allowance("security", .security, controllingMilestone == .boarding ? .boarding : .securityComplete, controllingMilestone == .boarding ? airport.boardingAt : airport.securityCompleteAt, securityAllowance, routeDigest, requestID)
        ]
        let draft = TransportReadinessDraft(version: 3, requestID: requestID, correctionOfRequestID: correctionOf, selectedMode: .drive, origin: origin, destination: destination, constraints: constraints, legs: [leg], allowances: allowances, airport: airport, connection: nil, generatedAt: now, expiresAt: now.addingTimeInterval(1_800))
        let receipt = TransportReadinessFixtureReviewIssuer.issue(for: draft, ledger: ledger, reviewedAt: now)
        guard case let .accepted(snapshot) = TransportReadinessAuthority.review(draft, receipt: receipt, into: ledger, now: now) else { throw ProjectionFixtureError.rejected }
        return snapshot
    }

    private func allowance(_ id: String, _ kind: TransportAllowanceKind, _ milestone: TransportMilestone, _ target: Date, _ duration: TimeInterval, _ routeDigest: String, _ requestID: String) -> TransportReviewedAllowance {
        .init(id: id, kind: kind, deadline: .airportArrival, order: ["parking": 0, "personal": 1, "security": 2][id]!, duration: duration, evidence: .init(snapshotID: "allowance-\(requestID)-\(id)", sourceID: "review", sourceVersion: "v1", requestID: requestID, routeDigest: routeDigest, targetMilestone: milestone, targetAt: target, allowanceID: id, kind: kind, deadline: .airportArrival, routeLegID: nil, targetTimeZoneID: "America/Chicago", observedAt: now, issuedAt: now, freshThrough: now.addingTimeInterval(900), expiresAt: now.addingTimeInterval(1_800)))
    }
}

private struct FixedClock: TransportReadinessClock { let value: Date; init(now: Date) { value = now }; func now() -> Date { value } }
private enum ProjectionFixtureError: Error { case rejected }
