import XCTest
@testable import Minder

@MainActor
final class SourceTrustPresentationTests: XCTestCase {
    func testPartialViewWinsOverLimitedSafetyAndMakesUnknownCountExplicit() {
        let projection = makeProjection(viewCompleteness: .partial, safetyCoverage: .limited, statuses: [status(name: "Work calendar", completeness: .unavailable, issue: .refreshFailed)])

        let presentation = SourceStatusPresentation.make(projection: projection, activeViewName: "Work")

        XCTAssertEqual(presentation.kind, .partial)
        XCTAssertEqual(presentation.title, "Partial — a required source could not refresh")
        XCTAssertEqual(presentation.recoveryRoute, .none)
        XCTAssertTrue(presentation.detail.contains("unknown"))
    }

    func testPartialViewDoesNotDiscloseTheFirstDegradedExcludedSource() {
        let projection = makeProjection(
            viewCompleteness: .partial,
            safetyCoverage: .limited,
            statuses: [
                status(name: "Private family calendar", completeness: .unavailable, issue: .permissionDenied),
                status(name: "Work calendar", completeness: .unavailable, issue: .refreshFailed),
            ]
        )

        let presentation = SourceStatusPresentation.make(projection: projection, activeViewName: "Work")

        XCTAssertEqual(presentation.kind, .partial)
        XCTAssertFalse(presentation.title.contains("Private family calendar"))
        XCTAssertFalse(presentation.title.contains("Work calendar"))
        XCTAssertEqual(presentation.recoveryRoute, .none)
    }

    func testExcludedSourceFailureKeepsCurrentViewAndLimitsConflictCheck() {
        let projection = makeProjection(viewCompleteness: .current, safetyCoverage: .limited, statuses: [status(name: "Family calendar", completeness: .unavailable, issue: .unavailable)])

        let presentation = SourceStatusPresentation.make(projection: projection, activeViewName: "Work")

        XCTAssertEqual(presentation.kind, .limited)
        XCTAssertTrue(presentation.title.hasPrefix("Conflict check limited"))
        XCTAssertFalse(presentation.title.contains("Family calendar"))
        XCTAssertEqual(presentation.recoveryRoute, .none)
        XCTAssertTrue(presentation.detail.hasPrefix("Work is current"))
    }

    func testExcludedRefreshingSourceDoesNotOverrideLimitedSafetyOrExposeRecovery() {
        let projection = makeProjection(
            viewCompleteness: .current,
            safetyCoverage: .limited,
            statuses: [
                status(name: "Work calendar", completeness: .complete, issue: nil, refreshState: .current),
                status(name: "Private family calendar", completeness: .partial, issue: nil, refreshState: .refreshing),
            ]
        )

        let presentation = SourceStatusPresentation.make(projection: projection, activeViewName: "Work")

        XCTAssertEqual(presentation.kind, .limited)
        XCTAssertFalse(presentation.title.contains("Private family calendar"))
        XCTAssertFalse(presentation.title.hasPrefix("Refreshing"))
        XCTAssertEqual(presentation.recoveryRoute, .none)
    }

    func testConflictDisclosureNeverNeedsExcludedRecordContent() {
        let disclosure = PrivacySafeConflictDisclosure(
            id: UUID(),
            visibleTarget: ExactTargetIdentity(kind: .calendarEvent, opaqueID: "visible"),
            allowedSourceLabel: nil,
            allowedOverlapWindow: nil,
            reason: .overlappingTime,
            freshness: .current,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "review")
        )

