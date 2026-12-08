import Foundation

/// Resolves a compact conflict disclosure into a review surface only when the
/// opaque route and the visible target still describe the same exact review.
/// Excluded-source records and fields are intentionally not accepted here.
enum CrossViewConflictReviewResolver {
    struct ReadyReview: Equatable, Sendable {
        let visibleTarget: ExactTargetIdentity
        let reviewRoute: SourceRecoveryRoute
        let reason: ConflictDisclosureReason
    }

    enum Resolution: Equatable, Sendable {
        case ready(ReadyReview)
        case unavailable
    }

    enum Action: Equatable, Sendable {
        case openAllSources
        case keepSeparate
        case close
    }

    static func resolve(
        presentation: TrustedDayTrustStatusPresentation?,
        visibleTarget: ExactTargetIdentity,
        requestedRoute: SourceRecoveryRoute
    ) -> Resolution {
        guard case let .exactReview(authorizedRoute) = TrustedDayRecoveryRouter.decision(
            for: requestedRoute,
            in: presentation
        ),
              authorizedRoute == requestedRoute,
              !visibleTarget.opaqueID.isEmpty,
              let disclosure = currentDisclosure(
                for: requestedRoute,
                in: presentation
              ),
              disclosure.visibleTarget == visibleTarget else {
            return .unavailable
        }

        return .ready(.init(
            visibleTarget: visibleTarget,
            reviewRoute: requestedRoute,
            reason: disclosure.reason
        ))
    }

    private static func currentDisclosure(
        for route: SourceRecoveryRoute,
        in presentation: TrustedDayTrustStatusPresentation?
    ) -> PrivacySafeConflictDisclosure? {
        let matches = presentation?.conflicts.filter {
            $0.freshness == .current && $0.reviewRoute == route
        } ?? []
        guard matches.count == 1 else { return nil }
        return matches[0]
    }
}
