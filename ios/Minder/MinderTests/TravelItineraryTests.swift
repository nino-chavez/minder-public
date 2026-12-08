import Foundation
import Testing
@testable import Minder

@MainActor
struct TravelItineraryTests {
    @Test func acceptsEachProviderNeutralSegmentKindWithItsOwnOperationalMeaning() throws {
        let segments = [
            try TravelItineraryFixtures.segment(kind: .flight, sortOrdinal: 0, moments: [try TravelItineraryFixtures.moment(.checkInOpens, 10), try TravelItineraryFixtures.moment(.boarding, 20), try TravelItineraryFixtures.moment(.departure, 30), try TravelItineraryFixtures.moment(.arrival, 90)]),
            try TravelItineraryFixtures.lodging(),
            try TravelItineraryFixtures.segment(kind: .rail, sortOrdinal: 30, moments: [try TravelItineraryFixtures.moment(.stationArrival, 3_000), try TravelItineraryFixtures.moment(.departure, 3_010), try TravelItineraryFixtures.moment(.arrival, 3_100)]),
            try TravelItineraryFixtures.segment(kind: .rentalCar, sortOrdinal: 40, moments: [try TravelItineraryFixtures.moment(.pickup, 3_110), try TravelItineraryFixtures.moment(.returnAt, 4_000)]),
            try TravelItineraryFixtures.groundTransfer(sortOrdinal: 45),
            try TravelItineraryFixtures.segment(kind: .parking, sortOrdinal: 50, moments: [try TravelItineraryFixtures.moment(.start, 4_010), try TravelItineraryFixtures.moment(.end, 4_100)]),
            try TravelItineraryFixtures.segment(kind: .cruiseOrFerry, sortOrdinal: 60, moments: [try TravelItineraryFixtures.moment(.boarding, 4_110), try TravelItineraryFixtures.moment(.departure, 4_120), try TravelItineraryFixtures.moment(.arrival, 4_300)]),
            try TravelItineraryFixtures.segment(kind: .activity, sortOrdinal: 70, moments: [try TravelItineraryFixtures.moment(.start, 4_310), try TravelItineraryFixtures.moment(.end, 4_370)]),
            try TravelItineraryFixtures.segment(kind: .restaurant, sortOrdinal: 80, moments: [try TravelItineraryFixtures.moment(.start, 4_380)]),
            try TravelItineraryFixtures.segment(kind: .meeting, sortOrdinal: 90, moments: [try TravelItineraryFixtures.moment(.start, 4_390)]),
            try TravelItineraryFixtures.segment(kind: .note, sortOrdinal: 100, moments: [])
        ]

        let itinerary = try TravelItinerary(id: TravelItineraryFixtures.tripID, segments: segments)
        #expect(Set(itinerary.orderedSegments.map(\.kind)) == Set(TravelItinerarySegmentKind.allCases))
        #expect(segments[0].facts.first?.kind == .status)
        #expect(segments[0].moment(.boarding)?.timeZoneIdentifier == "America/Chicago")
        #expect(segments[3].moment(.returnAt) != nil)
    }

