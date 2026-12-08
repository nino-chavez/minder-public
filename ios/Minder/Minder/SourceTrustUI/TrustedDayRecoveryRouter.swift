import Foundation

/// An owner-facing decision derived from a route emitted by the mounted trust
/// presentation. It deliberately describes work for a later owner instead of
/// performing it here.
enum TrustedDayRecoveryOwnerDecision: Equatable, Sendable {
    case readOnlyRefresh
    case calendarSetup
    case inspectSource
    case exactReview(SourceRecoveryRoute)
    case unsupportedDayViewEdit(message: String)
    case staleOrUnavailable(message: String)
    case inspectSources
}

/// Validates opaque recovery routes against one currently mounted presentation.
/// The presentation is the sole authority: routes are neither parsed nor
/// re-targeted, and this router performs no Calendar or preference mutation.
enum TrustedDayRecoveryRouter {
    private static let unavailableMessage = "This action is no longer available. Calendar was not changed."
    private static let dayViewEditMessage = "Day-view editing is not available here. Calendar was not changed."

    static func decision(
        for requestedRoute: SourceRecoveryRoute,
        in presentation: TrustedDayTrustStatusPresentation?
    ) -> TrustedDayRecoveryOwnerDecision {
        guard let presentation,
              presentation.authority == .trusted,
              isAllowedExactlyOnce(requestedRoute, in: presentation) else {
            return .staleOrUnavailable(message: unavailableMessage)
        }

        switch requestedRoute.kind {
        case .retryRefresh:
            return .readOnlyRefresh
        case .openSettings, .reconfigureSource:
            return .calendarSetup
        case .viewSource:
            return .inspectSource
        case .openExactReview:
            return .exactReview(requestedRoute)
        case .removeFromDayView:
            return .unsupportedDayViewEdit(message: dayViewEditMessage)
        case .none:
            return .staleOrUnavailable(message: unavailableMessage)
        }
    }

    /// Handles the route-free source-inspection callback without inventing a
    /// source target or relying on a recovery route.
    static func inspectionDecision(
        in presentation: TrustedDayTrustStatusPresentation?
    ) -> TrustedDayRecoveryOwnerDecision {
        guard presentation?.authority == .trusted else {
            return .staleOrUnavailable(message: unavailableMessage)
        }
        return .inspectSources
    }

    private static func isAllowedExactlyOnce(
        _ route: SourceRecoveryRoute,
        in presentation: TrustedDayTrustStatusPresentation
    ) -> Bool {
        guard case let .action(kind, opaqueRouteID) = route else {
            return false
        }
        guard !opaqueRouteID.isEmpty else {
            return false
        }

        let allowedRoutes: [SourceRecoveryRoute]
        switch kind {
        case .retryRefresh, .openSettings, .reconfigureSource, .viewSource, .removeFromDayView:
            allowedRoutes = presentation.sourceStatuses.map(\.recoveryRoute)
        case .openExactReview:
            allowedRoutes = presentation.conflicts.map(\.reviewRoute)
        case .none:
            return false
        }
        return allowedRoutes.filter { $0 == route }.count == 1
    }
}
