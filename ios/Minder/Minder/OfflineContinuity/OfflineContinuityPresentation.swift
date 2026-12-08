import Foundation

/// Owned copy/state model for the eventual Today and Source surfaces. It makes
/// no navigation promise and keeps cached, stale, routing, and review gaps
/// distinct rather than collapsing them into a reassuring "updated" label.
struct OfflineContinuityPresentation: Equatable, Sendable {
    enum State: Equatable, Sendable {
        case current
        case cached(age: TimeInterval)
        case stale
        case expired
        case unavailable
        case reconnectConflict
        case missingReviewedOrigin
        case manualRouteRequired
        case routing
        case routeReady
        case routeFailed
    }
    let state: State

    var title: String {
        switch state {
        case .current: "Current from your selected sources"
        case .cached: "Saved copy from your selected sources"
        case .stale: "Saved copy may be out of date"
        case .expired: "Saved copy expired"
        case .unavailable: "Offline view unavailable"
        case .reconnectConflict: "Source changed while reconnecting"
        case .missingReviewedOrigin: "Choose a starting place before routing"
        case .manualRouteRequired: "Review this route manually"
        case .routing: "Calculating your reviewed route"
        case .routeReady: "Reviewed route is ready"
        case .routeFailed: "Could not calculate this route"
        }
    }

    var detail: String {
        switch state {
        case let .cached(age): "Saved \(max(0, Int(age / 60))) minutes ago. Refresh before acting on changes."
        case .current: "Each item is linked to its current source evidence."
        case .stale, .expired: "Refresh your selected sources before relying on this view."
        case .unavailable: "No complete, verified saved view is available on this device."
        case .reconnectConflict: "Review the changed source before replacing the saved view."
        case .missingReviewedOrigin: "Minder will not use your device location as a substitute."
        case .manualRouteRequired: "This travel mode or timing needs your manual review."
        case .routing: "Minder is using only the reviewed origin and destination."
        case .routeReady: "Check the route and timing before you leave."
        case .routeFailed: "No route was applied. Use your preferred map or try again."
        }
    }
}
