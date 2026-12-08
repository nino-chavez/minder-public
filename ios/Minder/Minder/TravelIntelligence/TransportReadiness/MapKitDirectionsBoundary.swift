import Foundation

#if canImport(MapKit)
import MapKit

/// A caller must have already obtained this state. This boundary never asks for
/// location and never substitutes the device's current location for an exact
/// reviewed endpoint.
/// MapKit directions does not require device-location access when both reviewed
/// endpoints are supplied. Retained only as an observed UI state; it is not a
/// routing authority.
nonisolated enum TransportMapKitLocationAuthorization: Sendable { case authorized, denied, unavailable }
nonisolated enum TransportMapKitRoutingCapability: Sendable { case available, unavailable }
nonisolated enum TransportMapKitFreshness: Sendable { case current(validThrough: Date), stale, unavailable }
nonisolated enum TransportMapKitTiming: Sendable { case departure(Date), arrival(Date) }
nonisolated enum TransportMapKitRouteStatus: Equatable, Sendable { case ready, explicitRequestRequired, locationUnavailable, offline, stale, unsupportedMode, noRoute, failed, manualFallback }

nonisolated struct TransportMapKitRouteRequest {
    let requestID: String
    let originID: String
    let destinationID: String
    let origin: MKMapItem
    let destination: MKMapItem
    let mode: TransportMode
    let timing: TransportMapKitTiming
    let freshness: TransportMapKitFreshness
    let userRequestedRoute: Bool
    let locationAuthorization: TransportMapKitLocationAuthorization
    let routingCapability: TransportMapKitRoutingCapability
    let networkAvailable: Bool

    init(requestID: String, originID: String, destinationID: String, origin: MKMapItem, destination: MKMapItem, mode: TransportMode, timing: TransportMapKitTiming, freshness: TransportMapKitFreshness, userRequestedRoute: Bool, locationAuthorization: TransportMapKitLocationAuthorization = .unavailable, routingCapability: TransportMapKitRoutingCapability = .available, networkAvailable: Bool) {
        self.requestID = requestID; self.originID = originID; self.destinationID = destinationID
        self.origin = origin; self.destination = destination; self.mode = mode; self.timing = timing
        self.freshness = freshness; self.userRequestedRoute = userRequestedRoute
        self.locationAuthorization = locationAuthorization; self.routingCapability = routingCapability; self.networkAvailable = networkAvailable
    }
}

nonisolated struct TransportMapKitRouteOutcome: @unchecked Sendable {
    let status: TransportMapKitRouteStatus
    let route: MKRoute?
    /// The exact request is retained with the response so a caller cannot bind
    /// a returned MapKit route to a different place, timing, or mode.
    let request: TransportMapKitRouteRequest
}

protocol TransportMapKitDirectionsProviding: Sendable {
    func calculate(_ request: MKDirections.Request) async throws -> MKDirections.Response
}

/// Explicit foreground handoff boundary. It receives the same immutable
/// reviewed request that was calculated; it has no location-provider input.
protocol TransportMapKitOpening {
    func open(_ request: TransportMapKitRouteRequest) -> Bool
}

struct TransportMapKitOpener: TransportMapKitOpening {
    nonisolated init() {}

    func open(_ request: TransportMapKitRouteRequest) -> Bool {
        guard let mode = launchMode(for: request.mode) else { return false }
        // MapKit's openMaps API accepts the exact two endpoints and mode, but
        // has no departure/arrival-date launch option. Minder keeps the
        // calculated reviewed ETA on screen rather than implying Maps retained
        // that timing constraint.
        return MKMapItem.openMaps(with: [request.origin, request.destination], launchOptions: [MKLaunchOptionsDirectionsModeKey: mode])
    }

    private func launchMode(for mode: TransportMode) -> String? {
        switch mode {
        case .drive: MKLaunchOptionsDirectionsModeDriving
        case .transit: MKLaunchOptionsDirectionsModeTransit
        case .walk: MKLaunchOptionsDirectionsModeWalking
        case .cycle, .ride, .manual: nil
        }
    }
}

struct TransportMapKitDirectionsProvider: TransportMapKitDirectionsProviding {
    nonisolated init() {}

    func calculate(_ request: MKDirections.Request) async throws -> MKDirections.Response {
        try await MKDirections(request: request).calculate()
    }
}

enum TransportMapKitDirectionsBoundary {
    static func calculate(
        _ input: TransportMapKitRouteRequest,
        provider: some TransportMapKitDirectionsProviding = TransportMapKitDirectionsProvider(),
        now: Date = .now
    ) async -> TransportMapKitRouteOutcome {
        guard input.userRequestedRoute else { return .init(status: .explicitRequestRequired, route: nil, request: input) }
        // Do not gate reviewed-endpoint routing on CoreLocation permission.
        // A missing routing capability (for example an unavailable MapKit
        // service) is distinct and remains visible to the caller.
        guard input.routingCapability == .available else { return .init(status: .locationUnavailable, route: nil, request: input) }
        guard input.networkAvailable else { return .init(status: .offline, route: nil, request: input) }
        guard case let .current(validThrough) = input.freshness, validThrough > now else {
            let status: TransportMapKitRouteStatus
            switch input.freshness { case .stale: status = .stale; case .unavailable, .current: status = .manualFallback }
            return .init(status: status, route: nil, request: input)
        }
        guard let transportType = transportType(for: input.mode) else {
            return .init(status: input.mode == .manual ? .manualFallback : .unsupportedMode, route: nil, request: input)
        }
        let request = MKDirections.Request()
        request.source = input.origin
        request.destination = input.destination
        request.transportType = transportType
        switch input.timing {
        case let .departure(date): request.departureDate = date
        case let .arrival(date): request.arrivalDate = date
        }
        do {
            let response = try await provider.calculate(request)
            guard let route = response.routes.first else { return .init(status: .noRoute, route: nil, request: input) }
            return .init(status: .ready, route: route, request: input)
        } catch {
            return .init(status: .failed, route: nil, request: input)
        }
    }

    private static func transportType(for mode: TransportMode) -> MKDirectionsTransportType? {
        switch mode {
        case .drive: .automobile
        case .transit: .transit
        case .walk: .walking
        // A walking estimate is not a cycling route. Keep the requested mode
        // visible and require manual review until the platform can honor it.
        case .cycle, .ride, .manual: nil
        }
    }
}
#else
nonisolated enum TransportMapKitRouteStatus: Equatable, Sendable { case manualFallback }
#endif
