import Foundation

struct TravelItineraryReadiness: Equatable, Sendable {
    let segmentID: UUID
    let segmentKind: TravelItinerarySegmentKind
    let milestone: TravelItineraryMoment
}

enum TravelItineraryReadinessOutcome: Equatable, Sendable {
    case ready(TravelItineraryReadiness)
    case cancelled
    case changed
    case offline
    case unavailable
    case stale
    case unsupported
    case conflicting
    case noUpcomingMilestone
}

/// Derives reviewable readiness facts only. It neither refreshes a source nor
/// performs a provider action.
struct TravelItineraryReadinessResolver: Sendable {
    func readiness(for segment: TravelItinerarySegment, after date: Date) -> TravelItineraryReadinessOutcome {
        guard segment.status != .cancelled else { return .cancelled }
        guard segment.status != .changed else { return .changed }
        switch segment.reviewState {
        case .stale:
            return .stale
        case .unsupported:
            return .unsupported
        case .conflicting:
            return .conflicting
        case .current:
            break
        }
        switch segment.availability {
        case .offline:
            return .offline
        case .unavailable:
            return .unavailable
        case .available:
            break
        }

        let nextMoment = segment.moments
            .filter { Self.readinessMomentKinds[segment.kind, default: []].contains($0.kind) && $0.instant >= date }
            .min { lhs, rhs in
                lhs.instant == rhs.instant ? lhs.kind.rawValue < rhs.kind.rawValue : lhs.instant < rhs.instant
            }

        guard let nextMoment else { return .noUpcomingMilestone }
        return .ready(.init(segmentID: segment.id, segmentKind: segment.kind, milestone: nextMoment))
    }

    private static let readinessMomentKinds: [TravelItinerarySegmentKind: Set<TravelItineraryMomentKind>] = [
        .flight: [.checkInOpens, .checkInDeadline, .bagDropDeadline, .gateReady, .boarding, .departure, .minimumChangeComplete],
        .lodging: [.checkInOpens, .checkInDeadline, .checkOut],
        .rail: [.stationArrival, .transferDeparture, .minimumChangeComplete, .departure],
        .rentalCar: [.pickup, .returnAt],
        .groundTransfer: [.pickup],
        .parking: [.start, .arrival],
        .cruiseOrFerry: [.checkInOpens, .checkInDeadline, .bagDropDeadline, .gateReady, .boarding, .departure, .minimumChangeComplete],
        .activity: [.start],
        .restaurant: [.start],
        .meeting: [.start],
        .note: [.start]
    ]
}
