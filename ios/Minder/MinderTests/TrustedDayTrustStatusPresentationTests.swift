import XCTest
@testable import Minder

@MainActor
final class TrustedDayTrustStatusPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testCompleteTrustedProjectionShowsAuthoritativeCurrentStatus() {
        let fixture = makeFixture()

        let presentation = makePresentation(fixture: fixture)

        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.heading, "Sources for Work")
        XCTAssertEqual(presentation.sourceStatus?.kind, .current)
        XCTAssertEqual(presentation.summary, "1 source included · 1 excluded · view complete · conflict check complete")
    }

    func testPickerOptionsComeOnlyFromTheValidatedStoreSnapshot() {
        let fixture = makeFixture()

        let presentation = makePresentation(fixture: fixture)

        XCTAssertEqual(
            presentation.viewOptions,
            DayViewSelectionPresentation.make(store: fixture.store)
        )
        XCTAssertEqual(presentation.viewOptions.map(\.name), ["All sources", "Work"])
        XCTAssertEqual(presentation.viewOptions.filter(\.isSelected).map(\.name), ["Work"])
    }

    func testPartialAndLimitedStatesRemainAuthoritativeButNeverCurrent() {
        let fixture = makeFixture()
        let partial = makeProjection(
            fixture: fixture,
            viewCompleteness: .partial,
            safetyCoverage: .limited,
            statuses: [
                status(for: fixture.work, completeness: .unavailable, issue: .refreshFailed),
                status(for: fixture.family)
            ]
        )

        let presentation = makePresentation(fixture: fixture, projection: partial)

        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.sourceStatus?.kind, .partial)
        XCTAssertFalse(presentation.sourceStatus?.title.contains("Sources current") ?? true)
        XCTAssertTrue(presentation.summary.contains("view partial"))
        XCTAssertTrue(presentation.summary.contains("conflict check limited"))
    }

    func testFutureExpiredAndWrongViewFailClosedWhileAValidPartialPairRemainsAvailable() {
        let fixture = makeFixture()
        let future = makeProjection(fixture: fixture, generatedAt: now.addingTimeInterval(1))
        let expired = makeProjection(fixture: fixture, expiresAt: now)
        let wrongView = makeProjection(fixture: fixture, dayViewID: fixture.all.id)
        let partial = makeProjection(
            fixture: fixture,
            viewCompleteness: .partial,
            safetyCoverage: .limited,
            statuses: [
                status(for: fixture.work, completeness: .unavailable, issue: .refreshFailed),
                status(for: fixture.family)
            ]
        )

        [
            makePresentation(fixture: fixture, projection: future),
            makePresentation(fixture: fixture, projection: expired),
            makePresentation(fixture: fixture, projection: wrongView)
        ].forEach {
            XCTAssertEqual($0.authority, .unavailable)
            XCTAssertEqual($0.heading, "Source status unavailable")
            XCTAssertFalse($0.summary.contains("Sources current"))
        }

        let partialPresentation = makePresentation(fixture: fixture, projection: partial)
        XCTAssertEqual(partialPresentation.authority, .trusted)
        XCTAssertEqual(partialPresentation.sourceStatus?.kind, .partial)
    }

    func testConfiguredSourceIdentityAndExcludedCountMismatchesFailClosed() {
        let fixture = makeFixture()
        let renamedFamily = ConfiguredSourceScope(
            id: fixture.family.id,
            adapterKind: .calendar,
            exactSourceIdentity: fixture.family.exactSourceIdentity,
            displayName: "Private family calendar"
        )
        let identityMismatch = makeProjection(
            fixture: fixture,
            statuses: [status(for: fixture.work), status(for: renamedFamily)]
        )
        let countMismatch = makeProjection(fixture: fixture, excludedSourceCount: 0)

        XCTAssertEqual(makePresentation(fixture: fixture, projection: identityMismatch).authority, .unavailable)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: countMismatch).authority, .unavailable)
    }

    func testExcludedDegradedSourceStaysGenericAndLimited() {
        let fixture = makeFixture()
        let projection = makeProjection(
            fixture: fixture,
            viewCompleteness: .current,
            safetyCoverage: .limited,
            statuses: [
                status(for: fixture.work),
                status(for: fixture.family, completeness: .unavailable, issue: .refreshFailed, recoveryRoute: .action(kind: .retryRefresh, opaqueRouteID: "family-private"))
            ]
        )

        let presentation = makePresentation(fixture: fixture, projection: projection)

        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.sourceStatus?.kind, .limited)
        XCTAssertNil(presentation.sourceStatus?.recoveryRoute.opaqueRouteID)
        XCTAssertFalse(presentation.sourceStatus?.title.contains("Private family") ?? true)
        XCTAssertFalse(presentation.sourceStatus?.title.contains("Sources current") ?? true)
    }

    func testIncludedRefreshingSourceNamesOnlyTheIncludedSourceAndForwardsItsRoute() {
        let fixture = makeFixture()
        let recovery = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "work-refresh")
        let projection = makeProjection(
            fixture: fixture,
            viewCompleteness: .partial,
            safetyCoverage: .limited,
            statuses: [
                status(for: fixture.work, refreshState: .refreshing, recoveryRoute: recovery),
                status(for: fixture.family)
            ]
        )

        let presentation = makePresentation(fixture: fixture, projection: projection)

        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.sourceStatus?.kind, .refreshing)
        XCTAssertEqual(presentation.sourceStatus?.title, "Refreshing Work…")
        XCTAssertEqual(presentation.sourceStatus?.detail, "Work is refreshing. Today may be incomplete until it returns.")
        XCTAssertFalse(presentation.sourceStatus?.title.contains("Sources current") ?? true)
        XCTAssertEqual(presentation.sourceStatus?.recoveryRoute, recovery)
    }

    func testEveryIncludedRecoveryReasonIsNamedAndNeverClaimsCurrent() {
        let fixture = makeFixture()
        let cases: [(SourceIssueReason, String, String, SourcePermissionState)] = [
            (.permissionDenied, "Work access is off", "Work access is off.", .denied),
            (.permissionRevoked, "Work access was revoked", "Work access was revoked.", .revoked),
            (.refreshFailed, "Work could not refresh", "Work could not refresh.", .authorized),
            (.stale, "Work is out of date", "Work is out of date.", .authorized),
            (.removed, "Work is no longer configured", "Work is no longer configured.", .authorized),
            (.unsupported, "Work is unavailable on this device", "Work is unavailable on this device.", .unavailable),
            (.unavailable, "Work is unavailable", "Work is unavailable.", .unavailable)
        ]

        for (issue, reason, sentence, permission) in cases {
            let route = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "work-\(issue.rawValue)")
            let projection = makeProjection(
                fixture: fixture,
                viewCompleteness: .partial,
                safetyCoverage: .limited,
                statuses: [
                    status(for: fixture.work, permission: permission, completeness: .unavailable, issue: issue, recoveryRoute: route),
                    status(for: fixture.family)
                ]
            )

            let presentation = makePresentation(fixture: fixture, projection: projection)

            XCTAssertEqual(presentation.authority, .trusted, "\(issue)")
            XCTAssertEqual(presentation.sourceStatus?.title, "Partial — \(reason)", "\(issue)")
            XCTAssertEqual(presentation.sourceStatus?.detail, "\(sentence) This view may be missing commitments.", "\(issue)")
            XCTAssertFalse(presentation.sourceStatus?.title.contains("Sources current") ?? true, "\(issue)")
            XCTAssertEqual(presentation.sourceStatus?.recoveryRoute, route, "\(issue)")
        }
    }

    func testDanglingSavedViewMemberRequiresPartialAndLimitedClaims() {
        let fixture = makeDanglingFixture()
        let correct = makeProjection(
            fixture: fixture,
            viewCompleteness: .partial,
            safetyCoverage: .limited
        )
        let contradictory = makeProjection(fixture: fixture)

        let partial = makePresentation(fixture: fixture, projection: correct)

        XCTAssertEqual(partial.authority, .trusted)
        XCTAssertEqual(partial.sourceStatus?.kind, .partial)
        XCTAssertFalse(partial.sourceStatus?.title.contains("Sources current") ?? true)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: contradictory).authority, .unavailable)
    }

    func testCurrentAndCompleteClaimsMustAgreeWithEverySourceStatus() {
        let fixture = makeFixture()
        let forgedCurrent = makeProjection(
            fixture: fixture,
            statuses: [
                status(for: fixture.work, completeness: .unavailable, issue: .refreshFailed),
                status(for: fixture.family)
            ]
        )

        let presentation = makePresentation(fixture: fixture, projection: forgedCurrent)

        XCTAssertEqual(presentation.authority, .unavailable)
        XCTAssertFalse(presentation.summary.contains("Sources current"))
    }

    func testCurrentSourceWithoutSuccessfulObservationFailsClosed() {
        let fixture = makeFixture()
        let projection = makeProjection(
            fixture: fixture,
            statuses: [
                status(for: fixture.work, omitLastSuccess: true),
                status(for: fixture.family)
            ]
        )

        XCTAssertEqual(makePresentation(fixture: fixture, projection: projection).authority, .unavailable)
    }

    func testPrivacyFallbackAndConflictDisclosureRemainContractOnly() {
        let fixture = makeFixture()
        let disclosure = PrivacySafeConflictDisclosure(
            id: UUID(),
            visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-row"),
            allowedSourceLabel: nil,
            allowedOverlapWindow: nil,
            reason: .unavailableComparisonEvidence,
            freshness: .current,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "opaque-compare")
        )
        let projection = makeProjection(fixture: fixture, conflicts: [disclosure])

        let presentation = makePresentation(fixture: fixture, projection: projection)

        XCTAssertEqual(presentation.authority, .trusted)
        XCTAssertEqual(presentation.conflicts, [disclosure])
        XCTAssertNil(presentation.conflicts.first?.allowedSourceLabel)
        XCTAssertNil(presentation.conflicts.first?.allowedOverlapWindow)
        XCTAssertEqual(presentation.conflicts.first?.reviewRoute.opaqueRouteID, "opaque-compare")
    }

    func testStaleAndWrongRouteConflictDisclosuresFailClosedBeforeRendering() {
        let fixture = makeFixture()
        let stale = PrivacySafeConflictDisclosure(
            id: UUID(), visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-row"), allowedSourceLabel: nil, allowedOverlapWindow: nil,
            reason: .overlappingTime, freshness: .stale, reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "compare")
        )
        let wrongRoute = PrivacySafeConflictDisclosure(
            id: UUID(), visibleTarget: .init(kind: .calendarEvent, opaqueID: "another-visible-row"), allowedSourceLabel: nil, allowedOverlapWindow: nil,
            reason: .overlappingTime, freshness: .current, reviewRoute: .action(kind: .retryRefresh, opaqueRouteID: "not-a-review")
        )

        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [stale])).authority, .unavailable)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [wrongRoute])).authority, .unavailable)
    }

    func testInvalidAffectedCountAndFutureSourceObservationFailClosed() {
        let fixture = makeFixture()
        let invalidCount = makeProjection(fixture: fixture, affectedItemCount: .init(state: .known, value: nil))
        let futureSource = makeProjection(
            fixture: fixture,
            statuses: [
                status(for: fixture.work, lastSuccess: now.addingTimeInterval(1)),
                status(for: fixture.family)
            ]
        )

        XCTAssertEqual(makePresentation(fixture: fixture, projection: invalidCount).authority, .unavailable)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: futureSource).authority, .unavailable)
    }

    func testInvalidConflictWindowAndEmptyAllowedLabelFailClosed() {
        let fixture = makeFixture()
        let invalidWindow = PrivacySafeConflictDisclosure(
            id: UUID(), visibleTarget: .init(kind: .calendarEvent, opaqueID: "visible-row"), allowedSourceLabel: nil,
            allowedOverlapWindow: .init(start: now, end: now), reason: .overlappingTime, freshness: .current,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "compare")
        )
        let emptyLabel = PrivacySafeConflictDisclosure(
            id: UUID(), visibleTarget: .init(kind: .calendarEvent, opaqueID: "another-visible-row"), allowedSourceLabel: "",
            allowedOverlapWindow: nil, reason: .overlappingTime, freshness: .current,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "compare")
        )

        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [invalidWindow])).authority, .unavailable)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [emptyLabel])).authority, .unavailable)
    }

    func testDuplicateConflictDisclosureIdentityOrTargetFailsClosed() {
        let fixture = makeFixture()
        let sharedID = UUID()
        let first = conflict(id: sharedID, target: "visible-row")
        let duplicateID = conflict(id: sharedID, target: "another-visible-row")
        let duplicateTarget = conflict(id: UUID(), target: "visible-row")

        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [first, duplicateID])).authority, .unavailable)
        XCTAssertEqual(makePresentation(fixture: fixture, projection: makeProjection(fixture: fixture, conflicts: [first, duplicateTarget])).authority, .unavailable)
    }

    func testOpaqueRecoveryRouteIsForwardedWithoutInterpretation() {
        let route = SourceRecoveryRoute.action(kind: .openSettings, opaqueRouteID: "opaque-settings-route")
        var received: SourceRecoveryRoute?

        TrustedDayTrustStatusPresentation.forwardRecovery(route) { received = $0 }

        XCTAssertEqual(received, route)
    }

    private func makePresentation(
        fixture: Fixture,
        projection: TrustedProjection? = nil
    ) -> TrustedDayTrustStatusPresentation {
        TrustedDayTrustStatusPresentation.make(
            projection: projection ?? fixture.projection,
            dayViewStore: fixture.store,
            now: now
        )
    }

    private func makeFixture() -> Fixture {
        let work = source(id: "work", name: "Work")
        let family = source(id: "family", name: "Private family")
        let all = dayView(id: UUID(), name: "All sources", membership: .allConfigured, kind: .builtInAllSources)
        let workView = dayView(id: UUID(), name: "Work", membership: .exact([work.id]), kind: .saved)
        let store = DayViewStore(configuredSources: [work, family], dayViews: [all, workView], activeDayViewID: workView.id)
        return .init(work: work, family: family, all: all, store: store, projection: makeProjection(work: work, family: family, dayViewID: workView.id))
    }

    private func makeDanglingFixture() -> Fixture {
        let work = source(id: "work", name: "Work")
        let family = source(id: "family", name: "Private family")
        let all = dayView(id: UUID(), name: "All sources", membership: .allConfigured, kind: .builtInAllSources)
        let dangling = ConfiguredSourceScopeID(rawValue: "removed-source")
        let saved = dayView(id: UUID(), name: "Work and removed", membership: .exact([work.id, dangling]), kind: .saved)
        let store = DayViewStore(configuredSources: [work, family], dayViews: [all, saved], activeDayViewID: saved.id)
        return .init(work: work, family: family, all: all, store: store, projection: makeProjection(work: work, family: family, dayViewID: saved.id))
    }

    private func makeProjection(
        fixture: Fixture,
        dayViewID: DayViewID? = nil,
        generatedAt: Date? = nil,
        expiresAt: Date? = nil,
        excludedSourceCount: Int? = nil,
        viewCompleteness: ViewCompleteness = .current,
        safetyCoverage: SafetyCoverage = .complete,
        statuses: [ProjectedSourceStatus]? = nil,
        affectedItemCount: AffectedItemCount = .init(state: .known, value: 0),
        conflicts: [PrivacySafeConflictDisclosure] = []
    ) -> TrustedProjection {
        makeProjection(
            work: fixture.work,
            family: fixture.family,
            dayViewID: dayViewID ?? fixture.store.activeDayViewID,
            generatedAt: generatedAt ?? now,
            expiresAt: expiresAt,
            excludedSourceCount: excludedSourceCount ?? fixture.store.excludedSourceCount,
            viewCompleteness: viewCompleteness,
            safetyCoverage: safetyCoverage,
            statuses: statuses,
            affectedItemCount: affectedItemCount,
            conflicts: conflicts
        )
    }

    private func makeProjection(
        work: ConfiguredSourceScope,
        family: ConfiguredSourceScope,
        dayViewID: DayViewID,
        generatedAt: Date? = nil,
        expiresAt: Date? = nil,
        excludedSourceCount: Int = 1,
        viewCompleteness: ViewCompleteness = .current,
        safetyCoverage: SafetyCoverage = .complete,
        statuses: [ProjectedSourceStatus]? = nil,
        affectedItemCount: AffectedItemCount = .init(state: .known, value: 0),
        conflicts: [PrivacySafeConflictDisclosure] = []
    ) -> TrustedProjection {
        .init(
            id: UUID(),
            dayViewID: dayViewID,
            includedSnapshotIDs: [],
            sourceStatuses: statuses ?? [status(for: work), status(for: family)],
            relationshipIDs: [],
            visibleEvidenceIDs: [],
            excludedSourceCount: excludedSourceCount,
            affectedItemCount: affectedItemCount,
            crossViewConflictDisclosures: conflicts,
            unresolvedRelationshipIDs: [],
            viewCompleteness: viewCompleteness,
            safetyCoverage: safetyCoverage,
            generatedAt: generatedAt ?? now,
            expiresAt: expiresAt
        )
    }

    private func source(id: String, name: String) -> ConfiguredSourceScope {
        .init(id: .init(rawValue: id), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "identity-\(id)"), displayName: name)
    }

    private func conflict(id: UUID, target: String) -> PrivacySafeConflictDisclosure {
        .init(
            id: id,
            visibleTarget: .init(kind: .calendarEvent, opaqueID: target),
            allowedSourceLabel: nil,
            allowedOverlapWindow: nil,
            reason: .overlappingTime,
            freshness: .current,
            reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "compare-\(target)")
        )
    }

    private func status(
        for source: ConfiguredSourceScope,
        permission: SourcePermissionState = .authorized,
        completeness: SourceCompleteness = .complete,
        issue: SourceIssueReason? = nil,
        refreshState: SourceRefreshState = .current,
        recoveryRoute: SourceRecoveryRoute = .none,
        lastSuccess: Date? = nil,
        omitLastSuccess: Bool = false
    ) -> ProjectedSourceStatus {
        .init(
            configuredScope: source,
            permissionState: permission,
            refreshState: refreshState,
            completeness: completeness,
            lastSuccessfulObservationAt: omitLastSuccess ? nil : lastSuccess ?? now,
            retainedEvidencePolicy: .doNotDisplay,
            issueReason: issue,
            recoveryRoute: recoveryRoute
        )
    }

    private func dayView(id: UUID, name: String, membership: DayViewMembership, kind: DayViewKind) -> DayView {
        .init(id: .init(rawValue: id), name: name, kind: kind, membership: membership, sortOrder: 0, createdAt: now, updatedAt: now)
    }

    private struct Fixture {
        let work: ConfiguredSourceScope
        let family: ConfiguredSourceScope
        let all: DayView
        let store: DayViewStore
        let projection: TrustedProjection
    }
}