    @Test func rejectsCollapsedOrUntraceableMomentsDeterministically() throws {
        #expect(throws: TravelItineraryValidationError.unsupportedMoment(.lodging, .departure)) {
            try TravelItineraryFixtures.segment(kind: .lodging, sortOrdinal: 0, moments: [try TravelItineraryFixtures.moment(.departure, 10)])
        }
        #expect(throws: TravelItineraryValidationError.missingOperationalMoment(.groundTransfer)) {
            try TravelItineraryFixtures.segment(kind: .groundTransfer, sortOrdinal: 0, moments: [try TravelItineraryFixtures.moment(.pickup, 10)])
        }
        #expect(throws: TravelItineraryValidationError.invalidMomentOrder(.checkInOpens, .checkOut)) {
            try TravelItineraryFixtures.segment(kind: .lodging, sortOrdinal: 0, moments: [try TravelItineraryFixtures.moment(.checkInOpens, 60), try TravelItineraryFixtures.moment(.checkOut, 30)])
        }
        #expect(throws: TravelItineraryValidationError.invalidTimeZone(.boarding)) {
            try TravelItineraryFixtures.moment(.boarding, 10, timeZoneIdentifier: "Invalid/Zone")
        }
    }

    @Test func orderedItineraryKeepsLodgingAndGroundReadinessSeparate() throws {
        let ground = try TravelItineraryFixtures.groundTransfer(sortOrdinal: 20)
        let lodging = try TravelItineraryFixtures.lodging(sortOrdinal: 10)
        let itinerary = try TravelItinerary(id: TravelItineraryFixtures.tripID, segments: [ground, lodging])
        let resolver = TravelItineraryReadinessResolver()

        #expect(itinerary.orderedSegments.map(\.id) == [ground.id, lodging.id])
        #expect(resolver.readiness(for: lodging, after: TravelItineraryFixtures.time(0)) == .ready(.init(segmentID: lodging.id, segmentKind: .lodging, milestone: try TravelItineraryFixtures.moment(.checkInOpens, 60, timeZoneIdentifier: "America/New_York"))))
        #expect(resolver.readiness(for: ground, after: TravelItineraryFixtures.time(0)) == .ready(.init(segmentID: ground.id, segmentKind: .groundTransfer, milestone: try TravelItineraryFixtures.moment(.pickup, 30))))
    }

    @Test func cancelledOfflineAndUnavailableRemainDistinctOutcomes() throws {
        let cancelled = try TravelItineraryFixtures.segment(kind: .note, status: .cancelled, sortOrdinal: 0, moments: [])
        let offline = try TravelItineraryFixtures.segment(kind: .note, availability: .offline, sortOrdinal: 1, moments: [])
        let unavailable = try TravelItineraryFixtures.segment(kind: .note, availability: .unavailable, sortOrdinal: 2, moments: [])
        let resolver = TravelItineraryReadinessResolver()

        #expect(resolver.readiness(for: cancelled, after: TravelItineraryFixtures.base) == .cancelled)
        #expect(resolver.readiness(for: offline, after: TravelItineraryFixtures.base) == .offline)
        #expect(resolver.readiness(for: unavailable, after: TravelItineraryFixtures.base) == .unavailable)
    }

    @Test func hotelFactsAndExplicitCheckInDeadlinesRemainEvidenceBound() throws {
        let facts = [
            try TravelItineraryFact(kind: .property, value: "Minder Hotel", evidenceID: "evidence-1"),
            try TravelItineraryFact(kind: .provider, value: "Hotel direct", evidenceID: "evidence-1"),
            try TravelItineraryFact(kind: .address, value: "123 Lake Street", evidenceID: "evidence-1"),
            try TravelItineraryFact(kind: .phone, value: "+1 312 555 0100", evidenceID: "evidence-1"),
            try TravelItineraryFact(kind: .confirmation, value: "ABC123", evidenceID: "evidence-1"),
            try TravelItineraryFact(kind: .sourceLink, value: "https://example.com/reservation", evidenceID: "evidence-1")
        ]
        let hotel = try TravelItineraryFixtures.segment(
            kind: .lodging,
            status: .changed,
            sortOrdinal: 1,
            facts: facts,
            moments: [try TravelItineraryFixtures.moment(.checkInOpens, 10), try TravelItineraryFixtures.moment(.checkInDeadline, 15), try TravelItineraryFixtures.moment(.checkOut, 2_000)]
        )
        let flight = try TravelItineraryFixtures.segment(
            kind: .flight,
            sortOrdinal: 2,
            moments: [try TravelItineraryFixtures.moment(.checkInOpens, 20), try TravelItineraryFixtures.moment(.checkInDeadline, 50), try TravelItineraryFixtures.moment(.bagDropDeadline, 55), try TravelItineraryFixtures.moment(.gateReady, 60), try TravelItineraryFixtures.moment(.boarding, 70), try TravelItineraryFixtures.moment(.departure, 80)]
        )

        #expect(hotel.facts.map(\.kind) == [.status, .property, .provider, .address, .phone, .confirmation, .sourceLink])
        #expect(TravelItineraryReadinessResolver().readiness(for: hotel, after: TravelItineraryFixtures.time(5)) == .changed)
        #expect(TravelItineraryReadinessResolver().readiness(for: flight, after: TravelItineraryFixtures.time(45)) == .ready(.init(segmentID: flight.id, segmentKind: .flight, milestone: try TravelItineraryFixtures.moment(.checkInDeadline, 50))))
    }

    @Test func multiLegCorrectionsConflictsAndReviewStatesNeverSilentlyMerge() throws {
        let first = try TravelItineraryFixtures.segment(
            id: UUID(uuidString: "10000000-0000-4000-8000-000000000201")!,
            kind: .rail,
            sortOrdinal: 20,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "rail-1", version: "v1"),
            moments: [try TravelItineraryFixtures.moment(.stationArrival, 100), try TravelItineraryFixtures.moment(.departure, 110), try TravelItineraryFixtures.moment(.transferDeparture, 200), try TravelItineraryFixtures.moment(.minimumChangeComplete, 250), try TravelItineraryFixtures.moment(.arrival, 300)]
        )
        let corrected = try TravelItineraryFixtures.segment(
            kind: .rail,
            sortOrdinal: 20,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "rail-1", version: "v2", replacesVersion: "v1"),
            moments: [try TravelItineraryFixtures.moment(.departure, 110), try TravelItineraryFixtures.moment(.arrival, 310)]
        )
        let conflict = try TravelItineraryFixtures.segment(
            kind: .rail,
            sortOrdinal: 21,
            occurrence: try .init(sourceID: "shared-calendar", sourceOccurrenceID: "rail-1", version: "v2", replacesVersion: "v1"),
            evidenceSourceID: "shared-calendar",
            moments: [try TravelItineraryFixtures.moment(.departure, 110), try TravelItineraryFixtures.moment(.arrival, 310)]
        )
        let resolver = TravelItineraryReadinessResolver()
        let stale = try TravelItineraryFixtures.segment(kind: .note, reviewState: .stale, sortOrdinal: 30, moments: [])
        let unsupported = try TravelItineraryFixtures.segment(kind: .note, reviewState: .unsupported, sortOrdinal: 31, moments: [])
        let conflicting = try TravelItineraryFixtures.segment(kind: .note, reviewState: .conflicting, sortOrdinal: 32, moments: [])

        #expect(TravelItineraryReconciler().reconcile(existing: first, incoming: corrected) == .replace(previousSegmentID: first.id))
        #expect(TravelItineraryReconciler().reconcile(existing: first, incoming: conflict) == .conflict(previousSegmentID: first.id))
        #expect(resolver.readiness(for: stale, after: TravelItineraryFixtures.base) == .stale)
        #expect(resolver.readiness(for: unsupported, after: TravelItineraryFixtures.base) == .unsupported)
        #expect(resolver.readiness(for: conflicting, after: TravelItineraryFixtures.base) == .conflicting)
    }

    @Test func absoluteInstantsOrderTimeZonesBeforeManualOrdinals() throws {
        let later = try TravelItineraryFixtures.segment(kind: .meeting, sortOrdinal: 0, moments: [try TravelItineraryFixtures.moment(.start, 120, timeZoneIdentifier: "America/Los_Angeles")])
        let earlier = try TravelItineraryFixtures.segment(kind: .meeting, sortOrdinal: 100, moments: [try TravelItineraryFixtures.moment(.start, 60, timeZoneIdentifier: "America/New_York")])
        let note = try TravelItineraryFixtures.segment(kind: .note, sortOrdinal: -1, moments: [])
        let itinerary = try TravelItinerary(id: TravelItineraryFixtures.tripID, segments: [later, note, earlier])

        #expect(itinerary.orderedSegments.map(\.id) == [earlier.id, later.id, note.id])
    }

    @Test func finalContractRejectsAmbiguousLinksAndPreservesExplicitLodgingDeadlines() throws {
        #expect(throws: TravelItineraryValidationError.invalidSourceLink) {
            try TravelItineraryFact(kind: .sourceLink, value: "http://example.com", evidenceID: "evidence-1")
        }
        #expect(throws: TravelItineraryValidationError.invalidReplacementLineage) {
            try TravelItineraryOccurrence(sourceID: "calendar-family", sourceOccurrenceID: "same", version: "v1", replacesVersion: "v1")
        }

        let hotel = try TravelItineraryFixtures.segment(
            kind: .lodging,
            sortOrdinal: 1,
            moments: [try TravelItineraryFixtures.moment(.checkInOpens, 10), try TravelItineraryFixtures.moment(.checkInDeadline, 20), try TravelItineraryFixtures.moment(.checkOut, 2_000)]
        )
        let resolver = TravelItineraryReadinessResolver()
        #expect(resolver.readiness(for: hotel, after: TravelItineraryFixtures.time(0)) == .ready(.init(segmentID: hotel.id, segmentKind: .lodging, milestone: try TravelItineraryFixtures.moment(.checkInOpens, 10))))
        #expect(resolver.readiness(for: hotel, after: TravelItineraryFixtures.time(15)) == .ready(.init(segmentID: hotel.id, segmentKind: .lodging, milestone: try TravelItineraryFixtures.moment(.checkInDeadline, 20))))
    }

    @Test func replaysAndTimedTiesUseStableOccurrenceIdentity() throws {
        let existing = try TravelItineraryFixtures.segment(
            id: UUID(uuidString: "10000000-0000-4000-8000-000000000301")!,
            kind: .meeting,
            sortOrdinal: 10,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "meeting-a", version: "v1"),
            moments: [try TravelItineraryFixtures.moment(.start, 30)]
        )
        let replay = try TravelItineraryFixtures.segment(
            kind: .meeting,
            sortOrdinal: 10,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "meeting-a", version: "v1"),
            moments: [try TravelItineraryFixtures.moment(.start, 30)]
        )
        let next = try TravelItineraryFixtures.segment(
            kind: .meeting,
            sortOrdinal: 10,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "meeting-b", version: "v1"),
            moments: [try TravelItineraryFixtures.moment(.start, 30)]
        )

        #expect(TravelItineraryReconciler().reconcile(existing: existing, incoming: replay) == .unchanged(previousSegmentID: existing.id))
        #expect(try TravelItinerary(id: TravelItineraryFixtures.tripID, segments: [next, existing]).orderedSegments.map(\.id) == [existing.id, next.id])
    }

    @Test func replacementAndStatusValidationFailClosedAcrossIdentityBoundaries() throws {
        let existing = try TravelItineraryFixtures.segment(
            kind: .flight,
            sortOrdinal: 1,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "flight-a", version: "v1"),
            moments: [try TravelItineraryFixtures.moment(.departure, 30)]
        )
        let crossTrip = try TravelItineraryFixtures.segment(
            tripID: UUID(uuidString: "10000000-0000-4000-8000-000000000999")!,
            kind: .flight,
            sortOrdinal: 1,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "flight-a", version: "v2", replacesVersion: "v1"),
            moments: [try TravelItineraryFixtures.moment(.departure, 30)]
        )
        #expect(TravelItineraryReconciler().reconcile(existing: existing, incoming: crossTrip) == .conflict(previousSegmentID: existing.id))
        #expect(throws: TravelItineraryValidationError.mismatchedStatusFact) {
            try TravelItineraryFixtures.segment(
                kind: .note,
                status: .scheduled,
                sortOrdinal: 2,
                facts: [try TravelItineraryFact(kind: .status, value: "changed", evidenceID: "evidence-1")],
                includesStatusFact: false,
                moments: []
            )
        }
        #expect(throws: TravelItineraryValidationError.invalidMomentOrder(.transferDeparture, .transferArrival)) {
            try TravelItineraryFixtures.segment(
                kind: .rail,
                sortOrdinal: 3,
                moments: [try TravelItineraryFixtures.moment(.departure, 30), try TravelItineraryFixtures.moment(.arrival, 100), try TravelItineraryFixtures.moment(.transferDeparture, 70), try TravelItineraryFixtures.moment(.transferArrival, 60)]
            )
        }
    }

    @Test func replayLineageAndManualOrderArePartOfExactReplayIdentity() throws {
        let existing = try TravelItineraryFixtures.segment(
            kind: .note,
            sortOrdinal: 10,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "note-a", version: "v2", replacesVersion: "v1"),
            moments: []
        )
        let differentLineage = try TravelItineraryFixtures.segment(
            kind: .note,
            sortOrdinal: 10,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "note-a", version: "v2", replacesVersion: "v0"),
            moments: []
        )
        let differentOrdinal = try TravelItineraryFixtures.segment(
            kind: .note,
            sortOrdinal: 11,
            occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "note-a", version: "v2", replacesVersion: "v1"),
            moments: []
        )

        #expect(TravelItineraryReconciler().reconcile(existing: existing, incoming: differentLineage) == .conflict(previousSegmentID: existing.id))
        #expect(TravelItineraryReconciler().reconcile(existing: existing, incoming: differentOrdinal) == .conflict(previousSegmentID: existing.id))
    }

    @Test func exactOccurrenceMustBeBackedByMatchingSourceEvidence() throws {
        #expect(throws: TravelItineraryValidationError.occurrenceSourceMismatch) {
            try TravelItineraryFixtures.segment(
                kind: .note,
                sortOrdinal: 1,
                occurrence: try .init(sourceID: "calendar-family", sourceOccurrenceID: "note-b", version: "v1"),
                evidenceSourceID: "shared-calendar",
                moments: []
            )
        }
    }
}
