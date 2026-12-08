import Foundation

struct TravelItinerary: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let segments: [TravelItinerarySegment]

    init(id: UUID, segments: [TravelItinerarySegment]) throws {
        var segmentIDs = Set<UUID>()
        var untimedSortOrdinals = Set<Int>()
        for segment in segments {
            guard segment.tripID == id else {
                throw TravelItineraryValidationError.segmentTripMismatch(segment.id)
            }
            guard segmentIDs.insert(segment.id).inserted else {
                throw TravelItineraryValidationError.duplicateSegmentID(segment.id)
            }
            guard !segment.moments.isEmpty || untimedSortOrdinals.insert(segment.sortOrdinal).inserted else {
                throw TravelItineraryValidationError.duplicateSortOrdinal(segment.sortOrdinal)
            }
        }

        self.id = id
        self.segments = segments
    }

    var orderedSegments: [TravelItinerarySegment] {
        segments.sorted {
            let lhsInstant = $0.moments.map(\.instant).min()
            let rhsInstant = $1.moments.map(\.instant).min()
            switch (lhsInstant, rhsInstant) {
            case let (lhs?, rhs?) where lhs != rhs:
                return lhs < rhs
            case (nil, nil) where $0.sortOrdinal != $1.sortOrdinal:
                return $0.sortOrdinal < $1.sortOrdinal
            case (nil, .some):
                return false
            case (.some, nil):
                return true
            default:
                break
            }
            if $0.occurrence.sourceID != $1.occurrence.sourceID {
                return $0.occurrence.sourceID < $1.occurrence.sourceID
            }
            if $0.occurrence.sourceOccurrenceID != $1.occurrence.sourceOccurrenceID {
                return $0.occurrence.sourceOccurrenceID < $1.occurrence.sourceOccurrenceID
            }
            return $0.occurrence.version < $1.occurrence.version
        }
    }
}

enum TravelItineraryReconciliation: Equatable, Sendable {
    case insert
    case unchanged(previousSegmentID: UUID)
    case replace(previousSegmentID: UUID)
    case conflict(previousSegmentID: UUID)
}

struct TravelItineraryReconciler: Sendable {
    func reconcile(existing: TravelItinerarySegment?, incoming: TravelItinerarySegment) -> TravelItineraryReconciliation {
        guard let existing else { return .insert }
        guard existing.occurrence.sourceID == incoming.occurrence.sourceID,
              existing.occurrence.sourceOccurrenceID == incoming.occurrence.sourceOccurrenceID else {
            return .conflict(previousSegmentID: existing.id)
        }
        if existing.occurrence.version == incoming.occurrence.version {
            let isSameContent = existing.kind == incoming.kind &&
                existing.tripID == incoming.tripID &&
                existing.title == incoming.title &&
                existing.sortOrdinal == incoming.sortOrdinal &&
                existing.occurrence == incoming.occurrence &&
                existing.status == incoming.status &&
                existing.availability == incoming.availability &&
                existing.reviewState == incoming.reviewState &&
                existing.sourceEvidence == incoming.sourceEvidence &&
                existing.facts == incoming.facts &&
                existing.moments == incoming.moments
            return isSameContent ? .unchanged(previousSegmentID: existing.id) : .conflict(previousSegmentID: existing.id)
        }
        guard incoming.occurrence.replacesVersion == existing.occurrence.version else {
            return .conflict(previousSegmentID: existing.id)
        }
        guard existing.tripID == incoming.tripID, existing.kind == incoming.kind else {
            return .conflict(previousSegmentID: existing.id)
        }
        return .replace(previousSegmentID: existing.id)
    }
}
