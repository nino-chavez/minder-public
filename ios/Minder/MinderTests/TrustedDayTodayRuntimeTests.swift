import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedDayTodayRuntimeTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func refusesToComposeWhenAnyRequiredFlagIsOff() {
        for disabled in ["sourceSnapshots", "sourceHealth", "dayViews", "trustedProjection"] {
            let runtime = TrustedDayTodayRuntime()
            var flags = enabledFlags()
            switch disabled {
            case "sourceSnapshots": flags.sourceSnapshotsEnabled = false
            case "sourceHealth": flags.sourceHealthEnabled = false
            case "dayViews": flags.dayViewsEnabled = false
            default: flags.trustedProjectionEnabled = false
            }
            runtime.replace(with: input(flags: flags))
            #expect(runtime.snapshot == nil)
        }
    }

    @Test func freshnessAuthorityFailsClosedWhenMissingIdentityMismatchedFutureOrExpired() {
        let runtime = TrustedDayTodayRuntime()
        let base = input()
        runtime.replace(with: replacing(base, freshness: nil))
        #expect(runtime.snapshot == nil)

        let invalidAuthorities: [TrustedDayTodayRuntime.FreshnessAuthority?] = [
            TrustedDayTodayRuntime.FreshnessAuthority(policyIdentity: " ", fetchedAt: day, validUntil: day.addingTimeInterval(60)),
            TrustedDayTodayRuntime.FreshnessAuthority(policyIdentity: "policy-v1", fetchedAt: day.addingTimeInterval(1), validUntil: day.addingTimeInterval(60)),
            TrustedDayTodayRuntime.FreshnessAuthority(policyIdentity: "policy-v1", fetchedAt: day.addingTimeInterval(120), validUntil: day.addingTimeInterval(180)),
            TrustedDayTodayRuntime.FreshnessAuthority(policyIdentity: "policy-v1", fetchedAt: day, validUntil: day.addingTimeInterval(1))
        ]

        for authority in invalidAuthorities {
            runtime.replace(with: replacing(base, freshness: authority))
            #expect(runtime.snapshot == nil)
        }
    }

    @Test func propagatesExactExpiryAndKeepsSelectedUnavailableScopePrivate() {
        let rawID = "private-eventkit-id"
        let deadline = day.addingTimeInterval(300)
        let runtime = TrustedDayTodayRuntime()
        runtime.replace(with: input(
            selectedCalendarIDs: [rawID],
            availableCalendars: [],
            unavailableCalendarIDs: [rawID],
            freshness: .init(policyIdentity: "receipt-v1", fetchedAt: day, validUntil: deadline)
        ))

        let snapshot = try! #require(runtime.snapshot)
        let status = try! #require(snapshot.trustedProjection.projection.sourceStatuses.first)
        #expect(snapshot.trustedProjection.projection.expiresAt == deadline)
        #expect(status.configuredScope.id.rawValue == "eventkit-calendar:\(rawID)")
        #expect(status.configuredScope.displayName == "Unavailable calendar")
        #expect(!status.configuredScope.displayName.contains(rawID))
        #expect(snapshot.trustedProjection.cards.isEmpty)
        #expect(status.permissionState == .unavailable)
    }

    @Test func selectionReceiptMismatchClearsTheExactPair() {
        let runtime = TrustedDayTodayRuntime()
        runtime.replace(with: input())
        #expect(runtime.snapshot != nil)

        runtime.replace(with: input(refreshSelectedIDs: []))

        #expect(runtime.snapshot == nil)
    }

    @Test func explicitReceiptLossClearsTheExactPair() {
        let runtime = TrustedDayTodayRuntime()
        runtime.replace(with: input())
        #expect(runtime.snapshot != nil)

        runtime.clearSnapshot()

        #expect(runtime.snapshot == nil)
        #expect(throws: TrustedDayTodayRuntime.SelectionError.missingSnapshot) {
            try runtime.selectDayView(DayViewStore.allSourcesViewID)
        }
    }

    @Test func advancingClockPastTheReceiptExpiryClearsTheHeldPair() {
        let runtime = TrustedDayTodayRuntime()
        runtime.replace(with: input())
        #expect(runtime.snapshot != nil)

        runtime.clearSnapshotIfExpired(now: day.addingTimeInterval(60))

        #expect(runtime.snapshot == nil)
        #expect(throws: TrustedDayTodayRuntime.SelectionError.missingSnapshot) {
            try runtime.selectDayView(DayViewStore.allSourcesViewID)
        }
    }

    @Test func duplicateAvailableCalendarMetadataFailsClosed() {
        let runtime = TrustedDayTodayRuntime()
        let work = choice("work")

        runtime.replace(with: input(availableCalendars: [work, work]))

        #expect(runtime.snapshot == nil)
    }

    @Test func mapsOwnedTasksAndUnscheduledActivitiesButBoundsScheduledActivitiesToSelectedDay() {
        let before = MinderActivity(title: "Task", scheduleKind: .task)
        let unscheduled = MinderActivity(title: "Unscheduled", scheduleKind: .unscheduled)
        let startOnly = MinderActivity(title: "Start only", scheduleKind: .timed, start: day.addingTimeInterval(3_600), end: nil)
        let allDay = MinderActivity(title: "All day", scheduleKind: .allDay, start: day.addingTimeInterval(3_600), end: day.addingTimeInterval(82_800))
        let otherDay = MinderActivity(title: "Tomorrow", scheduleKind: .timed, start: day.addingTimeInterval(90_000), end: day.addingTimeInterval(93_600))

        let records = TrustedDayTodayRuntime.ownedRecords(from: [before, unscheduled, startOnly, allDay, otherDay], on: day, calendar: calendar)

        #expect(Set(records.map { $0.item.title }) == ["Task", "Unscheduled", "Start only", "All day"])
        #expect(records.first(where: { $0.item.title == "Task" })?.kind == .minderTask)
        #expect(records.first(where: { $0.item.title == "Unscheduled" })?.kind == .minderActivity)
    }

    @Test func replacesStoreAndProjectionTogetherAfterAValidReceipt() {
        let runtime = TrustedDayTodayRuntime()
        runtime.replace(with: input(projectionID: UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!))
        let first = try! #require(runtime.snapshot)

        runtime.replace(with: input(projectionID: UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!))
        let second = try! #require(runtime.snapshot)

        #expect(second.dayViewStore.activeDayViewID == DayViewStore.allSourcesViewID)
        #expect(second.trustedProjection.projection.id == UUID(uuidString: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")!)
        #expect(first.trustedProjection.projection.id != second.trustedProjection.projection.id)
    }

    @Test func persistsDayViewBeforeReplacingTheHeldPairAndLeavesItOnSaveFailure() throws {
        let source = choice("work")
        let saved = DayView(id: .init(rawValue: UUID()), name: "Work", kind: .saved, membership: .exact([source.trustedDayConfiguredScope.id]), sortOrder: 1, createdAt: day, updatedAt: day)
        let storage = RuntimePreferenceStore()
        let preferences = DayViewPreferenceController(store: storage)
        try preferences.save(savedDayViews: [saved], activeSavedViewID: nil)
        let runtime = TrustedDayTodayRuntime(dayViewPreferences: preferences, clock: { self.day.addingTimeInterval(10) })
        runtime.replace(with: input(availableCalendars: [source]))
        #expect(runtime.snapshot?.dayViewStore.activeDayViewID == DayViewStore.allSourcesViewID)

        storage.shouldFail = true
        #expect(throws: Error.self) { try runtime.selectDayView(saved.id) }
        #expect(runtime.snapshot?.dayViewStore.activeDayViewID == DayViewStore.allSourcesViewID)

        #expect(throws: TrustedDayTodayRuntime.SelectionError.unsupportedDayView) {
            try runtime.selectDayView(.init(rawValue: UUID()))
        }

        storage.shouldFail = false
        try runtime.selectDayView(saved.id)
        #expect(runtime.snapshot?.dayViewStore.activeDayViewID == saved.id)
        #expect(runtime.snapshot?.trustedProjection.projection.dayViewID == saved.id)

        try runtime.selectDayView(DayViewStore.allSourcesViewID)
        #expect(preferences.state.activeSavedViewID == nil)
    }

    /// A Shortcut can be consumed on a cold launch, before the first current
    /// read composes a pair (PR #48 review).
    @Test func returnToAllSourcesWithoutAHeldPairOpensTheNextPairOnAllSources() throws {
        let source = choice("work")
        let saved = DayView(id: .init(rawValue: UUID()), name: "Work", kind: .saved, membership: .exact([source.trustedDayConfiguredScope.id]), sortOrder: 1, createdAt: day, updatedAt: day)

        // Control: without the call, the next pair restores the saved view.
        let controlPreferences = DayViewPreferenceController(store: RuntimePreferenceStore())
        try controlPreferences.save(savedDayViews: [saved], activeSavedViewID: saved.id)
        let control = TrustedDayTodayRuntime(dayViewPreferences: controlPreferences, clock: { self.day.addingTimeInterval(10) })
        control.replace(with: input(availableCalendars: [source]))
        #expect(control.snapshot?.dayViewStore.activeDayViewID == saved.id)

        let storage = RuntimePreferenceStore()
        let preferences = DayViewPreferenceController(store: storage)
        try preferences.save(savedDayViews: [saved], activeSavedViewID: saved.id)
        let runtime = TrustedDayTodayRuntime(dayViewPreferences: preferences, clock: { self.day.addingTimeInterval(10) })
        #expect(runtime.snapshot == nil)

        storage.shouldFail = true
        #expect(throws: Error.self) { try runtime.returnToAllSources() }
        #expect(preferences.state.activeSavedViewID == saved.id)

        storage.shouldFail = false
        try runtime.returnToAllSources()
        #expect(preferences.state.activeSavedViewID == nil)
        #expect(preferences.state.savedDayViews == [saved])

        runtime.replace(with: input(availableCalendars: [source]))
        #expect(runtime.snapshot?.dayViewStore.activeDayViewID == DayViewStore.allSourcesViewID)
    }

    @Test func expiredReceiptRefusesSelectionBeforePersistingTheView() throws {
        let source = choice("work")
        let saved = DayView(id: .init(rawValue: UUID()), name: "Work", kind: .saved, membership: .exact([source.trustedDayConfiguredScope.id]), sortOrder: 1, createdAt: day, updatedAt: day)
        let storage = RuntimePreferenceStore()
        let preferences = DayViewPreferenceController(store: storage)
        try preferences.save(savedDayViews: [saved], activeSavedViewID: nil)
        let runtime = TrustedDayTodayRuntime(dayViewPreferences: preferences, clock: { self.day.addingTimeInterval(61) })
        runtime.replace(with: input(availableCalendars: [source]))
        let before = runtime.snapshot?.dayViewStore.activeDayViewID

        #expect(throws: TrustedDayTodayRuntime.SelectionError.expiredOrStaleReceipt) {
            try runtime.selectDayView(saved.id)
        }
        #expect(runtime.snapshot?.dayViewStore.activeDayViewID == before)
        #expect(preferences.state.activeSavedViewID == nil)
    }

    private func input(
        selectedCalendarIDs: [String] = ["work"],
        refreshSelectedIDs: Set<String>? = nil,
        availableCalendars: [CalendarChoice]? = nil,
        unavailableCalendarIDs: Set<String> = [],
        flags: TrustedDayFeatureFlags? = nil,
        freshness: TrustedDayTodayRuntime.FreshnessAuthority? = .init(
            policyIdentity: "receipt-v1",
            fetchedAt: Date(timeIntervalSince1970: 1_800_000_000),
            validUntil: Date(timeIntervalSince1970: 1_800_000_060)
        ),
        projectionID: UUID = UUID()
    ) -> TrustedDayTodayRuntime.Input {
        let available = availableCalendars ?? [choice("work")]
        return .init(
            calendarRefresh: .init(fetchedAt: day, eventStoreIdentifier: "receipt", queriedInterval: calendar.dateInterval(of: .day, for: day)!, selectedCalendarIDs: refreshSelectedIDs ?? Set(selectedCalendarIDs), rawEventSnapshots: [], occurrences: [], unavailableCalendarIDs: unavailableCalendarIDs),
            calendarAccess: .fullAccess,
            selectedCalendarIDs: selectedCalendarIDs,
            availableCalendars: available,
            attentionRoles: [:],
            resolvedCalendarPresentationOccurrences: [],
            minderActivities: [],
            relationships: [],
            readinessPlans: [],
            selectedDay: day,
            now: day.addingTimeInterval(10),
            calendar: calendar,
            flags: flags ?? enabledFlags(),
            freshness: freshness,
            projectionID: projectionID
        )
    }

    private func replacing(
        _ input: TrustedDayTodayRuntime.Input,
        freshness: TrustedDayTodayRuntime.FreshnessAuthority?
    ) -> TrustedDayTodayRuntime.Input {
        .init(calendarRefresh: input.calendarRefresh, calendarAccess: input.calendarAccess, selectedCalendarIDs: input.selectedCalendarIDs, availableCalendars: input.availableCalendars, attentionRoles: input.attentionRoles, resolvedCalendarPresentationOccurrences: input.resolvedCalendarPresentationOccurrences, minderActivities: input.minderActivities, relationships: input.relationships, readinessPlans: input.readinessPlans, selectedDay: input.selectedDay, now: input.now, calendar: input.calendar, flags: input.flags, freshness: freshness, projectionID: input.projectionID)
    }

    private func enabledFlags() -> TrustedDayFeatureFlags {
        .init(sourceSnapshotsEnabled: true, sourceHealthEnabled: true, dayViewsEnabled: true, trustedProjectionEnabled: true)
    }

    private func choice(_ id: String) -> CalendarChoice {
        .init(id: id, title: id.capitalized, sourceID: "icloud", sourceTitle: "iCloud")
    }
}

@MainActor
private final class RuntimePreferenceStore: DayViewPreferenceStoring {
    var state = DayViewPreferenceState()
    var shouldFail = false

    func load() throws -> DayViewPreferenceState { state }
    func save(_ state: DayViewPreferenceState) throws {
        if shouldFail { throw RuntimePreferenceStoreError.saveFailed }
        self.state = state
    }
}

private enum RuntimePreferenceStoreError: Error { case saveFailed }
