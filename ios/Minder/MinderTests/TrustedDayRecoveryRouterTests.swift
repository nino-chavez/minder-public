import XCTest
@testable import Minder

@MainActor
final class TrustedDayRecoveryRouterTests: XCTestCase {
    func testEachAllowedSourceRouteMapsToItsTypedOwnerDecision() {
        assertSourceRoute(.retryRefresh, equals: .readOnlyRefresh)
        assertSourceRoute(.openSettings, equals: .calendarSetup)
        assertSourceRoute(.reconfigureSource, equals: .calendarSetup)
        assertSourceRoute(.viewSource, equals: .inspectSource)
        assertSourceRoute(.removeFromDayView, equals: .unsupportedDayViewEdit(message: "Day-view editing is not available here. Calendar was not changed."))
    }

    func testExactReviewPreservesTheExactOpaqueConflictRoute() {
        let route = SourceRecoveryRoute.action(kind: .openExactReview, opaqueRouteID: "compare-visible-records")
        let decision = TrustedDayRecoveryRouter.decision(for: route, in: presentation(conflictRoutes: [route]))

        XCTAssertEqual(decision, .exactReview(route))
    }

    func testNoneEmptyAndUnknownRoutesFailClosedWithoutChangingCalendar() {
        let allowed = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "refresh-current")
        let presentation = presentation(sourceRoutes: [allowed])
        let expected = TrustedDayRecoveryOwnerDecision.staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")

        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: .none, in: presentation), expected)
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: .action(kind: .none, opaqueRouteID: "not-an-action"), in: presentation), expected)
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: .action(kind: .retryRefresh, opaqueRouteID: ""), in: presentation), expected)
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: .action(kind: .retryRefresh, opaqueRouteID: "refresh-other"), in: presentation), expected)
    }

    func testStaleRouteFromPriorPresentationFailsClosed() {
        let prior = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "refresh-prior")
        let current = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "refresh-current")

        XCTAssertEqual(
            TrustedDayRecoveryRouter.decision(for: prior, in: presentation(sourceRoutes: [current])),
            .staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")
        )
    }

    func testDuplicateRoutesInTheirOwningSetAreAmbiguousAndFailClosed() {
        let route = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "same-route")
        let reviewRoute = SourceRecoveryRoute.action(kind: .openExactReview, opaqueRouteID: "same-review")

        XCTAssertEqual(
            TrustedDayRecoveryRouter.decision(for: route, in: presentation(sourceRoutes: [route, route])),
            .staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")
        )
        XCTAssertEqual(
            TrustedDayRecoveryRouter.decision(for: reviewRoute, in: presentation(conflictRoutes: [reviewRoute, reviewRoute])),
            .staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")
        )
    }

    func testUnavailablePresentationFailsClosedAndRouteFreeInspectionNeedsAuthority() {
        let route = SourceRecoveryRoute.action(kind: .viewSource, opaqueRouteID: "inspect")
        let expected = TrustedDayRecoveryOwnerDecision.staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")

        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: route, in: nil), expected)
        XCTAssertEqual(TrustedDayRecoveryRouter.inspectionDecision(in: nil), expected)
        XCTAssertEqual(TrustedDayRecoveryRouter.inspectionDecision(in: presentation()), .inspectSources)
    }

    func testRouteKindsCannotCrossAuthorizeBetweenSourcesAndConflicts() {
        let privateSourceRoute = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "private-source-refresh")
        let conflictRoute = SourceRecoveryRoute.action(kind: .openExactReview, opaqueRouteID: "compare-visible")
        let mountedPresentation = presentation(sourceRoutes: [privateSourceRoute], conflictRoutes: [conflictRoute])

        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: privateSourceRoute, in: mountedPresentation), .readOnlyRefresh)
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: conflictRoute, in: mountedPresentation), .exactReview(conflictRoute))
        let sourceOwnedReviewRoute = SourceRecoveryRoute.action(kind: .openExactReview, opaqueRouteID: "source-review")
        let conflictOwnedSourceAction = SourceRecoveryRoute.action(kind: .viewSource, opaqueRouteID: "conflict-source-action")
        let unavailable = TrustedDayRecoveryOwnerDecision.staleOrUnavailable(message: "This action is no longer available. Calendar was not changed.")

        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: sourceOwnedReviewRoute, in: presentation(sourceRoutes: [sourceOwnedReviewRoute])), unavailable)
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: conflictOwnedSourceAction, in: presentation(conflictRoutes: [conflictOwnedSourceAction])), unavailable)
        let malformedConflictRoute = SourceRecoveryRoute.action(kind: .viewSource, opaqueRouteID: "not-a-review")
        XCTAssertEqual(
            TrustedDayRecoveryRouter.decision(for: malformedConflictRoute, in: presentation(conflictRoutes: [malformedConflictRoute])),
            unavailable
        )
    }

    private func assertSourceRoute(
        _ kind: SourceRecoveryRouteKind,
        equals expected: TrustedDayRecoveryOwnerDecision
    ) {
        let route = SourceRecoveryRoute.action(kind: kind, opaqueRouteID: "route-\(kind.rawValue)")
        XCTAssertEqual(TrustedDayRecoveryRouter.decision(for: route, in: presentation(sourceRoutes: [route])), expected)
    }

    private func presentation(
        authority: TrustedDayTrustStatusPresentation.Authority = .trusted,
        sourceRoutes: [SourceRecoveryRoute] = [],
        conflictRoutes: [SourceRecoveryRoute] = []
    ) -> TrustedDayTrustStatusPresentation {
        .init(
            authority: authority,
            heading: "Sources for Work",
            summary: "Current",
            activeViewName: "Work",
            includedSourceCount: 1,
            excludedSourceCount: 0,
            projection: nil,
            viewOptions: [],
            sourceStatus: nil,
            viewCompleteness: .current,
            safetyCoverage: .complete,
            sourceStatuses: sourceRoutes.enumerated().map { offset, route in
                .init(
                    configuredScope: .init(
                        id: .init(rawValue: "source-\(offset)"),
                        adapterKind: .calendar,
                        exactSourceIdentity: .init(rawValue: "identity-\(offset)"),
                        displayName: "Source \(offset)"
                    ),
                    permissionState: .authorized,
                    refreshState: .current,
                    completeness: .complete,
                    lastSuccessfulObservationAt: nil,
                    retainedEvidencePolicy: .doNotDisplay,
                    issueReason: nil,
                    recoveryRoute: route
                )
            },
            dayViews: [],
            conflicts: conflictRoutes.enumerated().map { offset, route in
                .init(
                    id: UUID(),
                    visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-\(offset)"),
                    allowedSourceLabel: nil,
                    allowedOverlapWindow: nil,
                    reason: .overlappingTime,
                    freshness: .current,
                    reviewRoute: route
                )
            }
        )
    }
}
