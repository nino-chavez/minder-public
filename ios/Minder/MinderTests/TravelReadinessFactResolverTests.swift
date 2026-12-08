import Foundation
import Testing
@testable import Minder

@MainActor
struct TravelReadinessFactResolverTests {
    private let resolver = TravelReadinessFactResolver()
    private let target = ExactTargetIdentity(kind: .calendarEvent, opaqueID: "travel|flight-481|1800000000")

    @Test func exactCurrentBoardingFactBuildsAVerifiableTargetInsteadOfUsingDeparture() throws {
        let facts = makeFacts([
            field(.departure, .instant(time(900))),
            field(.boarding, .instant(time(840)))
        ])

        let result = resolver.resolve(facts: facts, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60)

        guard case let .ready(readiness) = result else {
            Issue.record("Expected exact boarding target, got \(result)")
            return
        }
        #expect(readiness.exactTarget == target)
        #expect(readiness.milestone == .boarding)
        #expect(readiness.boardingAt == time(840))
        #expect(readiness.departureAt == time(900))
        #expect(readiness.airportReadyAt == time(810))
        #expect(!readiness.isDepartureFallback)
        #expect(readiness.sourceEvidenceIDs.count == 1)
    }

    @Test func agreeingDuplicateSourcesRetainBothProvenanceIDsAndConflictsFailClosed() throws {
        let departure = field(.departure, .instant(time(900)), fingerprint: "departure-900")
        let boarding = field(.boarding, .instant(time(840)), fingerprint: "boarding-840")
        let first = source(id: "10000000-0000-4000-8000-000000000001", fields: [departure, boarding])
        let second = source(id: "10000000-0000-4000-8000-000000000002", version: "trip-v2", fields: [boarding])
        let agreeing = FlightReadinessFactsBuilder().build(exactTarget: target, evidence: [first, second])

        guard case let .ready(ready) = resolver.resolve(facts: agreeing, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) else {
            Issue.record("Expected agreeing facts to resolve")
            return
        }
        #expect(ready.sourceEvidenceIDs == [first.id, second.id].sorted { $0.rawValue.uuidString < $1.rawValue.uuidString })
        #expect(ready.evidenceSignature.contains(agreeing.evidenceSignature))

        let conflicting = FlightReadinessFactsBuilder().build(
            exactTarget: target,
            evidence: [first, source(id: "10000000-0000-4000-8000-000000000003", fields: [field(.boarding, .instant(time(830)), fingerprint: "boarding-830")])]
        )
        #expect(resolver.resolve(facts: conflicting, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.conflictingFact(.boarding)]))
    }

