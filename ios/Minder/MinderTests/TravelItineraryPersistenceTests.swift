import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct TravelItineraryPersistenceTests {
    private let tripID = UUID(uuidString: "90000000-0000-4000-8000-000000000001")!
    private let now = Date(timeIntervalSince1970: 1_800_100_000)

    @Test func persistsEveryProviderNeutralSegmentKindWithoutFlattening() throws {
        let context = try makeContext()
        for (ordinal, kind) in TravelItinerarySegmentKind.allCases.enumerated() {
            let segment = try makeSegment(kind: kind, ordinal: ordinal, minutes: TimeInterval(ordinal * 60))
            #expect(try TravelItineraryPersistenceStore.persist(segment, in: context, now: now) == .inserted(segment.id))
        }
        let itinerary = try TravelItineraryPersistenceStore.itinerary(for: tripID, in: context)
        #expect(Set(itinerary.segments.map(\.kind)) == Set(TravelItinerarySegmentKind.allCases))
        #expect(itinerary.orderedSegments.map(\.kind) == TravelItinerarySegmentKind.allCases)
        #expect(itinerary.segments.allSatisfy { $0.occurrence.sourceID == "travel-source" && $0.sourceEvidence.first?.id == "evidence" })
    }

    @Test func replacementRequiresExactOccurrenceAndVersionLineage() throws {
        let context = try makeContext()
        let originalID = UUID(uuidString: "90000000-0000-4000-8000-000000000010")!
        let original = try makeSegment(kind: .groundTransfer, ordinal: 1, id: originalID)
        #expect(try TravelItineraryPersistenceStore.persist(original, in: context, now: now) == .inserted(originalID))
        let replacement = try makeSegment(
            kind: .groundTransfer,
            ordinal: 1,
            id: UUID(uuidString: "90000000-0000-4000-8000-000000000011")!,
            occurrence: try .init(sourceID: "travel-source", sourceOccurrenceID: "occurrence-1", version: "v2", replacesVersion: "v1"),
            title: "Corrected airport transfer"
        )
        #expect(try TravelItineraryPersistenceStore.persist(replacement, in: context, now: now.addingTimeInterval(60)) == .replaced(originalID))
        let loaded = try TravelItineraryPersistenceStore.itinerary(for: tripID, in: context)
        #expect(loaded.segments.count == 1)
        #expect(loaded.segments[0].title == "Corrected airport transfer")
        #expect(loaded.segments[0].occurrence.version == "v2")

        let conflict = try makeSegment(
            kind: .groundTransfer,
            ordinal: 1,
            id: originalID,
            occurrence: try .init(sourceID: "travel-source", sourceOccurrenceID: "occurrence-1", version: "v3", replacesVersion: "v1")
        )
        #expect(try TravelItineraryPersistenceStore.persist(conflict, in: context) == .conflict(originalID))
    }

    @Test func staleOfflineUnsupportedAndConflictingStatesRoundTripExactly() throws {
        let context = try makeContext()
        let states: [(TravelItineraryAvailability, TravelItineraryReviewState)] = [
            (.offline, .stale), (.unavailable, .unsupported), (.available, .conflicting)
        ]
        for (ordinal, state) in states.enumerated() {
            let segment = try makeSegment(kind: [.rail, .parking, .meeting][ordinal], ordinal: ordinal, availability: state.0, review: state.1)
            _ = try TravelItineraryPersistenceStore.persist(segment, in: context)
        }
        let itinerary = try TravelItineraryPersistenceStore.itinerary(for: tripID, in: context)
        #expect(Set(itinerary.segments.map { "\($0.availability.rawValue):\($0.reviewState.rawValue)" }) == ["offline:stale", "unavailable:unsupported", "available:conflicting"])
    }

    @Test func unknownRawKindFailsVisiblyRatherThanBecomingFlight() throws {
        let context = try makeContext()
        let segment = try makeSegment(kind: .flight, ordinal: 1)
        _ = try TravelItineraryPersistenceStore.persist(segment, in: context)
        let record = try #require(try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>()).first)
        record.kindRaw = "teleport"
        #expect(throws: TravelItineraryPersistenceError.unknownKind(recordID: record.id, rawValue: "teleport")) {
            _ = try TravelItineraryPersistenceStore.itinerary(for: tripID, in: context)
        }
    }

    @Test func projectionKeepsLodgingAndGroundMilestonesSeparateAcrossTimeZones() throws {
        let checkIn = try TravelItineraryMoment(kind: .checkInOpens, instant: TravelItineraryFixtures.time(1_440), timeZoneIdentifier: "America/New_York", evidenceID: "evidence")
        let checkOut = try TravelItineraryMoment(kind: .checkOut, instant: TravelItineraryFixtures.time(4_320), timeZoneIdentifier: "America/New_York", evidenceID: "evidence")
        let lodging = try makeSegment(kind: .lodging, ordinal: 1, moments: [checkIn, checkOut])
        let pickup = try TravelItineraryMoment(kind: .pickup, instant: TravelItineraryFixtures.time(30), timeZoneIdentifier: "America/Chicago", evidenceID: "evidence")
        let arrival = try TravelItineraryMoment(kind: .arrival, instant: TravelItineraryFixtures.time(55), timeZoneIdentifier: "America/Chicago", evidenceID: "evidence")
        let ground = try makeSegment(kind: .groundTransfer, ordinal: 0, moments: [pickup, arrival])
        let itinerary = try TravelItinerary(id: tripID, segments: [lodging, ground])
        let projector = TravelItineraryTodayProjector(calendar: calendar(in: "America/Chicago"))
        let groundDay = projector.items(from: itinerary, on: TravelItineraryFixtures.time(0))
        #expect(groundDay.map(\.projectionKind) == [.pickup, .arrival])
        let stayDay = projector.items(from: itinerary, on: TravelItineraryFixtures.time(2_880))
        #expect(stayDay.map(\.projectionKind) == [.lodgingStay])
        #expect(stayDay[0].isAllDay)
    }

    private func makeContext() throws -> ModelContext {
        let schema = Schema([TravelItineraryPersistenceRecord.self])
        return ModelContext(try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)))
    }

    private func makeSegment(
        kind: TravelItinerarySegmentKind,
        ordinal: Int,
        minutes: TimeInterval = 0,
        id: UUID = UUID(),
        occurrence: TravelItineraryOccurrence? = nil,
        title: String? = nil,
        availability: TravelItineraryAvailability = .available,
        review: TravelItineraryReviewState = .current,
        moments: [TravelItineraryMoment]? = nil
    ) throws -> TravelItinerarySegment {
        try .init(
            id: id,
            tripID: tripID,
            kind: kind,
            title: title ?? kind.rawValue,
            availability: availability,
            reviewState: review,
            sortOrdinal: ordinal,
            occurrence: try occurrence ?? .init(sourceID: "travel-source", sourceOccurrenceID: "occurrence-\(ordinal)", version: "v1"),
            sourceEvidence: [try .init(id: "evidence", sourceID: "travel-source", observedAt: now, version: "v1")],
            facts: [try .init(kind: .status, value: "scheduled", evidenceID: "evidence")],
            moments: try moments ?? requiredMoments(for: kind, minutes: minutes)
        )
    }

    private func requiredMoments(for kind: TravelItinerarySegmentKind, minutes: TimeInterval) throws -> [TravelItineraryMoment] {
        let first: TravelItineraryMomentKind
        let second: TravelItineraryMomentKind?
        switch kind {
        case .flight, .cruiseOrFerry: (first, second) = (.departure, .arrival)
        case .lodging: (first, second) = (.checkInOpens, .checkOut)
        case .rail: (first, second) = (.departure, .arrival)
        case .rentalCar: (first, second) = (.pickup, .returnAt)
        case .groundTransfer: (first, second) = (.pickup, .arrival)
        case .parking: (first, second) = (.start, nil)
        case .activity, .restaurant, .meeting, .note: (first, second) = (.start, nil)
        }
        var values: [TravelItineraryMoment] = [try .init(kind: first, instant: now.addingTimeInterval(minutes * 60), timeZoneIdentifier: "America/Chicago", evidenceID: "evidence")]
        if let second { values.append(try .init(kind: second, instant: now.addingTimeInterval((minutes + 30) * 60), timeZoneIdentifier: "America/Chicago", evidenceID: "evidence")) }
        return values
    }

    private func calendar(in identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier)!
        return calendar
    }
}