        XCTAssertNil(disclosure.allowedSourceLabel)
        XCTAssertNil(disclosure.allowedOverlapWindow)
        XCTAssertEqual(disclosure.reviewRoute.kind, .openExactReview)
    }

    func testAccessibilityAnnouncementNamesScopeBeforeStatus() {
        let view = DayViewSelectionPresentation(
            id: DayViewID(rawValue: UUID()),
            name: "Work",
            includedSourceCount: 3,
            isAllSources: false,
            isSelected: true
        )
        let status = SourceStatusPresentation(
            kind: .current,
            title: "Sources current",
            detail: "Work has current source evidence.",
            systemImage: "checkmark.circle",
            recoveryRoute: .none
        )

        XCTAssertEqual(
            DayViewAccessibilityPresentation.selectionAnnouncement(view: view, excludedSourceCount: 3, status: status),
            "Work selected. 3 sources included. 3 excluded. Sources current."
        )
        XCTAssertEqual(DayViewAccessibilityPresentation.statusHint(status), "Opens Sources")
    }

    func testSourceFreshnessAgeSaysWhenTheSourceWasLastRead() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let now = calendar.date(from: DateComponents(year: 2026, month: 9, day: 24, hour: 22, minute: 51))!
        let earlierToday = now.addingTimeInterval(-60)
        let twoDaysAgo = now.addingTimeInterval(-2 * 86_400)

        let current = SourceListView.freshnessAge(of: .current, lastSuccess: earlierToday, now: now, calendar: calendar)
        XCTAssertEqual(current?.hasPrefix("checked "), true)
        XCTAssertEqual(current?.contains("2026"), false, "A read from today shows only its time.")

        let olderCurrent = SourceListView.freshnessAge(of: .current, lastSuccess: twoDaysAgo, now: now, calendar: calendar)
        XCTAssertEqual(olderCurrent?.hasPrefix("checked "), true)
        XCTAssertEqual(olderCurrent?.contains("2026"), true, "A read from another day names its date.")

        let stale = SourceListView.freshnessAge(of: .stale, lastSuccess: twoDaysAgo, now: now, calendar: calendar)
        XCTAssertEqual(stale?.hasPrefix("last updated "), true)
        XCTAssertNil(SourceListView.freshnessAge(of: .failed, lastSuccess: nil, now: now, calendar: calendar), "Without a successful read the line is the state alone.")
    }

    func testSourceListNamesOnlyViewsThatSingleTheSourceOut() {
        let work = ConfiguredSourceScopeID(rawValue: "work")
        let family = ConfiguredSourceScopeID(rawValue: "family")
        let views = [
            dayView(name: "All sources", kind: .builtInAllSources, membership: .allConfigured),
            dayView(name: "Work", kind: .saved, membership: .exact([work])),
        ]

        XCTAssertEqual(SourceListView.memberships(for: work, in: views), ["Work"])
        XCTAssertEqual(SourceListView.memberships(for: family, in: views), [])
    }

    private func dayView(name: String, kind: DayViewKind, membership: DayViewMembership) -> DayView {
        DayView(id: DayViewID(rawValue: UUID()), name: name, kind: kind, membership: membership, sortOrder: 0, createdAt: .distantPast, updatedAt: .distantPast)
    }

    private func makeProjection(viewCompleteness: ViewCompleteness, safetyCoverage: SafetyCoverage, statuses: [ProjectedSourceStatus]) -> TrustedProjection {
        TrustedProjection(id: UUID(), dayViewID: DayViewID(rawValue: UUID()), includedSnapshotIDs: [], sourceStatuses: statuses, relationshipIDs: [], visibleEvidenceIDs: [], excludedSourceCount: 1, affectedItemCount: AffectedItemCount(state: .unknown, value: nil), crossViewConflictDisclosures: [], unresolvedRelationshipIDs: [], viewCompleteness: viewCompleteness, safetyCoverage: safetyCoverage, generatedAt: .distantPast, expiresAt: nil)
    }

    private func status(
        name: String,
        completeness: SourceCompleteness,
        issue: SourceIssueReason?,
        refreshState: SourceRefreshState = .failed
    ) -> ProjectedSourceStatus {
        ProjectedSourceStatus(
            configuredScope: ConfiguredSourceScope(id: ConfiguredSourceScopeID(rawValue: name), adapterKind: .calendar, exactSourceIdentity: OpaqueSourceIdentity(rawValue: name), displayName: name),
            permissionState: .authorized,
            refreshState: refreshState,
            completeness: completeness,
            lastSuccessfulObservationAt: nil,
            retainedEvidencePolicy: .doNotDisplay,
            issueReason: issue,
            recoveryRoute: .action(kind: .retryRefresh, opaqueRouteID: "retry")
        )
    }
}