    @Test func fullOperationalEvidenceSetBindsNonSelectedFactsAndEarliestCandidateUsesAllBuffers() throws {
        let departureSource = source(
            id: "10000000-0000-4000-8000-000000000011",
            fields: [field(.departure, .instant(time(900)))]
        )
        let airportSource = source(
            id: "10000000-0000-4000-8000-000000000012",
            fields: [field(.airportReady, .instant(time(790)))]
        )
        let checkInSource = source(
            id: "10000000-0000-4000-8000-000000000013",
            fields: [field(.checkInDeadline, .instant(time(780)))]
        )
        let boardingSource = source(
            id: "10000000-0000-4000-8000-000000000014",
            fields: [field(.boarding, .instant(time(840)))]
        )
        let facts = FlightReadinessFactsBuilder().build(
            exactTarget: target,
            evidence: [departureSource, airportSource, checkInSource, boardingSource]
        )

        guard case let .ready(readiness) = resolver.resolve(
            facts: facts,
            profile: try profile(),
            airport: try airport(),
            now: time(360),
            maximumEvidenceAge: 60 * 60
        ) else {
            Issue.record("Expected multi-milestone facts to resolve")
            return
        }

        // Check-in at 780 minus the 30-minute security allowance beats the
        // explicit airport-ready (790) and boarding (840) candidates.
        #expect(readiness.milestone == .checkInDeadline)
        #expect(readiness.airportReadyAt == time(750))
        #expect(readiness.routeArrivalTarget == time(710)) // -15 parking/transit, -25 personal
        #expect(readiness.sourceEvidenceIDs == [
            departureSource.id,
            airportSource.id,
            checkInSource.id,
            boardingSource.id
        ].sorted { $0.rawValue.uuidString < $1.rawValue.uuidString })
    }

    @Test func staleMissingAndMismatchedFactsNeverProduceATarget() throws {
        let stale = makeFacts([field(.boarding, .instant(time(840)), observedAt: time(100))])
        #expect(resolver.resolve(facts: stale, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.staleFact(.boarding)]))

        let missing = makeFacts([])
        #expect(resolver.resolve(facts: missing, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.missingOperationalMilestone]))

        let wrong = SourceEvidence(
            id: SourceEvidenceID(rawValue: UUID(uuidString: "10000000-0000-4000-8000-000000000004")!),
            configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "calendar"),
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: "calendar-source"),
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: "another-flight"),
            recordKind: .calendarEvent,
            fieldEvidence: [field(.boarding, .instant(time(840)))],
            observedAt: time(350),
            sourceVersion: "calendar-v1"
        )
        let mismatch = FlightReadinessFactsBuilder().build(exactTarget: target, evidence: [wrong])
        #expect(resolver.resolve(facts: mismatch, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.mismatchedTargetEvidence]))
    }

    @Test func gateNeedsATimestampAndFrozenTargetContractStillRefusesGateOnlyGuidance() throws {
        let opaqueGate = makeFacts([field(.gateReady, .text("A12"))])
        #expect(resolver.resolve(facts: opaqueGate, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.invalidFact(.gateReady)]))

        let timestampedGate = makeFacts([field(.gateReady, .instant(time(825)))])
        #expect(resolver.resolve(facts: timestampedGate, profile: try profile(), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.requiresGateReadyTargetContract]))
    }

    @Test func departureFallbackNeedsReviewedLeadAndRemainsExplicitlyLabeled() throws {
        let departureOnly = makeFacts([field(.departure, .instant(time(900)))])
        #expect(resolver.resolve(facts: departureOnly, profile: try profile(lead: nil), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) == .unresolved([.missingReviewedDepartureLead]))

        guard case let .ready(fallback) = resolver.resolve(facts: departureOnly, profile: try profile(lead: 120 * 60), airport: try airport(), now: time(360), maximumEvidenceAge: 60 * 60) else {
            Issue.record("Expected reviewed departure fallback")
            return
        }
        #expect(fallback.milestone == .reviewedDepartureLead)
        #expect(fallback.airportReadyAt == time(780))
        #expect(fallback.isDepartureFallback)
        #expect(fallback.boardingAt == nil)
    }

    @Test func absoluteTimeOrderingAndNegativeDurationsFailClosedAcrossTimezoneBoundaries() throws {
        let departure = Date(timeIntervalSince1970: 1_731_199_200) // 2024-11-03 07:00:00 UTC, after US DST fall-back
        let boarding = departure.addingTimeInterval(-60)
        let valid = makeFacts([field(.departure, .instant(departure)), field(.boarding, .instant(boarding))])
        guard case let .ready(target) = resolver.resolve(facts: valid, profile: try profile(), airport: try airport(), now: departure.addingTimeInterval(-1_800), maximumEvidenceAge: 60 * 60) else {
            Issue.record("Absolute instants across a timezone boundary should retain their ordering")
            return
        }
        #expect(target.boardingAt == boarding)

        let inverted = makeFacts([field(.departure, .instant(departure)), field(.boarding, .instant(departure))])
        #expect(resolver.resolve(facts: inverted, profile: try profile(), airport: try airport(), now: departure.addingTimeInterval(-1_800), maximumEvidenceAge: 60 * 60) == .unresolved([.invalidOrdering(earlier: .boarding, later: .departure)]))

        #expect(ReviewedReadinessDuration(
            evidence: reviewedDurationEvidence(.securityCheckInBuffer, seconds: -1),
            expectedMeaning: .securityCheckInBuffer
        ) == nil)
        #expect(resolver.resolve(facts: valid, profile: try profile(), airport: try airport(), now: departure.addingTimeInterval(-1_800), maximumEvidenceAge: -1) == .unresolved([.invalidDuration(.routeDuration)]))
    }

    private func makeFacts(_ fields: [FieldEvidence]) -> FlightReadinessFacts {
        FlightReadinessFactsBuilder().build(exactTarget: target, evidence: fields.isEmpty ? [] : [source(fields: fields)])
    }

    private func source(id: String = "10000000-0000-4000-8000-000000000010", version: String = "calendar-v1", fields: [FieldEvidence]) -> SourceEvidence {
        SourceEvidence(
            id: SourceEvidenceID(rawValue: UUID(uuidString: id)!),
            configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "calendar"),
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: "calendar-source"),
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: target.opaqueID),
            recordKind: .calendarEvent,
            fieldEvidence: fields,
            observedAt: time(350),
            sourceVersion: version
        )
    }

    private func field(_ meaning: SourceFieldMeaning, _ value: SourceFieldValue, fingerprint: String? = nil, observedAt: Date? = nil) -> FieldEvidence {
        FieldEvidence(
            meaning: meaning,
            kind: .sourceField,
            opaqueFieldReference: "opaque-\(meaning.rawValue)",
            valueFingerprint: fingerprint ?? "\(meaning.rawValue)-\(String(describing: value))",
            value: value,
            visibility: .activeView,
            observedAt: observedAt ?? time(350),
            sourceVersion: "calendar-v1"
        )
    }

    private func profile(lead: Int? = 120 * 60) throws -> ReadinessProfile {
        let preferred: ReviewedReadinessDuration?
        if let lead {
            guard let value = ReviewedReadinessDuration(
                evidence: reviewedDurationEvidence(.airportReady, seconds: lead),
                expectedMeaning: .airportReady
            ) else {
                throw ResolverTestError.invalidFixture
            }
            preferred = value
        } else {
            preferred = nil
        }
        guard let security = ReviewedReadinessDuration(evidence: reviewedDurationEvidence(.securityCheckInBuffer, seconds: 30 * 60), expectedMeaning: .securityCheckInBuffer),
              let parking = ReviewedReadinessDuration(evidence: reviewedDurationEvidence(.parkingTransitBuffer, seconds: 15 * 60), expectedMeaning: .parkingTransitBuffer),
              let personal = ReviewedReadinessDuration(evidence: reviewedDurationEvidence(.personalBuffer, seconds: 25 * 60), expectedMeaning: .personalBuffer),
              let profile = ReadinessProfile(
            scope: .thisFlight(target),
            preferredAirportArrivalLead: preferred,
            securityCheckInBuffer: security,
            parkingTransitBuffer: parking,
            personalBuffer: personal,
            reviewedAt: time(350)
        ) else {
            throw ResolverTestError.invalidFixture
        }
        return profile
    }

    private func reviewedDurationEvidence(_ meaning: SourceFieldMeaning, seconds: Int) -> FieldEvidence {
        FieldEvidence(
            meaning: meaning,
            kind: .reviewedValue,
            opaqueFieldReference: "reviewed-\(meaning.rawValue)",
            valueFingerprint: "reviewed-\(meaning.rawValue)-\(seconds)",
            value: .durationSeconds(seconds),
            visibility: .activeView,
            observedAt: time(350),
            sourceVersion: "review-v1"
        )
    }

    private func airport() throws -> ReviewedAirportDestination {
        guard let airport = ReviewedAirportDestination(
            exactTarget: target,
            destination: ExactDestination(name: "Example Airport", displayAddress: "1 Terminal Way", latitude: 41.9742, longitude: -87.9073),
            evidence: FieldEvidence(meaning: .location, kind: .reviewedValue, opaqueFieldReference: "airport", valueFingerprint: "airport-v1", value: .text("Example Airport"), visibility: .activeView, observedAt: time(350), sourceVersion: "review-v1"),
            reviewedAt: time(350)
        ) else {
            throw ResolverTestError.invalidFixture
        }
        return airport
    }

    private func time(_ minute: Int) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + TimeInterval(minute * 60))
    }
}

private enum ResolverTestError: Error {
    case invalidFixture
}
