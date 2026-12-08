import Foundation

#if canImport(MapKit)
import MapKit

/// Builds a request only from two persisted, reviewed endpoints and a reviewed
/// TD-62 snapshot. It has no CoreLocation dependency or provider hook.
enum ReviewedTransportRouteRequest {
    static func make(
        requestID: String,
        activity: ActivityOccurrence,
        origin: ReviewedCalendarOriginBinding?,
        destination: ReviewedCalendarDestinationBinding?,
        readiness: TransportReadinessSnapshot,
        freshness: TransportMapKitFreshness,
        networkAvailable: Bool
    ) -> TransportMapKitRouteRequest? {
        guard !requestID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              readiness.requestID == requestID,
              origin?.matches(activity) == true,
              destination?.matches(activity) == true,
              let origin, let destination,
              let timing = timing(for: readiness) else { return nil }
        return .init(
            requestID: requestID,
            originID: origin.occurrenceKey,
            destinationID: destination.occurrenceKey,
            origin: mapItem(origin.origin),
            destination: mapItem(destination.destination),
            mode: readiness.mode,
            timing: timing,
            freshness: freshness,
            userRequestedRoute: true,
            // Intentionally no device-location authority. Both endpoints were
            // explicitly reviewed and stored by the person.
            locationAuthorization: .unavailable,
            routingCapability: .available,
            networkAvailable: networkAvailable
        )
    }

    private static func timing(for readiness: TransportReadinessSnapshot) -> TransportMapKitTiming? {
        guard let leaveBy = readiness.leaveBy else { return nil }
        return .departure(leaveBy)
    }

    private static func mapItem(_ place: ExactDestination) -> MKMapItem {
        MKMapItem(placemark: .init(coordinate: .init(latitude: place.latitude, longitude: place.longitude)))
    }
}
#endif
