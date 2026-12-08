import Foundation
@testable import Minder

enum TravelItineraryFixtures {
    static let tripID = UUID(uuidString: "10000000-0000-4000-8000-000000000100")!
    static let base = Date(timeIntervalSince1970: 1_800_000_000)

    static func time(_ minutes: TimeInterval) -> Date {
        base.addingTimeInterval(minutes * 60)
    }

    static func evidence(_ id: String = "evidence-1", sourceID: String = "calendar-family") throws -> TravelItineraryEvidence {
        try .init(id: id, sourceID: sourceID, observedAt: base, version: "v1")
    }

    static func moment(
        _ kind: TravelItineraryMomentKind,
        _ minutes: TimeInterval,
        timeZoneIdentifier: String = "America/Chicago",
        evidenceID: String = "evidence-1"
    ) throws -> TravelItineraryMoment {
        try .init(kind: kind, instant: time(minutes), timeZoneIdentifier: timeZoneIdentifier, evidenceID: evidenceID)
    }

    static func segment(
        id: UUID = UUID(),
        tripID: UUID = TravelItineraryFixtures.tripID,
        kind: TravelItinerarySegmentKind,
        title: String? = nil,
        status: TravelItineraryStatus = .scheduled,
        availability: TravelItineraryAvailability = .available,
        reviewState: TravelItineraryReviewState = .current,
        sortOrdinal: Int,
        occurrence: TravelItineraryOccurrence? = nil,
        evidenceSourceID: String = "calendar-family",
        facts: [TravelItineraryFact] = [],
        includesStatusFact: Bool = true,
        moments: [TravelItineraryMoment]
    ) throws -> TravelItinerarySegment {
        try .init(
            id: id,
            tripID: tripID,
            kind: kind,
            title: title ?? kind.rawValue,
            status: status,
            availability: availability,
            reviewState: reviewState,
            sortOrdinal: sortOrdinal,
            occurrence: try occurrence ?? .init(sourceID: "calendar-family", sourceOccurrenceID: "occurrence-\(sortOrdinal)", version: "v1"),
            sourceEvidence: [try evidence(sourceID: evidenceSourceID)],
            facts: try (includesStatusFact ? [TravelItineraryFact(kind: .status, value: status.rawValue, evidenceID: "evidence-1")] : []) + facts,
            moments: moments
        )
    }

    static func lodging(sortOrdinal: Int = 10) throws -> TravelItinerarySegment {
        try segment(
            kind: .lodging,
            title: "Hotel",
            sortOrdinal: sortOrdinal,
            moments: [try moment(.checkInOpens, 60, timeZoneIdentifier: "America/New_York"), try moment(.checkOut, 2_940, timeZoneIdentifier: "America/New_York")]
        )
    }

    static func groundTransfer(sortOrdinal: Int = 20) throws -> TravelItinerarySegment {
        try segment(
            kind: .groundTransfer,
            title: "Airport car",
            sortOrdinal: sortOrdinal,
            moments: [try moment(.pickup, 30), try moment(.arrival, 55)]
        )
    }
}
