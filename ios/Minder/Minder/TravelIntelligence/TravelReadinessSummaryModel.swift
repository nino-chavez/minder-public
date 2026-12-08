import Foundation

struct TravelReadinessSummaryModel: Equatable, Sendable {
    let operationalTargetTitle: String
    let isDepartureFallback: Bool
    let airportReadyAt: Date
    let routeArrivalTarget: Date
    let boardingAt: Date?
    let departureAt: Date?
    let targetDerivation: String
    let securityCheckInAllowanceDescription: String?
    let routeAndBufferDescription: String
    let estimateSourceDescription: String

    init?(target: TravelReadinessTarget, estimate: TravelEstimate, now: Date) {
        guard estimate.expectedTravelSeconds >= 0,
              Self.hasConsistentTargetShape(target) else { return nil }
        guard (try? TravelReadinessPlan(
            target: target,
            routeEstimate: estimate,
            generatedAt: now
        )) != nil else {
            return nil
        }

        isDepartureFallback = target.isDepartureFallback
        operationalTargetTitle = target.isDepartureFallback
            ? "Departure-based fallback — reviewed assumptions"
            : "Operational target: \(target.milestone.title)"
        airportReadyAt = target.airportReadyAt
        routeArrivalTarget = target.routeArrivalTarget
        boardingAt = target.isDepartureFallback ? nil : target.boardingAt
        departureAt = target.departureAt
        targetDerivation = Self.targetDerivation(for: target)
        securityCheckInAllowanceDescription = Self.securityCheckInAllowanceDescription(for: target)
        routeAndBufferDescription = Self.routeAndBufferDescription(for: target, estimate: estimate)
        estimateSourceDescription = "Estimate matches the reviewed travel inputs · route from Apple Maps"
    }

    private static func targetDerivation(for target: TravelReadinessTarget) -> String {
        let security = minutes(target.securityCheckInBufferSeconds)
        switch target.milestone {
        case .checkInDeadline, .bagDropDeadline, .gateReady, .boarding:
            return "Airport target is \(security) min before the selected \(target.milestone.title)."
        case .explicitAirportReady:
            return "Airport target comes directly from the reviewed airport-arrival time."
        case .reviewedDepartureLead:
            return "Departure-only fallback uses the reviewed lead time before departure."
        }
    }

    private static func securityCheckInAllowanceDescription(for target: TravelReadinessTarget) -> String? {
        switch target.milestone {
        case .checkInDeadline, .bagDropDeadline, .boarding:
            return "Airport target applies a \(minutes(target.securityCheckInBufferSeconds)) min security/check-in allowance."
        case .explicitAirportReady, .gateReady, .reviewedDepartureLead:
            return nil
        }
    }

    private static func routeAndBufferDescription(
        for target: TravelReadinessTarget,
        estimate: TravelEstimate
    ) -> String {
        let route = minutes(estimate.expectedTravelSeconds)
        let parking = minutes(target.parkingTransitBufferSeconds)
        let personal = minutes(target.personalBufferSeconds)
        return "Apple Maps: \(route) min · parking/transit: \(parking) min · personal buffer: \(personal) min"
    }

    private static func minutes(_ seconds: TimeInterval) -> Int {
        max(0, Int((seconds / 60).rounded()))
    }

    private static func hasConsistentTargetShape(_ target: TravelReadinessTarget) -> Bool {
        guard target.securityCheckInBufferSeconds >= 0,
              target.parkingTransitBufferSeconds >= 0,
              target.personalBufferSeconds >= 0,
              hasConsistentRouteArrivalTarget(target) else {
            return false
        }

        switch target.milestone {
        case .explicitAirportReady:
            return !target.isDepartureFallback
        case .checkInDeadline:
            guard let deadline = target.checkInDeadlineAt else { return false }
            return !target.isDepartureFallback
                && matchesAirportReadyTarget(target, sourceMilestone: deadline)
        case .bagDropDeadline:
            guard let deadline = target.bagDropDeadlineAt else { return false }
            return !target.isDepartureFallback
                && matchesAirportReadyTarget(target, sourceMilestone: deadline)
        case .gateReady:
            // `TravelReadinessTarget` has no gate-ready timestamp. Do not
            // infer one from an opaque evidence ID at the presentation layer.
            return false
        case .boarding:
            guard let boarding = target.boardingAt else { return false }
            return !target.isDepartureFallback
                && matchesAirportReadyTarget(target, sourceMilestone: boarding)
        case .reviewedDepartureLead:
            guard let departure = target.departureAt else { return false }
            return target.isDepartureFallback
                && target.airportReadyAt < departure
                && target.boardingAt == nil
                && target.checkInDeadlineAt == nil
                && target.bagDropDeadlineAt == nil
        }
    }

    private static func hasConsistentRouteArrivalTarget(_ target: TravelReadinessTarget) -> Bool {
        let expected = target.airportReadyAt
            .addingTimeInterval(-target.parkingTransitBufferSeconds)
            .addingTimeInterval(-target.personalBufferSeconds)
        return abs(target.routeArrivalTarget.timeIntervalSince(expected)) < 1
    }

    private static func matchesAirportReadyTarget(
        _ target: TravelReadinessTarget,
        sourceMilestone: Date
    ) -> Bool {
        let expected = sourceMilestone.addingTimeInterval(-target.securityCheckInBufferSeconds)
        return abs(target.airportReadyAt.timeIntervalSince(expected)) < 1
    }
}
