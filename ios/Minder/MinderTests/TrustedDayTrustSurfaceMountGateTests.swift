import XCTest
@testable import Minder

@MainActor
final class TrustedDayTrustSurfaceMountGateTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testEveryRequiredFlagOffRendersNothingNew() {
        let fixture = makeFixture()
        let requiredFlags: [(String, WritableKeyPath<TrustedDayFeatureFlags, Bool>)] = [
            ("sourceSnapshotsEnabled", \.sourceSnapshotsEnabled),
            ("sourceHealthEnabled", \.sourceHealthEnabled),
            ("dayViewsEnabled", \.dayViewsEnabled),
            ("trustedProjectionEnabled", \.trustedProjectionEnabled)
        ]

        for (name, flag) in requiredFlags {
            var flags = enabledFlags()
            flags[keyPath: flag] = false

            XCTAssertNil(makePresentation(flags: flags, fixture: fixture), "Expected \(name) to suppress the mount")
        }
    }

    func testAllRequiredFlagsOnDerivesTrustedCurrentPresentation() {
        let fixture = makeFixture()

        let presentation = makePresentation(flags: enabledFlags(), fixture: fixture)

        XCTAssertEqual(presentation?.authority, .trusted)
        XCTAssertEqual(presentation?.heading, "Sources for Work")
        XCTAssertEqual(presentation?.projection, fixture.projection)
    }

    func testAllRequiredFlagsOnAllowsAValidPartialStatusAndRejectsMismatchedPairs() {
        let fixture = makeFixture()
        let partial = TrustedDayTrustSurfaceMountGate.presentation(
            flags: enabledFlags(),
            projection: fixture.partialProjection,
            dayViewStore: fixture.store,
            now: now
        )
        let mismatch = TrustedDayTrustSurfaceMountGate.presentation(
            flags: enabledFlags(),
            projection: fixture.projection,
            dayViewStore: fixture.storeWithDifferentActiveView,
            now: now
        )

        XCTAssertEqual(partial?.authority, .trusted)
        XCTAssertEqual(partial?.sourceStatus?.kind, .partial)
        XCTAssertFalse(partial?.summary.contains("view complete") ?? true)
        XCTAssertEqual(mismatch?.authority, .unavailable)
        XCTAssertEqual(mismatch?.heading, "Source status unavailable")
        XCTAssertFalse(mismatch?.summary.contains("Sources current") ?? true)
    }

    private func makePresentation(
        flags: TrustedDayFeatureFlags,
        fixture: Fixture
    ) -> TrustedDayTrustStatusPresentation? {
        TrustedDayTrustSurfaceMountGate.presentation(
            flags: flags,
            projection: fixture.projection,
            dayViewStore: fixture.store,
            now: now
        )
    }

    private func enabledFlags() -> TrustedDayFeatureFlags {
        .init(
            sourceSnapshotsEnabled: true,
            sourceHealthEnabled: true,
            dayViewsEnabled: true,
            trustedProjectionEnabled: true
        )
    }

    private func makeFixture() -> Fixture {
        let work = ConfiguredSourceScope(
            id: .init(rawValue: "work"),
            adapterKind: .calendar,
            exactSourceIdentity: .init(rawValue: "calendar-work"),
            displayName: "Work"
        )
        let family = ConfiguredSourceScope(
            id: .init(rawValue: "family"),
            adapterKind: .calendar,
            exactSourceIdentity: .init(rawValue: "calendar-family"),
            displayName: "Family"
        )
        let all = DayView(
            id: .init(rawValue: UUID()),
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: now,
            updatedAt: now
        )
        let workView = DayView(
            id: .init(rawValue: UUID()),
            name: "Work",
            kind: .saved,
            membership: .exact([work.id]),
            sortOrder: 1,
            createdAt: now,
            updatedAt: now
        )
        let store = DayViewStore(
            configuredSources: [work, family],
            dayViews: [all, workView],
            activeDayViewID: workView.id
        )
        let projection = TrustedProjection(
            id: UUID(),
            dayViewID: workView.id,
            includedSnapshotIDs: [],
            sourceStatuses: [currentStatus(for: work), currentStatus(for: family)],
            relationshipIDs: [],
            visibleEvidenceIDs: [],
            excludedSourceCount: 1,
            affectedItemCount: .init(state: .known, value: 0),
            crossViewConflictDisclosures: [],
            unresolvedRelationshipIDs: [],
            viewCompleteness: .current,
            safetyCoverage: .complete,
            generatedAt: now,
            expiresAt: nil
        )
        let partialProjection = TrustedProjection(
            id: UUID(),
            dayViewID: workView.id,
            includedSnapshotIDs: [],
            sourceStatuses: [
                .init(
                    configuredScope: work,
                    permissionState: .authorized,
                    refreshState: .failed,
                    completeness: .unavailable,
                    lastSuccessfulObservationAt: now,
                    retainedEvidencePolicy: .doNotDisplay,
                    issueReason: .refreshFailed,
                    recoveryRoute: .action(kind: .retryRefresh, opaqueRouteID: "work-refresh")
                ),
                currentStatus(for: family)
            ],
            relationshipIDs: [],
            visibleEvidenceIDs: [],
            excludedSourceCount: 1,
            affectedItemCount: .init(state: .known, value: 0),
            crossViewConflictDisclosures: [],
            unresolvedRelationshipIDs: [],
            viewCompleteness: .partial,
            safetyCoverage: .limited,
            generatedAt: now,
            expiresAt: nil
        )
        let storeWithDifferentActiveView = DayViewStore(
            configuredSources: [work, family],
            dayViews: [all, workView],
            activeDayViewID: all.id
        )
        return .init(
            store: store,
            storeWithDifferentActiveView: storeWithDifferentActiveView,
            projection: projection,
            partialProjection: partialProjection
        )
    }

    private func currentStatus(for source: ConfiguredSourceScope) -> ProjectedSourceStatus {
        .init(
            configuredScope: source,
            permissionState: .authorized,
            refreshState: .current,
            completeness: .complete,
            lastSuccessfulObservationAt: now,
            retainedEvidencePolicy: .doNotDisplay,
            issueReason: nil,
            recoveryRoute: .none
        )
    }

    private struct Fixture {
        let store: DayViewStore
        let storeWithDifferentActiveView: DayViewStore
        let projection: TrustedProjection
        let partialProjection: TrustedProjection
    }
}
