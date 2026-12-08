import XCTest
@testable import Minder

@MainActor
final class CrossViewConflictReviewResolverTests: XCTestCase {
    func testCurrentPresentationResolvesOnlyForItsExactVisibleTargetAndRoute() {
        let disclosure = makeDisclosure()
        let presentation = makePresentation(conflicts: [disclosure])

        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: presentation,
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .ready(.init(
                visibleTarget: disclosure.visibleTarget,
                reviewRoute: disclosure.reviewRoute,
                reason: .overlappingTime
            ))
        )
    }

    func testUnavailableOrChangedPresentationFailsClosed() {
        let disclosure = makeDisclosure()
        let changed = makeDisclosure(routeID: "review-changed")

        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: nil,
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(authority: .unavailable, conflicts: [disclosure]),
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [changed]),
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .unavailable
        )
    }

    func testDuplicateWrongTargetStaleAndForgedRoutesFailClosed() {
        let disclosure = makeDisclosure()
        let duplicate = makeDisclosure(id: "10000000-0000-0000-0000-000000000042")
        let stale = makeDisclosure(freshness: .stale)
        let otherTarget = ExactTargetIdentity(kind: .calendarEvent, opaqueID: "visible-other")
        let forgedRoute = SourceRecoveryRoute.action(kind: .openExactReview, opaqueRouteID: "review-forged")
        let wrongKindRoute = SourceRecoveryRoute.action(kind: .viewSource, opaqueRouteID: "review-visible-work-occurrence")

        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [disclosure, duplicate]),
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [disclosure]),
                visibleTarget: otherTarget,
                requestedRoute: disclosure.reviewRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [stale]),
                visibleTarget: stale.visibleTarget,
                requestedRoute: stale.reviewRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [disclosure]),
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: forgedRoute
            ),
            .unavailable
        )
        XCTAssertEqual(
            CrossViewConflictReviewResolver.resolve(
                presentation: makePresentation(conflicts: [disclosure]),
                visibleTarget: disclosure.visibleTarget,
                requestedRoute: wrongKindRoute
            ),
            .unavailable
        )
    }

    func testResolutionDoesNotCarryExcludedSourceFields() throws {
        let disclosure = makeDisclosure(
            allowedSourceLabel: "Allowed source label",
            allowedOverlapWindow: .init(start: .now, end: .now.addingTimeInterval(60))
        )
        let result = CrossViewConflictReviewResolver.resolve(
            presentation: makePresentation(conflicts: [disclosure]),
            visibleTarget: disclosure.visibleTarget,
            requestedRoute: disclosure.reviewRoute
        )
        let ready = try XCTUnwrap(result.readyReview)
        let fields = Mirror(reflecting: ready).children.compactMap(\.label)

        XCTAssertEqual(fields, ["visibleTarget", "reviewRoute", "reason"])
        XCTAssertFalse(fields.contains("allowedSourceLabel"))
        XCTAssertFalse(fields.contains("allowedOverlapWindow"))
    }

    private func makeDisclosure(
        id: String = "10000000-0000-0000-0000-000000000041",
        routeID: String = "review-visible-work-occurrence",
        freshness: SourceRefreshState = .current,
        allowedSourceLabel: String? = nil,
        allowedOverlapWindow: PrivacySafeOverlapWindow? = nil
    ) -> PrivacySafeConflictDisclosure {
        .init(
            id: UUID(uuidString: id)!,
            visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-work-occurrence"),
            allowedSourceLabel: allowedSourceLabel,
            allowedOverlapWindow: allowedOverlapWindow,
            reason: .overlappingTime,
            freshness: freshness,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: routeID)
        )
    }

    private func makePresentation(
        authority: TrustedDayTrustStatusPresentation.Authority = .trusted,
        conflicts: [PrivacySafeConflictDisclosure]
    ) -> TrustedDayTrustStatusPresentation {
        .init(
            authority: authority,
            heading: "Sources for Work",
            summary: "Current",
            activeViewName: "Work",
            includedSourceCount: 1,
            excludedSourceCount: 1,
            projection: nil,
            viewOptions: [],
            sourceStatus: nil,
            viewCompleteness: .current,
            safetyCoverage: .complete,
            sourceStatuses: [],
            dayViews: [],
            conflicts: conflicts
        )
    }
}

private extension CrossViewConflictReviewResolver.Resolution {
    var readyReview: CrossViewConflictReviewResolver.ReadyReview? {
        guard case let .ready(review) = self else { return nil }
        return review
    }
}
