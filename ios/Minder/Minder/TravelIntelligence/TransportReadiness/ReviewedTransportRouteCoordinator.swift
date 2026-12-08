import Foundation
import Observation
import Network
#if canImport(MapKit)
import MapKit
#endif

/// One app-scoped reachability boundary for explicit reviewed-route requests.
/// It is deliberately not a location service and never reports an invented
/// online state while the monitor is starting or has been stopped.
@MainActor
@Observable
final class TrustedDayReachability {
    private(set) var isOnline = false
    private var monitor: NWPathMonitor?
    private let queue = DispatchQueue(label: "app.mindyourday.reachability")

    func start() {
        guard monitor == nil else { return }
        let value = NWPathMonitor()
        value.pathUpdateHandler = { [weak self] path in
            let isOnline = path.status == .satisfied
            Task { @MainActor [weak self, isOnline] in self?.isOnline = isOnline }
        }
        monitor = value
        value.start(queue: queue)
    }

    func stop() {
        monitor?.cancel()
        monitor = nil
        isOnline = false
    }
}

#if canImport(MapKit)
/// UI-facing state for an explicitly requested route. It owns no location
/// provider: both endpoints arrive as persisted, exact occurrence bindings.
@MainActor
@Observable
final class ReviewedTransportRouteCoordinator {
    enum State: Equatable {
        case idle
        case missingReviewedOrigin
        case changedOrigin
        case missingReviewedDestination
        case stale
        case calculating
        case ready
        case offline
        case noRoute
        case failed
        case manual
    }

    private(set) var state: State = .idle
    struct Presentation: Equatable { let mode: TransportMode; let duration: TimeInterval; let departure: Date; let arrival: Date }
    private(set) var presentation: Presentation?
    private var completedRequest: TransportMapKitRouteRequest?
    private let opener: any TransportMapKitOpening

    init(opener: any TransportMapKitOpening = TransportMapKitOpener()) {
        self.opener = opener
    }

    func didSaveOrigin() { state = .idle }

    func evaluate(activity: ActivityOccurrence, origin: ReviewedCalendarOriginBinding?, destination: ReviewedCalendarDestinationBinding?, readiness: TransportReadinessSnapshot?, now: Date = .now) {
        guard let origin else { state = .missingReviewedOrigin; return }
        guard origin.matches(activity) else { state = .changedOrigin; return }
        guard destination?.matches(activity) == true else { state = .missingReviewedDestination; return }
        guard let readiness, readiness.expiresAt > now, readiness.leaveBy != nil else { state = .stale; return }
        state = .idle
    }

    func calculate(activity: ActivityOccurrence, origin: ReviewedCalendarOriginBinding?, destination: ReviewedCalendarDestinationBinding?, readiness: TransportReadinessSnapshot?, networkAvailable: Bool, now: Date = .now) async {
        evaluate(activity: activity, origin: origin, destination: destination, readiness: readiness, now: now)
        guard state == .idle, let readiness,
              let request = ReviewedTransportRouteRequest.make(
                requestID: readiness.requestID,
                activity: activity,
                origin: origin,
                destination: destination,
                readiness: readiness,
                freshness: .current(validThrough: readiness.expiresAt),
                networkAvailable: networkAvailable
              ) else { return }
        state = .calculating
        let outcome = await TransportMapKitDirectionsBoundary.calculate(request, now: now)
        completedRequest = outcome.request
        if let route = outcome.route {
            let duration = route.expectedTravelTime
            let times: (Date, Date) = switch request.timing {
            case let .departure(date): (date, date.addingTimeInterval(duration))
            case let .arrival(date): (date.addingTimeInterval(-duration), date)
            }
            presentation = .init(mode: request.mode, duration: duration, departure: times.0, arrival: times.1)
        } else { presentation = nil }
        state = switch outcome.status {
        case .ready: .ready
        case .offline: .offline
        case .noRoute: .noRoute
        case .manualFallback, .unsupportedMode: .manual
        case .stale: .stale
        case .failed, .locationUnavailable, .explicitRequestRequired: .failed
        }
    }

    /// This is called only from an explicit foreground button. It passes both
    /// exact reviewed endpoints and the reviewed transport mode to Maps; it
    /// never supplies device-current location. MapKit cannot carry the
    /// arrival/departure constraint into its launcher, so the reviewed ETA
    /// remains visible in Minder for comparison.
    func openRoute() -> Bool {
        guard state == .ready, let request = completedRequest else { return false }
        return opener.open(request)
    }
}
#endif
