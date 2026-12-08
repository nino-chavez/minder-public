#if DEBUG
import Foundation

/// Immutable DEBUG fixtures for later UI proof. Construction is pure: it reads
/// no system source, does not persist, and does not interpret launch arguments.
enum TrustedDayUIScenarios {
    enum Scenario: String, CaseIterable {
        case currentAllSources
        case currentSavedView
        case refreshingIncluded
        case excludedPrivateSourceLimited
        case danglingSavedViewPartial
        case crossViewExactConflict
    }

    struct Expected {
        enum RecoveryRoute: Equatable {
            case absent
            case opaque(kind: SourceRecoveryRouteKind, opaqueRouteID: String)
        }

        let compactStatusTitle: String
        let compactMustNotContain: [String]
        let recoveryRoute: RecoveryRoute
        let inspectionSourceLabels: [String]
        let conflictRoute: RecoveryRoute
        let conflictDetail: String?

        init(
            compactStatusTitle: String,
            compactMustNotContain: [String],
            recoveryRoute: RecoveryRoute,
            inspectionSourceLabels: [String],
            conflictRoute: RecoveryRoute = .absent,
            conflictDetail: String? = nil
        ) {
            self.compactStatusTitle = compactStatusTitle
            self.compactMustNotContain = compactMustNotContain
            self.recoveryRoute = recoveryRoute
            self.inspectionSourceLabels = inspectionSourceLabels
            self.conflictRoute = conflictRoute
            self.conflictDetail = conflictDetail
        }
    }

    struct Bundle {
        let result: TrustedTodayProjector.Result
        let dayViewStore: DayViewStore
        let expected: Expected
    }

    private enum IDs {
        static let allView = uuid("10000000-0000-0000-0000-000000000001")
        static let savedView = uuid("10000000-0000-0000-0000-000000000002")
        static let danglingView = uuid("10000000-0000-0000-0000-000000000003")
        static let workSnapshot = uuid("10000000-0000-0000-0000-000000000011")
        static let privateSnapshot = uuid("10000000-0000-0000-0000-000000000012")
        static let workEvidence = uuid("10000000-0000-0000-0000-000000000021")
        static let privateEvidence = uuid("10000000-0000-0000-0000-000000000022")
        static let allProjection = uuid("10000000-0000-0000-0000-000000000031")
        static let savedProjection = uuid("10000000-0000-0000-0000-000000000032")
        static let refreshingProjection = uuid("10000000-0000-0000-0000-000000000033")
        static let limitedProjection = uuid("10000000-0000-0000-0000-000000000034")
        static let danglingProjection = uuid("10000000-0000-0000-0000-000000000035")
        static let crossViewConflictProjection = uuid("10000000-0000-0000-0000-000000000036")
        static let crossViewConflict = uuid("10000000-0000-0000-0000-000000000041")

        private static func uuid(_ value: String) -> UUID { UUID(uuidString: value)! }
    }

    static func make(
        _ scenario: Scenario,
        day: Date,
        now: Date,
        calendar: Calendar
    ) -> Bundle {
        let start = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: day)!
        let work = source(id: "ui-scenario-work", name: "Work calendar")
        let privateSource = source(id: "ui-scenario-private", name: "Private family calendar")
        let all = view(id: IDs.allView, name: "All sources", kind: .builtInAllSources, membership: .allConfigured, now: now)
        let saved = view(id: IDs.savedView, name: "Work", kind: .saved, membership: .exact([work.id]), now: now)
        let danglingID = ConfiguredSourceScopeID(rawValue: "ui-scenario-removed-source")
        let dangling = view(id: IDs.danglingView, name: "Work and removed", kind: .saved, membership: .exact([work.id, danglingID]), now: now)
        let route = SourceRecoveryRoute.action(kind: .retryRefresh, opaqueRouteID: "ui-scenario-work-refresh")

