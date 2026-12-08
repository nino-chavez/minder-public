import Foundation
import SwiftData

/// The SwiftData representation of one reviewed provider-neutral itinerary
/// segment. The legacy `TripSegment` model remains the flight/lodging intake
/// store; this model is additive and does not reinterpret it.
@Model
final class TravelItineraryPersistenceRecord {
    @Attribute(.unique) var id: UUID
    var tripID: UUID
    var kindRaw: String
    var title: String
    var statusRaw: String
    var availabilityRaw: String
    var reviewStateRaw: String
    var sortOrdinal: Int
    var sourceID: String
    var sourceOccurrenceID: String
    var occurrenceVersion: String
    var replacesVersion: String?
    var evidenceData: Data
    var factsData: Data
    var momentsData: Data
    var createdAt: Date
    var updatedAt: Date

    init(segment: TravelItinerarySegment, createdAt: Date = .now, updatedAt: Date = .now) throws {
        id = segment.id
        tripID = segment.tripID
        kindRaw = segment.kind.rawValue
        title = segment.title
        statusRaw = segment.status.rawValue
        availabilityRaw = segment.availability.rawValue
        reviewStateRaw = segment.reviewState.rawValue
        sortOrdinal = segment.sortOrdinal
        sourceID = segment.occurrence.sourceID
        sourceOccurrenceID = segment.occurrence.sourceOccurrenceID
        occurrenceVersion = segment.occurrence.version
        replacesVersion = segment.occurrence.replacesVersion
        evidenceData = try Self.encode(segment.sourceEvidence)
        factsData = try Self.encode(segment.facts)
        momentsData = try Self.encode(segment.moments)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    func itinerarySegment() throws -> TravelItinerarySegment {
        guard let kind = TravelItinerarySegmentKind(rawValue: kindRaw) else {
            throw TravelItineraryPersistenceError.unknownKind(recordID: id, rawValue: kindRaw)
        }
        guard let status = TravelItineraryStatus(rawValue: statusRaw),
              let availability = TravelItineraryAvailability(rawValue: availabilityRaw),
              let reviewState = TravelItineraryReviewState(rawValue: reviewStateRaw) else {
            throw TravelItineraryPersistenceError.corruptRecord(recordID: id)
        }
        return try .init(
            id: id,
            tripID: tripID,
            kind: kind,
            title: title,
            status: status,
            availability: availability,
            reviewState: reviewState,
            sortOrdinal: sortOrdinal,
            occurrence: try .init(
                sourceID: sourceID,
                sourceOccurrenceID: sourceOccurrenceID,
                version: occurrenceVersion,
                replacesVersion: replacesVersion
            ),
            sourceEvidence: try Self.decode(evidenceData),
            facts: try Self.decode(factsData),
            moments: try Self.decode(momentsData)
        )
    }

    func replace(with segment: TravelItinerarySegment, now: Date) throws {
        let replacement = try TravelItineraryPersistenceRecord(segment: segment, createdAt: createdAt, updatedAt: now)
        // A corrected re-share may receive a new transient graph ID. The
        // reviewed local record remains stable by exact source occurrence;
        // source/version lineage, not a title or caller-supplied UUID, binds
        // the replacement.
        tripID = replacement.tripID
        kindRaw = replacement.kindRaw
        title = replacement.title
        statusRaw = replacement.statusRaw
        availabilityRaw = replacement.availabilityRaw
        reviewStateRaw = replacement.reviewStateRaw
        sortOrdinal = replacement.sortOrdinal
        sourceID = replacement.sourceID
        sourceOccurrenceID = replacement.sourceOccurrenceID
        occurrenceVersion = replacement.occurrenceVersion
        replacesVersion = replacement.replacesVersion
        evidenceData = replacement.evidenceData
        factsData = replacement.factsData
        momentsData = replacement.momentsData
        updatedAt = now
    }

    private static func encode<T: Encodable>(_ value: T) throws -> Data {
        try JSONEncoder().encode(value)
    }

    private static func decode<T: Decodable>(_ data: Data) throws -> T {
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw TravelItineraryPersistenceError.corruptEncodedFields }
    }
}

enum TravelItineraryPersistenceError: Error, Equatable {
    case unknownKind(recordID: UUID, rawValue: String)
    case corruptRecord(recordID: UUID)
    case corruptEncodedFields
    case conflictingSourceOccurrence(recordID: UUID)
}

enum TravelItineraryPersistenceResult: Equatable {
    case inserted(UUID)
    case unchanged(UUID)
    case replaced(UUID)
    case conflict(UUID)
}

@MainActor
enum TravelItineraryPersistenceStore {
    @discardableResult
    static func persist(
        _ incoming: TravelItinerarySegment,
        in context: ModelContext,
        now: Date = .now
    ) throws -> TravelItineraryPersistenceResult {
        let records = try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>())
        let matching = records.filter {
            $0.sourceID == incoming.occurrence.sourceID &&
            $0.sourceOccurrenceID == incoming.occurrence.sourceOccurrenceID
        }
        guard matching.count <= 1 else { throw TravelItineraryPersistenceError.conflictingSourceOccurrence(recordID: incoming.id) }
        guard let existing = matching.first else {
            context.insert(try TravelItineraryPersistenceRecord(segment: incoming, createdAt: now, updatedAt: now))
            try context.save()
            return .inserted(incoming.id)
        }

        let current = try existing.itinerarySegment()
        switch TravelItineraryReconciler().reconcile(existing: current, incoming: incoming) {
        case .unchanged:
            return .unchanged(existing.id)
        case .replace:
            try existing.replace(with: incoming, now: now)
            try context.save()
            return .replaced(existing.id)
        case .conflict:
            return .conflict(existing.id)
        case .insert:
            // Same exact source occurrence was found above, so an insert would
            // be an internally inconsistent reconciliation result.
            throw TravelItineraryPersistenceError.conflictingSourceOccurrence(recordID: existing.id)
        }
    }

    static func itinerary(for tripID: UUID, in context: ModelContext) throws -> TravelItinerary {
        let records = try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>())
            .filter { $0.tripID == tripID }
        return try TravelItinerary(id: tripID, segments: records.map { try $0.itinerarySegment() })
    }
}
