import XCTest
@testable import Minder

@MainActor
final class TrustedDayUIScenariosTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testScenarioContractsAreDeterministicAndReadOnly() {
        for scenario in TrustedDayUIScenarios.Scenario.allCases {
            let first = make(scenario)
            let second = make(scenario)

            XCTAssertEqual(first.result.projection, second.result.projection, "\(scenario)")
            XCTAssertEqual(first.dayViewStore, second.dayViewStore, "\(scenario)")
            XCTAssertEqual(first.result.timelineItems.map(\.id), second.result.timelineItems.map(\.id), "\(scenario)")
            XCTAssertTrue(first.result.readinessPlans.isEmpty, "\(scenario)")
            assertExpectedPresentation(first, scenario: scenario)
        }
    }

    func testCurrentAllSourcesAndCurrentSavedViewAreComplete() {
        let all = make(.currentAllSources)
        let saved = make(.currentSavedView)

        XCTAssertEqual(all.result.projection.viewCompleteness, .current)
        XCTAssertEqual(all.result.projection.safetyCoverage, .complete)
        XCTAssertEqual(all.dayViewStore.excludedSourceCount, 0)
        XCTAssertEqual(saved.result.projection.viewCompleteness, .current)
        XCTAssertEqual(saved.result.projection.safetyCoverage, .complete)
        XCTAssertEqual(saved.dayViewStore.includedSourceIDs.count, 1)
        XCTAssertEqual(saved.result.projection.excludedSourceCount, 1)
    }

    func testRefreshingIncludedIsPartialLimitedAndHasOpaqueRecovery() throws {
        let fixture = make(.refreshingIncluded)
        let work = try XCTUnwrap(fixture.result.projection.sourceStatuses.first { $0.configuredScope.displayName == "Work calendar" })

        XCTAssertEqual(fixture.result.projection.viewCompleteness, .partial)
        XCTAssertEqual(fixture.result.projection.safetyCoverage, .limited)
        XCTAssertEqual(work.permissionState, .authorized)
        XCTAssertEqual(work.refreshState, .refreshing)
        XCTAssertEqual(work.completeness, .partial)
        XCTAssertNil(work.issueReason)
        XCTAssertEqual(fixture.expected.recoveryRoute, .opaque(kind: .retryRefresh, opaqueRouteID: "ui-scenario-work-refresh"))
    }

    func testExcludedPrivateSourceIsLimitedWithoutCompactDisclosure() {
        let fixture = make(.excludedPrivateSourceLimited)

        XCTAssertEqual(fixture.result.projection.viewCompleteness, .current)
        XCTAssertEqual(fixture.result.projection.safetyCoverage, .limited)
        XCTAssertTrue(fixture.result.projection.sourceStatuses.map(\.configuredScope.displayName).contains("Private family calendar"))
    }

    func testDanglingSavedViewRemainsExactPartialAndNeverBroadens() throws {
        let fixture = make(.danglingSavedViewPartial)
        let active = try XCTUnwrap(fixture.dayViewStore.activeDayView)

        XCTAssertEqual(active.membership, .exact([ConfiguredSourceScopeID(rawValue: "ui-scenario-work"), ConfiguredSourceScopeID(rawValue: "ui-scenario-removed-source")]))
        XCTAssertEqual(fixture.dayViewStore.includedSourceIDs.count, 2)
        XCTAssertEqual(fixture.result.projection.viewCompleteness, .partial)
        XCTAssertEqual(fixture.result.projection.safetyCoverage, .limited)
        XCTAssertTrue(fixture.result.timelineItems.isEmpty)
    }

    func testCrossViewExactConflictBindsOnlyTheVisibleWorkTarget() throws {
        let fixture = make(.crossViewExactConflict)
        XCTAssertEqual(fixture.result.projection.crossViewConflictDisclosures.count, 1)
        XCTAssertEqual(fixture.result.cards.count, 1)
        let conflict = try XCTUnwrap(fixture.result.projection.crossViewConflictDisclosures.first)
        let visibleWork = try XCTUnwrap(fixture.result.cards.first?.primary)
        let presentation = TrustedDayTrustStatusPresentation.make(
            projection: fixture.result.projection,
            dayViewStore: fixture.dayViewStore,
            now: now
        )

        XCTAssertEqual(fixture.dayViewStore.activeDayView?.name, "Work")
        XCTAssertEqual(fixture.dayViewStore.includedSourceIDs.count, 1)
        XCTAssertEqual(fixture.result.projection.excludedSourceCount, 1)
        XCTAssertEqual(conflict.visibleTarget, ExactTargetIdentity(kind: .calendarEvent, opaqueID: visibleWork.id))
        XCTAssertNil(conflict.allowedSourceLabel)
        XCTAssertNil(conflict.allowedOverlapWindow)
        XCTAssertEqual(conflict.freshness, SourceRefreshState.current)
        XCTAssertEqual(conflict.reviewRoute.kind, SourceRecoveryRouteKind.openExactReview)
        XCTAssertEqual(conflict.reviewRoute.opaqueRouteID, "ui-scenario-visible-work-conflict-review")
        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.conflicts, [conflict])
        XCTAssertEqual(
            TrustedDayRecoveryRouter.decision(for: conflict.reviewRoute, in: presentation),
            .exactReview(conflict.reviewRoute)
        )
    }

    private func make(_ scenario: TrustedDayUIScenarios.Scenario) -> TrustedDayUIScenarios.Bundle {
        TrustedDayUIScenarios.make(scenario, day: now, now: now, calendar: calendar)
    }

    private func assertExpectedPresentation(
        _ fixture: TrustedDayUIScenarios.Bundle,
        scenario: TrustedDayUIScenarios.Scenario
    ) {
        let presentation = TrustedDayTrustStatusPresentation.make(
            projection: fixture.result.projection,
            dayViewStore: fixture.dayViewStore,
            now: now
        )
        let compactTitle = presentation.sourceStatus?.title ?? presentation.heading
        let compactText = [presentation.sourceStatus?.title, presentation.sourceStatus?.detail, presentation.heading, presentation.summary].compactMap { $0 }.joined(separator: " ")
        let route: TrustedDayUIScenarios.Expected.RecoveryRoute
        if case let .action(kind, opaqueRouteID) = presentation.sourceStatus?.recoveryRoute {
            route = .opaque(kind: kind, opaqueRouteID: opaqueRouteID)
        } else {
            route = .absent
        }
        let inspectionLabels = fixture.result.projection.sourceStatuses.map(\.configuredScope.displayName).sorted()

        XCTAssertEqual(fixture.expected.compactStatusTitle, compactTitle, "\(scenario)")
        XCTAssertEqual(fixture.expected.recoveryRoute, route, "\(scenario)")
        XCTAssertEqual(fixture.expected.inspectionSourceLabels, inspectionLabels, "\(scenario)")
        XCTAssertTrue(fixture.expected.compactMustNotContain.allSatisfy { !compactText.contains($0) }, "\(scenario)")
        let conflictRoute: TrustedDayUIScenarios.Expected.RecoveryRoute
        if case let .action(kind, opaqueRouteID) = presentation.conflicts.first?.reviewRoute {
            conflictRoute = .opaque(kind: kind, opaqueRouteID: opaqueRouteID)
        } else {
            conflictRoute = .absent
        }
        XCTAssertEqual(fixture.expected.conflictRoute, conflictRoute, "\(scenario)")
        if let expectedDetail = fixture.expected.conflictDetail {
            guard let conflict = presentation.conflicts.first else {
                return XCTFail("Missing expected conflict for \(scenario)")
            }
            XCTAssertNil(conflict.allowedSourceLabel, "\(scenario)")
            XCTAssertNil(conflict.allowedOverlapWindow, "\(scenario)")
            XCTAssertEqual(expectedDetail, "Another configured source may overlap this time.", "\(scenario)")
        }
    }
}