        switch scenario {
        case .currentAllSources:
            return makeBundle(
                sources: [work, privateSource], activeView: all, views: [all, saved], projectionID: IDs.allProjection,
                inputs: [currentInput(work, snapshotID: IDs.workSnapshot, evidenceID: IDs.workEvidence, start: start, now: now), currentInput(privateSource, snapshotID: IDs.privateSnapshot, evidenceID: IDs.privateEvidence, start: start.addingTimeInterval(3_600), now: now)],
                expected: .init(compactStatusTitle: "Sources current", compactMustNotContain: [], recoveryRoute: .absent, inspectionSourceLabels: ["Private family calendar", "Work calendar"]),
                now: now
            )
        case .currentSavedView:
            return makeBundle(
                sources: [work, privateSource], activeView: saved, views: [all, saved], projectionID: IDs.savedProjection,
                inputs: [currentInput(work, snapshotID: IDs.workSnapshot, evidenceID: IDs.workEvidence, start: start, now: now), currentInput(privateSource, snapshotID: IDs.privateSnapshot, evidenceID: IDs.privateEvidence, start: start.addingTimeInterval(3_600), now: now)],
                expected: .init(compactStatusTitle: "Sources current", compactMustNotContain: ["Private family calendar"], recoveryRoute: .absent, inspectionSourceLabels: ["Private family calendar", "Work calendar"]),
                now: now
            )
        case .refreshingIncluded:
            return makeBundle(
                sources: [work, privateSource], activeView: saved, views: [all, saved], projectionID: IDs.refreshingProjection,
                inputs: [degradedInput(work, snapshotID: IDs.workSnapshot, permission: .authorized, refresh: .refreshing, completeness: .partial, issue: nil, route: route, now: now), currentInput(privateSource, snapshotID: IDs.privateSnapshot, evidenceID: IDs.privateEvidence, start: start, now: now)],
                expected: .init(compactStatusTitle: "Refreshing Work calendar…", compactMustNotContain: ["Private family calendar", "Sources current"], recoveryRoute: .opaque(kind: .retryRefresh, opaqueRouteID: "ui-scenario-work-refresh"), inspectionSourceLabels: ["Private family calendar", "Work calendar"]),
                now: now
            )
        case .excludedPrivateSourceLimited:
            return makeBundle(
                sources: [work, privateSource], activeView: saved, views: [all, saved], projectionID: IDs.limitedProjection,
                inputs: [currentInput(work, snapshotID: IDs.workSnapshot, evidenceID: IDs.workEvidence, start: start, now: now), degradedInput(privateSource, snapshotID: IDs.privateSnapshot, permission: .denied, refresh: .failed, completeness: .unavailable, issue: .permissionDenied, route: .action(kind: .openSettings, opaqueRouteID: "ui-scenario-private-settings"), now: now)],
                expected: .init(compactStatusTitle: "Conflict check limited — another configured source", compactMustNotContain: ["Private family calendar", "Sources current"], recoveryRoute: .absent, inspectionSourceLabels: ["Private family calendar", "Work calendar"]),
                now: now
            )
        case .danglingSavedViewPartial:
            return makeBundle(
                sources: [work, privateSource], activeView: dangling, views: [all, dangling], projectionID: IDs.danglingProjection,
                inputs: [currentInput(work, snapshotID: IDs.workSnapshot, evidenceID: IDs.workEvidence, start: start, now: now), degradedInput(privateSource, snapshotID: IDs.privateSnapshot, permission: .unavailable, refresh: .failed, completeness: .unavailable, issue: .unavailable, route: .action(kind: .retryRefresh, opaqueRouteID: "ui-scenario-private-unavailable"), now: now)],
                expected: .init(compactStatusTitle: "Source status unavailable", compactMustNotContain: ["Private family calendar", "Sources current"], recoveryRoute: .absent, inspectionSourceLabels: ["Private family calendar", "Work calendar"]),
                now: now
            )
        case .crossViewExactConflict:
            let workInput = currentInput(work, snapshotID: IDs.workSnapshot, evidenceID: IDs.workEvidence, start: start, now: now)
            let conflict = PrivacySafeConflictDisclosure(
                id: IDs.crossViewConflict,
                visibleTarget: .init(kind: .calendarEvent, opaqueID: workInput.records[0].item.id),
                allowedSourceLabel: nil,
                allowedOverlapWindow: nil,
                reason: .overlappingTime,
                freshness: .current,
                reviewRoute: .action(kind: .openExactReview, opaqueRouteID: "ui-scenario-visible-work-conflict-review")
            )
            return makeBundle(
                sources: [work, privateSource], activeView: saved, views: [all, saved], projectionID: IDs.crossViewConflictProjection,
                inputs: [workInput, currentSourceWithoutRecords(privateSource, snapshotID: IDs.privateSnapshot, now: now)],
                conflicts: [conflict],
                expected: .init(
                    compactStatusTitle: "Sources current",
                    compactMustNotContain: ["Private family calendar", "Private person", "Private address"],
                    recoveryRoute: .absent,
                    inspectionSourceLabels: ["Private family calendar", "Work calendar"],
                    conflictRoute: .opaque(kind: .openExactReview, opaqueRouteID: "ui-scenario-visible-work-conflict-review"),
                    conflictDetail: "Another configured source may overlap this time."
                ),
                now: now
            )
        }
    }

    private static func makeBundle(sources: [ConfiguredSourceScope], activeView: DayView, views: [DayView], projectionID: UUID, inputs: [TrustedTodayProjector.SourceInput], conflicts: [PrivacySafeConflictDisclosure] = [], expected: Expected, now: Date) -> Bundle {
        let store = DayViewStore(configuredSources: sources, dayViews: views, activeDayViewID: activeView.id)
        let projected = TrustedTodayProjector.project(.init(configuredSources: sources, activeDayView: activeView, temporaryFilters: .init(), sourceInputs: inputs, ownedRecords: [], relationships: [], readinessPlans: [], projectionID: projectionID, now: now))
        let projection = TrustedProjection(
            id: projected.projection.id,
            dayViewID: projected.projection.dayViewID,
            includedSnapshotIDs: projected.projection.includedSnapshotIDs,
            sourceStatuses: projected.projection.sourceStatuses,
            relationshipIDs: projected.projection.relationshipIDs,
            visibleEvidenceIDs: projected.projection.visibleEvidenceIDs,
            excludedSourceCount: projected.projection.excludedSourceCount,
            affectedItemCount: projected.projection.affectedItemCount,
            crossViewConflictDisclosures: conflicts,
            unresolvedRelationshipIDs: projected.projection.unresolvedRelationshipIDs,
            viewCompleteness: projected.projection.viewCompleteness,
            safetyCoverage: projected.projection.safetyCoverage,
            generatedAt: projected.projection.generatedAt,
            expiresAt: projected.projection.expiresAt,
            contractVersion: projected.projection.contractVersion
        )
        let result = TrustedTodayProjector.Result(cards: projected.cards, projection: projection, readinessPlans: projected.readinessPlans)
        return .init(result: result, dayViewStore: store, expected: expected)
    }

    private static func source(id: String, name: String) -> ConfiguredSourceScope { .init(id: .init(rawValue: id), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: id), displayName: name) }

    private static func view(id: UUID, name: String, kind: DayViewKind, membership: DayViewMembership, now: Date) -> DayView { .init(id: .init(rawValue: id), name: name, kind: kind, membership: membership, sortOrder: 0, createdAt: now, updatedAt: now) }

    private static func currentInput(_ source: ConfiguredSourceScope, snapshotID: UUID, evidenceID: UUID, start: Date, now: Date) -> TrustedTodayProjector.SourceInput {
        let activity = ActivityOccurrence(id: .init(calendarIdentifier: source.id.rawValue, sourceEventIdentifier: "ui-scenario-\(source.id.rawValue)", occurrenceStart: start), childName: "Scenario", emoji: "•", color: .berry, title: "Scenario commitment", start: start, end: start.addingTimeInterval(3_600), locationName: nil, locationAddress: nil, packingItems: [], notes: [], sourceCalendarTitle: source.displayName, sourceAttentionRole: .myDay, isAllDay: false)
        let record = TrustedTodayProjector.Record(item: .calendar(activity), evidenceID: .init(rawValue: evidenceID), configuredSourceScopeID: source.id, kind: .calendarEvent)
        let evidence = SourceEvidence(id: .init(rawValue: evidenceID), configuredSourceScopeID: source.id, exactSourceIdentity: source.exactSourceIdentity, occurrenceIdentity: .init(rawValue: activity.id.occurrenceKey), recordKind: .calendarEvent, fieldEvidence: [], observedAt: now, sourceVersion: "ui-scenario-v1")
        return .init(snapshot: .init(id: snapshotID, adapterKind: .calendar, configuredScope: source, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "ui-scenario-v1", evidenceIDs: [evidence.id]), evidence: [evidence], records: [record])
    }

    /// The excluded source is current but contributes no raw record. The
    /// rendered conflict is limited to the disclosure contract.
    private static func currentSourceWithoutRecords(_ source: ConfiguredSourceScope, snapshotID: UUID, now: Date) -> TrustedTodayProjector.SourceInput {
        .init(snapshot: .init(id: snapshotID, adapterKind: .calendar, configuredScope: source, permissionState: .authorized, refreshState: .current, completeness: .complete, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: nil, recoveryRoute: .none, sourceVersion: "ui-scenario-v1", evidenceIDs: []), evidence: [], records: [])
    }

    private static func degradedInput(_ source: ConfiguredSourceScope, snapshotID: UUID, permission: SourcePermissionState, refresh: SourceRefreshState, completeness: SourceCompleteness, issue: SourceIssueReason?, route: SourceRecoveryRoute, now: Date) -> TrustedTodayProjector.SourceInput {
        .init(snapshot: .init(id: snapshotID, adapterKind: .calendar, configuredScope: source, permissionState: permission, refreshState: refresh, completeness: completeness, observedAt: now, lastSuccessfulObservationAt: now, retainedEvidencePolicy: .doNotDisplay, issueReason: issue, recoveryRoute: route, sourceVersion: "ui-scenario-v1", evidenceIDs: []), evidence: [], records: [])
    }
}
#endif
