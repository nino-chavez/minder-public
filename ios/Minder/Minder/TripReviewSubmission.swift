import Foundation
import SwiftData

enum TripReviewSubmissionResult: Equatable {
    case saved(tripID: UUID, segmentID: UUID)
    case duplicate(segmentID: UUID)
    case update(TravelUpdateProposal)
    case rejectedUpdate(recordID: UUID)
    case ambiguous(segmentIDs: [UUID])
}

/// Executes the exact destination selected in Trip review. The selected UUID,
/// never a title or inferred date range, determines whether a new segment is
/// appended to an existing Trip.
@MainActor
enum TripReviewSubmission {
    static func submit(
        _ draft: TripSegmentDraft,
        destination: TripDestinationSelection,
        in context: ModelContext,
        ids: TripPersistenceIDs? = nil,
        now: Date = .now
    ) throws -> TripReviewSubmissionResult {
        let persistenceIDs = ids ?? .random()
        switch try TripStore.review(draft, targetTripID: destination.tripID, in: context, now: now) {
        case .create:
            let segment: TripSegment
            if let tripID = destination.tripID {
                guard let trip = try TripStore.trip(id: tripID, in: context) else {
                    throw TripPersistenceError.invalidTrip
                }
                segment = try TripStore.append(draft, to: trip, in: context, ids: persistenceIDs, now: now)
            } else {
                segment = try TripStore.createTrip(draft, in: context, ids: persistenceIDs, now: now)
            }
            return .saved(tripID: segment.tripID, segmentID: segment.id)
        case .duplicate(let segmentID):
            return .duplicate(segmentID: segmentID)
        case .update(let proposal):
            return .update(proposal)
        case .rejectedUpdate(let recordID):
            return .rejectedUpdate(recordID: recordID)
        case .ambiguousMatch(let segmentIDs):
            return .ambiguous(segmentIDs: segmentIDs)
        }
    }
}
