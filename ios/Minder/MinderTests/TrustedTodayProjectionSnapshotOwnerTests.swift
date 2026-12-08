import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedTodayProjectionSnapshotOwnerTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func ownsOneCurrentImmutableCalendarProjection() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let result = project(adapters: [adapter(work, state: .current([event]))], raw: [event])

        #expect(result.cards.map { $0.primary.title } == ["Planning"])
        #expect(result.projection.viewCompleteness == .current)
        #expect(result.projection.safetyCoverage == .complete)
    }

    @Test func preservesRemovedScopeAsAnExplicitSourceStatus() {
        let work = choice("work")
        let family = choice("family")
        let event = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([event])), adapter(family, state: .removed)],
            raw: [event]
        )

        let familyStatus = result.projection.sourceStatuses.first { $0.configuredScope == family.trustedDayConfiguredScope }
        #expect(familyStatus?.refreshState == .removed)
        #expect(familyStatus?.issueReason == .removed)
        #expect(result.projection.safetyCoverage == .limited)
    }

    @Test func selectsOnlyTheRequestedDayFromOneCompleteCalendarRefresh() {
        let work = choice("work")
        let today = snapshot(calendar: work, title: "Today")
        let tomorrow = snapshot(calendar: work, title: "Tomorrow", start: day.addingTimeInterval(86_400 + 3_600))
        let result = project(
            adapters: [adapter(work, state: .current([today, tomorrow]))],
            raw: [today, tomorrow]
        )

        #expect(result.cards.map { $0.primary.title } == ["Today"])
        #expect(result.projection.safetyCoverage == .complete)
    }

    @Test func failsClosedWhenCurrentAdapterEvidenceDoesNotMatchRawRead() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let other = snapshot(calendar: work, title: "Changed")
        let result = project(adapters: [adapter(work, state: .current([event]))], raw: [other])

        #expect(result.cards.isEmpty)
        #expect(result.projection.safetyCoverage == .limited)
    }

    @Test func missingResolvedCalendarPresentationKeepsCurrentCalendarRowsOutOfTrustedProjection() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([event]))],
            raw: [event],
            includesResolvedPresentation: false
        )

        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
    }

    @Test func acceptsExactSelectedDayIntervalBoundaries() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let dayInterval = calendar.dateInterval(of: .day, for: day)!
        let result = project(
            adapters: [adapter(work, state: .current([event]))],
            raw: [event],
            queriedInterval: dayInterval
        )

        #expect(result.cards.map { $0.primary.title } == ["Planning"])
        #expect(result.projection.viewCompleteness == .current)
        #expect(result.projection.safetyCoverage == .complete)
    }

    @Test func leftTruncatedRefreshIsAuthorizedIncompleteWithRecovery() {
        let dayInterval = calendar.dateInterval(of: .day, for: day)!
        let result = partialCoverageResult(
            .init(start: dayInterval.start.addingTimeInterval(1), end: dayInterval.end)
        )

        assertKnownIncomplete(result)
    }

    @Test func rightTruncatedRefreshIsAuthorizedIncompleteWithRecovery() {
        let dayInterval = calendar.dateInterval(of: .day, for: day)!
        let result = partialCoverageResult(
            .init(start: dayInterval.start, end: dayInterval.end.addingTimeInterval(-1))
        )

        assertKnownIncomplete(result)
    }

    @Test func refreshUnavailableScopeOverridesAContradictoryCurrentAdapter() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([event]))],
            raw: [event],
            unavailableCalendarIDs: [work.id]
        )

        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
        #expect(result.projection.sourceStatuses.first?.permissionState == .unavailable)
        #expect(result.projection.sourceStatuses.first?.refreshState == .failed)
        #expect(result.projection.sourceStatuses.first?.issueReason == .unavailable)
    }

    @Test func acceptsExactSelectionReceiptRegardlessOfAdapterOrder() {
        let work = choice("work")
        let family = choice("family")
        let workEvent = snapshot(calendar: work, title: "Planning")
        let familyEvent = snapshot(calendar: family, title: "Pickup")
        let result = project(
            adapters: [adapter(family, state: .current([familyEvent])), adapter(work, state: .current([workEvent]))],
            raw: [workEvent, familyEvent],
            selectedCalendarIDs: [work.id, family.id]
        )

        #expect(Set(result.cards.map { $0.primary.title }) == ["Planning", "Pickup"])
        #expect(result.projection.safetyCoverage == .complete)
    }

    @Test func rejectsAnOldSelectionReceiptAfterConfiguredCalendarsChange() {
        let old = choice("old")
        let current = choice("current")
        let oldEvent = snapshot(calendar: old, title: "Old commitment")
        let result = project(
            adapters: [adapter(current, state: .current([]))],
            raw: [oldEvent],
            selectedCalendarIDs: [old.id]
        )

        assertSelectionReceiptMismatch(result, scope: current)
    }

    @Test func rejectsSelectionReceiptMissingAConfiguredCalendar() {
        let work = choice("work")
        let family = choice("family")
        let workEvent = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([workEvent])), adapter(family, state: .current([]))],
            raw: [workEvent],
            selectedCalendarIDs: [work.id]
        )

        assertSelectionReceiptMismatch(result, scope: work)
        assertSelectionReceiptMismatch(result, scope: family)
    }

    @Test func rejectsSelectionReceiptWithAnExtraCalendar() {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([event]))],
            raw: [event],
            selectedCalendarIDs: [work.id, "extra"]
        )

        assertSelectionReceiptMismatch(result, scope: work)
    }

    @Test func rejectsAnEmptySelectionReceiptForAConfiguredCalendar() {
        let work = choice("work")
        let result = project(
            adapters: [adapter(work, state: .current([]))],
            raw: [],
            selectedCalendarIDs: []
        )

        assertSelectionReceiptMismatch(result, scope: work)
    }

    @Test func unavailableScopeWinsWhenSelectionReceiptDoesNotMatch() {
        let work = choice("work")
        let family = choice("family")
        let workEvent = snapshot(calendar: work, title: "Planning")
        let result = project(
            adapters: [adapter(work, state: .current([workEvent])), adapter(family, state: .current([]))],
            raw: [workEvent],
            selectedCalendarIDs: [work.id],
            unavailableCalendarIDs: [family.id]
        )

        assertSelectionReceiptMismatch(result, scope: work)
        let familyStatus = result.projection.sourceStatuses.first { $0.configuredScope == family.trustedDayConfiguredScope }
        #expect(familyStatus?.permissionState == .unavailable)
        #expect(familyStatus?.refreshState == .failed)
        #expect(familyStatus?.issueReason == .unavailable)
    }

    private func project(
        adapters: [CalendarSourceAdapter],
        raw: [CalendarEventSnapshot],
        queriedInterval: DateInterval? = nil,
        selectedCalendarIDs: Set<String>? = nil,
        unavailableCalendarIDs: Set<String> = [],
        includesResolvedPresentation: Bool = true
    ) -> TrustedTodayProjector.Result {
        let sources = adapters.map(\.configuredScope)
        let all = DayView(
            id: .init(rawValue: UUID()),
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
        return TrustedTodayProjectionSnapshotOwner.replaceProjection(with: .init(
            dayViewStore: .init(configuredSources: sources, dayViews: [all]),
            calendarRefresh: .init(
                fetchedAt: day,
                eventStoreIdentifier: "test-store",
                queriedInterval: queriedInterval ?? calendar.dateInterval(of: .day, for: day)!,
                selectedCalendarIDs: selectedCalendarIDs ?? Set(adapters.map { $0.calendar.id }),
                rawEventSnapshots: raw,
                occurrences: raw.map(CalendarOccurrenceMapper.occurrence),
                unavailableCalendarIDs: unavailableCalendarIDs
            ),
            calendarAdapters: adapters,
            attentionRoles: [:],
            resolvedCalendarPresentationOccurrences: includesResolvedPresentation ? raw.map { event in
                .init(occurrence: CalendarOccurrenceMapper.occurrence(from: event))
            } : nil,
            ownedRecords: [],
            relationships: [],
            readinessPlans: [],
            projectionID: UUID(),
            day: day,
            now: day.addingTimeInterval(3_600),
            calendar: calendar
        ))
    }

    private func partialCoverageResult(_ interval: DateInterval) -> TrustedTodayProjector.Result {
        let work = choice("work")
        let event = snapshot(calendar: work, title: "Planning")
        return project(
            adapters: [adapter(work, state: .current([event]))],
            raw: [event],
            queriedInterval: interval
        )
    }

    private func assertKnownIncomplete(_ result: TrustedTodayProjector.Result) {
        let status = result.projection.sourceStatuses.first
        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
        #expect(status?.permissionState == .authorized)
        #expect(status?.refreshState == .refreshing)
        #expect(status?.completeness == .partial)
        #expect(status?.recoveryRoute.kind == .viewSource)
        #expect(status?.recoveryRoute.opaqueRouteID != nil)
    }

    private func assertSelectionReceiptMismatch(
        _ result: TrustedTodayProjector.Result,
        scope: CalendarChoice
    ) {
        let status = result.projection.sourceStatuses.first { $0.configuredScope == scope.trustedDayConfiguredScope }
        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
        #expect(status?.permissionState == .authorized)
        #expect(status?.refreshState == .refreshing)
        #expect(status?.completeness == .partial)
        #expect(status?.recoveryRoute.kind == .viewSource)
    }

    private func choice(_ id: String) -> CalendarChoice {
        .init(id: id, title: id.capitalized, sourceID: "icloud", sourceTitle: "iCloud")
    }

    private func adapter(_ choice: CalendarChoice, state: CalendarSourceReadState) -> CalendarSourceAdapter {
        .init(calendar: choice, permissionState: .authorized, readState: state, lastSuccessfulObservationAt: day)
    }

    private func snapshot(
        calendar choice: CalendarChoice,
        title: String,
        start: Date? = nil
    ) -> CalendarEventSnapshot {
        let start = start ?? day.addingTimeInterval(3_600)
        return .init(
            calendarIdentifier: choice.id,
            calendarTitle: choice.title,
            calendarItemIdentifier: title,
            title: title,
            start: start,
            end: start.addingTimeInterval(3_600),
            originalOccurrenceStart: nil,
            location: nil,
            isAllDay: false,
            isCanceled: false
        )
    }
}
