import Foundation
import Observation

/// Holds the one exact Day-view store and Trusted Today result that a later
/// surface consumes together. This runtime accepts completed read receipts only;
/// it never owns an EventKit reader, provider, or source mutation.
@MainActor
@Observable
final class TrustedDayTodayRuntime {
    enum SelectionError: Error, Equatable {
        case missingSnapshot
        case unsupportedDayView
        case expiredOrStaleReceipt
        case recompositionFailed
    }

    /// This capability can only be minted in this file after authority checks.
    struct ValidatedFreshness {
        let validUntil: Date
        fileprivate init(_ authority: FreshnessAuthority) { validUntil = authority.validUntil }
    }
    struct FreshnessAuthority: Equatable {
        /// A nonempty, versioned policy identifier supplied by the caller.
        let policyIdentity: String
        /// The exact observation timestamp of the completed refresh this grants.
        let fetchedAt: Date
        /// The caller-authorized deadline. No duration is implied by this type.
        let validUntil: Date

        init(policyIdentity: String, fetchedAt: Date, validUntil: Date) {
            self.policyIdentity = policyIdentity
            self.fetchedAt = fetchedAt
            self.validUntil = validUntil
        }

        func permits(refresh: CalendarRefresh, now: Date) -> Bool {
            !policyIdentity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && fetchedAt == refresh.fetchedAt
                && fetchedAt <= now
                && validUntil > fetchedAt
                && validUntil > now
        }
    }

    struct Input {
        let calendarRefresh: CalendarRefresh
        let calendarAccess: CalendarAccessState
        /// Ordered so duplicate current selections can fail closed before they
        /// become a Set. Every selected identifier becomes one configured scope.
        let selectedCalendarIDs: [String]
        let availableCalendars: [CalendarChoice]
        /// User-selected read-only reminder/provider scopes. They are present
        /// in source status even when no current sealed receipt is available.
        let taskSourceScopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope]
        /// Debug fixtures only. Production consumes the sealed local authority.
        let taskSourceSnapshots: [TrustedTaskSourceProjectionAdapter.VerifiedSnapshot]
        let attentionRoles: [String: CalendarAttentionRole]
        /// Exact existing-Today Calendar rows with only caller-resolved local
        /// appearance and reviewed-destination overlays. `nil` keeps Calendar
        /// Today legacy rather than remapping raw source facts.
        let resolvedCalendarPresentationOccurrences: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]?
        let minderActivities: [MinderActivity]
        let relationships: [TrustedTodayProjector.RelationshipInput]
        let readinessPlans: [TravelReadinessPlan]
        let selectedDay: Date
        let now: Date
        let calendar: Calendar
        let flags: TrustedDayFeatureFlags
        /// Required explicitly by callers. `nil` means no authority and fails closed.
        let freshness: FreshnessAuthority?
        /// Complete, source-owner supplied offline authority. A non-nil value
        /// makes checkpoint persistence part of publishing this snapshot.
        let offlinePublication: TrustedTodayOfflinePublication?
        let projectionID: UUID

        init(
            calendarRefresh: CalendarRefresh,
            calendarAccess: CalendarAccessState,
            selectedCalendarIDs: [String],
            availableCalendars: [CalendarChoice],
            taskSourceScopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope]? = nil,
            taskSourceSnapshots: [TrustedTaskSourceProjectionAdapter.VerifiedSnapshot] = [],
            attentionRoles: [String: CalendarAttentionRole],
            resolvedCalendarPresentationOccurrences: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]? = nil,
            minderActivities: [MinderActivity],
            relationships: [TrustedTodayProjector.RelationshipInput],
            readinessPlans: [TravelReadinessPlan],
            selectedDay: Date,
            now: Date,
            calendar: Calendar = .current,
            flags: TrustedDayFeatureFlags,
            freshness: FreshnessAuthority?,
            offlinePublication: TrustedTodayOfflinePublication? = nil,
            projectionID: UUID
        ) {
            self.calendarRefresh = calendarRefresh
            self.calendarAccess = calendarAccess
            self.selectedCalendarIDs = selectedCalendarIDs
            self.availableCalendars = availableCalendars
            self.taskSourceScopes = taskSourceScopes ?? TaskSourceLocalAuthority.currentConfiguredScopes()
            self.taskSourceSnapshots = taskSourceSnapshots
            self.attentionRoles = attentionRoles
            self.resolvedCalendarPresentationOccurrences = resolvedCalendarPresentationOccurrences
            self.minderActivities = minderActivities
            self.relationships = relationships
            self.readinessPlans = readinessPlans
            self.selectedDay = selectedDay
            self.now = now
            self.calendar = calendar
            self.flags = flags
            self.freshness = freshness
            self.offlinePublication = offlinePublication
            self.projectionID = projectionID
        }
    }

    struct Snapshot {
        let dayViewStore: DayViewStore
        let trustedProjection: TrustedTodayProjector.Result
    }

    private let dayViewPreferences: DayViewPreferenceController
    private let clock: () -> Date
    private var lastInput: Input?
    private(set) var snapshot: Snapshot?

    init(
        dayViewPreferences: DayViewPreferenceController? = nil,
        clock: @escaping () -> Date = { .now }
    ) {
        self.dayViewPreferences = dayViewPreferences ?? .init()
        self.clock = clock
    }

#if DEBUG
    /// Test-only bridge for the one immutable seed boundary. It accepts the
    /// pair produced by `TrustedDayDebugRuntimeSeed` as a unit, cannot create
    /// a freshness receipt, and intentionally has no replayable production
    /// input. Selecting another view therefore still goes through this owner
    /// and fails visibly rather than silently inventing a receipt.
    init(debugSeed: TrustedDayDebugRuntimeSeed.Seed) {
        self.dayViewPreferences = .init()
        self.clock = { debugSeed.now }
        self.snapshot = .init(
            dayViewStore: debugSeed.dayViewStore,
            trustedProjection: debugSeed.result
        )
    }
#endif

    /// Replaces the held pair only after every required authority validates.
    /// Any failure clears the old pair rather than composing a partial receipt.
    func replace(with input: Input) {
        guard flagsPermitComposition(input.flags),
              let freshness = input.freshness,
              freshness.permits(refresh: input.calendarRefresh, now: input.now),
              let configuredSources = configuredSources(for: input),
              input.calendarRefresh.selectedCalendarIDs == Set(input.selectedCalendarIDs),
              input.calendarRefresh.unavailableCalendarIDs.isSubset(of: Set(input.selectedCalendarIDs)),
              Set(input.calendarRefresh.rawEventSnapshots.map(\.calendarIdentifier)).isSubset(of: Set(input.selectedCalendarIDs))
        else {
            snapshot = nil
            lastInput = nil
            return
        }

        let dayViewStore = dayViewPreferences.makeDayViewStore(configuredSources: configuredSources)
        guard let next = compose(input, dayViewStore: dayViewStore) else {
            snapshot = nil
            lastInput = nil
            return
        }
        snapshot = next
        lastInput = input
    }

    /// Drops an unavailable or superseded receipt without manufacturing a
    /// replacement input. The next valid, authorized read must rebuild both
    /// members of the pair together.
    func clearSnapshot() {
        snapshot = nil
        lastInput = nil
    }

    /// The app clock may advance while Calendar remains untouched. Once the
    /// exact authority expires, remove the held pair so the caller can show
    /// recovery instead of continuing to suppress its setup state.
    func clearSnapshotIfExpired(now: Date) {
        guard let input = lastInput,
              let freshness = input.freshness,
              !freshness.permits(refresh: input.calendarRefresh, now: now) else { return }
        clearSnapshot()
    }

    /// Persists local view intent before changing this runtime's exact pair.
    /// Selecting All writes a nil saved-view ID. Calendar selection is never read
    /// or changed here.
    func selectDayView(_ id: DayViewID) throws {
        guard let current = snapshot, let input = lastInput else { throw SelectionError.missingSnapshot }
        guard let selected = current.dayViewStore.dayViews.first(where: { $0.id == id }) else {
            throw SelectionError.unsupportedDayView
        }
        let selectionNow = clock()
        guard let freshness = input.freshness,
              freshness.permits(refresh: input.calendarRefresh, now: selectionNow) else {
            throw SelectionError.expiredOrStaleReceipt
        }
        let activeSavedViewID = selected.kind == .builtInAllSources ? nil : selected.id
        try dayViewPreferences.save(
            savedDayViews: current.dayViewStore.dayViews.filter { $0.kind == .saved },
            activeSavedViewID: activeSavedViewID
        )
        let store = dayViewPreferences.makeDayViewStore(configuredSources: current.dayViewStore.configuredSources)
        guard let next = compose(input.replacing(now: selectionNow), dayViewStore: store) else {
            snapshot = nil
            lastInput = nil
            throw SelectionError.recompositionFailed
        }
        snapshot = next
    }

    /// Returns to All sources whether or not a pair is held. Before the first
    /// current Calendar read, such as a Shortcut consumed on a cold launch,
    /// there is no pair to change, so this writes the nil saved-view ID that
    /// `selectDayView` writes for All and the next composed pair opens on All
    /// sources instead of the saved view the person left.
    func returnToAllSources() throws {
        guard snapshot == nil else {
            try selectDayView(DayViewStore.allSourcesViewID)
            return
        }
        guard dayViewPreferences.state.activeSavedViewID != nil else { return }
        try dayViewPreferences.save(
            savedDayViews: dayViewPreferences.state.savedDayViews,
            activeSavedViewID: nil
        )
    }

    static func ownedRecords(from activities: [MinderActivity], on day: Date, calendar: Calendar = .current) -> [TrustedTodayProjector.OwnedRecord] {
        activities.compactMap { activity in
            let kind: SourceRecordKind
            switch activity.scheduleKind {
            case .task:
                kind = .minderTask
            case .unscheduled:
                kind = .minderActivity
            case .timed, .allDay:
                // Match the existing Today ownership rule. A saved start-only
                // activity is still reachable; an activity beginning on a
                // different day stays out of this selected-day projection.
                guard activity.occurs(on: day, calendar: calendar) else { return nil }
                kind = .minderActivity
            }
            return .init(
                item: .minder(activity),
                person: activity.people.sorted().joined(separator: ", ").nilIfEmpty,
                category: nil,
                kind: kind
            )
        }
        .sorted { TodayCardItem.precedes($0.item, $1.item) }
    }

    private func compose(_ input: Input, dayViewStore: DayViewStore) -> Snapshot? {
        guard let adapters = calendarAdapters(for: input, configuredSources: dayViewStore.configuredSources) else { return nil }
        let ownerInput = TrustedTodayProjectionSnapshotOwner.Input(
            dayViewStore: dayViewStore,
            calendarRefresh: input.calendarRefresh,
            calendarAdapters: adapters,
            taskSourceScopes: input.taskSourceScopes,
            taskSourceSnapshots: taskSourceSnapshots(for: input),
            attentionRoles: input.attentionRoles,
            resolvedCalendarPresentationOccurrences: input.resolvedCalendarPresentationOccurrences,
            ownedRecords: Self.ownedRecords(from: input.minderActivities, on: input.selectedDay, calendar: input.calendar),
            relationships: input.flags.relationshipReviewEnabled ? input.relationships : [],
            readinessPlans: input.flags.travelReadinessEnabled ? input.readinessPlans : [],
            projectionID: input.projectionID,
            day: input.selectedDay,
            now: input.now,
            calendar: input.calendar,
            freshnessReceipt: input.freshness.map(ValidatedFreshness.init)
        )
        let result: TrustedTodayProjector.Result?
        if let publication = input.offlinePublication {
            // Cache first. Any seal/save/replace failure clears the pair so no
            // live snapshot can disagree with what survives offline.
            result = TrustedTodayProjectionSnapshotOwner.replaceAndPublishOffline(with: ownerInput, publication: publication)
        } else {
            result = TrustedTodayProjectionSnapshotOwner.replaceProjection(with: ownerInput)
        }
        guard let result else { return nil }
        return .init(dayViewStore: dayViewStore, trustedProjection: result)
    }

    private func configuredSources(for input: Input) -> [ConfiguredSourceScope]? {
        guard Set(input.selectedCalendarIDs).count == input.selectedCalendarIDs.count,
              Set(input.availableCalendars.map(\.id)).count == input.availableCalendars.count else {
            return nil
        }
        let availableByID = Dictionary(uniqueKeysWithValues: input.availableCalendars.map { ($0.id, $0) })
        let calendarScopes = input.selectedCalendarIDs.map { id in
            (availableByID[id] ?? unavailableCalendar(id)).trustedDayConfiguredScope
        }
        let taskScopesAreValid = input.taskSourceScopes.allSatisfy { $0.isWellFormed }
        let all = calendarScopes + input.taskSourceScopes.map(\.selection.configuredScope)
        guard taskScopesAreValid, Set(all.map(\.id)).count == all.count else { return nil }
        return all
    }

    private func calendarAdapters(
        for input: Input,
        configuredSources: [ConfiguredSourceScope]
    ) -> [CalendarSourceAdapter]? {
        guard configuredSources.filter({ $0.adapterKind == .calendar }).count == input.selectedCalendarIDs.count else { return nil }
        let availableByID = Dictionary(uniqueKeysWithValues: input.availableCalendars.map { ($0.id, $0) })
        let rawByCalendar = Dictionary(grouping: input.calendarRefresh.rawEventSnapshots, by: \.calendarIdentifier)
        var adapters: [CalendarSourceAdapter] = []
        for (id, scope) in zip(input.selectedCalendarIDs, configuredSources) {
            let isUnavailable = input.calendarRefresh.unavailableCalendarIDs.contains(id) || availableByID[id] == nil
            let choice = availableByID[id] ?? unavailableCalendar(id)
            guard choice.trustedDayConfiguredScope == scope else { return nil }
            adapters.append(.init(
                calendar: choice,
                permissionState: isUnavailable ? .unavailable : input.calendarAccess.trustedDayPermissionState,
                readState: isUnavailable ? .failed : .current(rawByCalendar[id, default: []]),
                lastSuccessfulObservationAt: isUnavailable ? nil : input.calendarRefresh.fetchedAt
            ))
        }
        return adapters
    }

    private func flagsPermitComposition(_ flags: TrustedDayFeatureFlags) -> Bool {
        flags.sourceSnapshotsEnabled
            && flags.sourceHealthEnabled
            && flags.dayViewsEnabled
            && flags.trustedProjectionEnabled
    }

    private func taskSourceSnapshots(
        for input: Input
    ) -> [TrustedTaskSourceProjectionAdapter.VerifiedSnapshot] {
#if DEBUG
        input.taskSourceSnapshots
#else
        TrustedTaskSourceProjectionAdapter.RuntimeAuthority.currentSnapshots()
#endif
    }

    private func unavailableCalendar(_ id: String) -> CalendarChoice {
        .init(id: id, title: "Unavailable calendar", sourceID: "unavailable-calendar", sourceTitle: "Unavailable")
    }
}

private extension TrustedDayTodayRuntime.Input {
    func replacing(now: Date) -> Self {
        .init(calendarRefresh: calendarRefresh, calendarAccess: calendarAccess, selectedCalendarIDs: selectedCalendarIDs, availableCalendars: availableCalendars, taskSourceScopes: taskSourceScopes, taskSourceSnapshots: taskSourceSnapshots, attentionRoles: attentionRoles, resolvedCalendarPresentationOccurrences: resolvedCalendarPresentationOccurrences, minderActivities: minderActivities, relationships: relationships, readinessPlans: readinessPlans, selectedDay: selectedDay, now: now, calendar: calendar, flags: flags, freshness: freshness, offlinePublication: offlinePublication, projectionID: projectionID)
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
