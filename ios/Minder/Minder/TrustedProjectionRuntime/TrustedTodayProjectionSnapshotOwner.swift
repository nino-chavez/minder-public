import Foundation

/// The one production-facing owner for an immutable Calendar-to-Trusted-Today
/// snapshot. It reads no stores and makes no source change; its inputs are the
/// already-read Calendar payload and caller-owned immutable presentation data.
///
/// Considered shapes:
/// 1. Have `ContentView` assemble source rows. That splits read authority across
///    renders and makes an incomplete source easy to overlook.
/// 2. Let each calendar call the projector directly. That duplicates the exact
///    source/evidence binding at every call site.
/// 3. Keep this single snapshot owner between CalendarRefresh and the pure
///    runtime assembler. Chosen: minimum surface with one failure boundary.
@MainActor
struct TrustedTodayProjectionSnapshotOwner {
    struct Input {
        let dayViewStore: DayViewStore
        let calendarRefresh: CalendarRefresh
        /// One adapter for every configured Calendar scope, including a source
        /// that is unavailable, removed, or failed. The adapter supplies the
        /// exact scope descriptor and observed status; this owner never recreates it.
        /// Current adapters must contain the same raw read as `calendarRefresh`.
        let calendarAdapters: [CalendarSourceAdapter]
        /// Only sealed snapshots can contribute task-source rows. Raw adapter
        /// output is deliberately not accepted at this central boundary.
        let taskSourceScopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope]
        let taskSourceSnapshots: [TrustedTaskSourceProjectionAdapter.VerifiedSnapshot]
        let attentionRoles: [String: CalendarAttentionRole]
        /// Caller-resolved existing Today rows. Current Calendar sources only
        /// project when this exact local-presentation input is present.
        let resolvedCalendarPresentationOccurrences: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]?
        let ownedRecords: [TrustedTodayProjector.OwnedRecord]
        let relationships: [TrustedTodayProjector.RelationshipInput]
        let readinessPlans: [TravelReadinessPlan]
        let projectionID: UUID
        let day: Date
        let now: Date
        let calendar: Calendar
        let freshnessReceipt: TrustedDayTodayRuntime.ValidatedFreshness?

        init(
            dayViewStore: DayViewStore,
            calendarRefresh: CalendarRefresh,
            calendarAdapters: [CalendarSourceAdapter],
            taskSourceScopes: [TrustedTaskSourceProjectionAdapter.ConfiguredScope] = [],
            taskSourceSnapshots: [TrustedTaskSourceProjectionAdapter.VerifiedSnapshot] = [],
            attentionRoles: [String: CalendarAttentionRole],
            resolvedCalendarPresentationOccurrences: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]? = nil,
            ownedRecords: [TrustedTodayProjector.OwnedRecord],
            relationships: [TrustedTodayProjector.RelationshipInput],
            readinessPlans: [TravelReadinessPlan],
            projectionID: UUID,
            day: Date,
            now: Date,
            calendar: Calendar = .current,
            freshnessReceipt: TrustedDayTodayRuntime.ValidatedFreshness? = nil
        ) {
            self.dayViewStore = dayViewStore
            self.calendarRefresh = calendarRefresh
            self.calendarAdapters = calendarAdapters
            self.taskSourceScopes = taskSourceScopes
            self.taskSourceSnapshots = taskSourceSnapshots
            self.attentionRoles = attentionRoles
            self.resolvedCalendarPresentationOccurrences = resolvedCalendarPresentationOccurrences
            self.ownedRecords = ownedRecords
            self.relationships = relationships
            self.readinessPlans = readinessPlans
            self.projectionID = projectionID
            self.day = day
            self.now = now
            self.calendar = calendar
            self.freshnessReceipt = freshnessReceipt
        }
    }

    static func replaceProjection(with input: Input) -> TrustedTodayProjector.Result {
        let sourceRows = calendarSourceRows(for: input)
            + TrustedTaskSourceProjectionAdapter.sourceRows(
                verifiedSnapshots: input.taskSourceSnapshots,
                configuredScopes: input.taskSourceScopes,
                now: input.now
            )
        let result = TrustedProjectionRuntimeAssembler.assemble(.init(
            dayViewStore: input.dayViewStore,
            sourceRows: sourceRows,
            ownedRecords: input.ownedRecords,
            relationships: input.relationships,
            readinessPlans: input.readinessPlans,
            projectionID: input.projectionID,
            day: input.day,
            now: input.now,
            calendar: input.calendar,
            freshnessReceipt: input.freshnessReceipt
        ))
        TrustedDaySystemDeliveryCurrentProjectionBridge.install(result, now: input.now)
        return result
    }

    /// Offline publication is deliberately a second, explicit boundary. The
    /// live result is returned only after its complete authenticated checkpoint
    /// has been committed; callers without offline authority use the existing
    /// projection-only method above.
    static func replaceAndPublishOffline(
        with input: Input,
        publication: TrustedTodayOfflinePublication
    ) -> TrustedTodayProjector.Result? {
        let sourceRows = calendarSourceRows(for: input)
        let result = TrustedProjectionRuntimeAssembler.assemble(.init(
            dayViewStore: input.dayViewStore,
            sourceRows: sourceRows,
            ownedRecords: input.ownedRecords,
            relationships: input.relationships,
            readinessPlans: input.readinessPlans,
            projectionID: input.projectionID,
            day: input.day,
            now: input.now,
            calendar: input.calendar,
            freshnessReceipt: input.freshnessReceipt
        ))
        return publication.publish(dayViewStore: input.dayViewStore, sourceRows: sourceRows, projection: result, day: input.day, now: input.now) ? result : nil
    }

    private static func calendarSourceRows(
        for input: Input
    ) -> [TrustedProjectionRuntimeAssembler.SourceRows] {
        let configuredCalendarScopes = input.dayViewStore.configuredSources.filter { $0.adapterKind == .calendar }
        let adaptersByScope = Dictionary(grouping: input.calendarAdapters, by: { $0.configuredScope.id })
        let configuredByScope = Dictionary(grouping: configuredCalendarScopes, by: \.id)
        let rawByCalendar = Dictionary(grouping: input.calendarRefresh.rawEventSnapshots, by: \.calendarIdentifier)
        let configuredCalendarIDs = Set(input.calendarAdapters.map { $0.calendar.id })

        // A raw event from an unconfigured or duplicate calendar cannot be
        // attributed safely. Dropping all Calendar rows turns it into the
        // existing explicit unavailable state instead of choosing a source.
        guard Set(adaptersByScope.keys) == Set(configuredByScope.keys),
              adaptersByScope.values.allSatisfy({ $0.count == 1 }),
              configuredByScope.values.allSatisfy({ $0.count == 1 }) else {
            return []
        }
        // A refresh is only authoritative for this projection when it was read
        // against exactly this set of configured calendars. Current selection
        // can change while an EventKit read is in flight; raw values from that
        // old read must become status-only rather than being shown as current.
        let hasExactSelectionReceipt = input.calendarRefresh.selectedCalendarIDs == configuredCalendarIDs
            && Set(rawByCalendar.keys).isSubset(of: configuredCalendarIDs)
        // CalendarRefresh is authoritative about what interval was actually
        // read. A partial read must not turn "no records observed" into a
        // current, complete day.
        let hasCompleteDayCoverage = containsEntireSelectedDay(
            input.calendarRefresh.queriedInterval,
            day: input.day,
            calendar: input.calendar
        )

        return configuredCalendarScopes.compactMap { scope in
            guard let adapter = adaptersByScope[scope.id]?.first,
                  adapter.configuredScope == scope else {
                return nil
            }
            let sourceAdapter: CalendarSourceAdapter?
            if input.calendarRefresh.unavailableCalendarIDs.contains(adapter.calendar.id) {
                sourceAdapter = unavailableAdapter(from: adapter)
            } else if !hasExactSelectionReceipt {
                sourceAdapter = selectionMismatchAdapter(from: adapter)
            } else if hasCompleteDayCoverage {
                sourceAdapter = adapterForSelectedDay(adapter, rawSnapshots: rawByCalendar[adapter.calendar.id, default: []], input: input)
            } else {
                sourceAdapter = incompleteCoverageAdapter(from: adapter)
            }
            let readResult = sourceAdapter?.readSource(at: input.calendarRefresh.fetchedAt) ?? adapter.readSource(at: input.calendarRefresh.fetchedAt)
            let selectedRaw = snapshots(on: input.day, from: rawByCalendar[adapter.calendar.id, default: []], calendar: input.calendar)
            guard readResult.snapshot.configuredScope == scope else { return nil }

            switch readResult.snapshot.refreshState {
            case .current:
                guard readResult.snapshot.permissionState == .authorized,
                      readResult.snapshot.completeness == .complete,
                      readResult.snapshot.issueReason == nil,
                      readResult.snapshot.retainedEvidencePolicy == .doNotDisplay,
                      sourceAdapter != nil,
                      let resolvedPresentationOccurrences = resolvedOccurrences(
                          from: input,
                          calendarID: adapter.calendar.id
                      ),
                      let records = CalendarTrustedDayRecordMapper.records(
                          rawEventSnapshots: selectedRaw,
                          evidence: readResult.evidence,
                          calendar: sourceAdapter?.calendar ?? adapter.calendar,
                          attentionRole: input.attentionRoles[adapter.calendar.id] ?? .myDay,
                          day: input.day,
                          dayCalendar: input.calendar,
                          resolvedPresentationOccurrences: resolvedPresentationOccurrences
                      ) else {
                    return nil
                }
                return .init(readResult: readResult, records: records)

            case .refreshing, .stale, .failed, .removed, .unsupported:
                // Degraded source data remains a status only. Any old raw
                // EventKit values stay out of the projection until a current,
                // exact evidence binding is supplied.
                guard readResult.evidence.isEmpty,
                      readResult.snapshot.evidenceIDs.isEmpty else {
                    return nil
                }
                return .init(readResult: readResult, records: [])
            }
        }
    }

    private static func adapterForSelectedDay(
        _ adapter: CalendarSourceAdapter,
        rawSnapshots: [CalendarEventSnapshot],
        input: Input
    ) -> CalendarSourceAdapter? {
        guard case let .current(adapterSnapshots) = adapter.readState else {
            return adapter
        }
        guard sameRawRead(adapterSnapshots, rawSnapshots) else { return nil }
        return .init(
            calendar: adapter.calendar,
            permissionState: adapter.permissionState,
            readState: .current(snapshots(on: input.day, from: rawSnapshots, calendar: input.calendar)),
            lastSuccessfulObservationAt: adapter.lastSuccessfulObservationAt
        )
    }

    private static func unavailableAdapter(from adapter: CalendarSourceAdapter) -> CalendarSourceAdapter {
        // CalendarRefresh has already established that this selected calendar
        // was unavailable. Reuse the adapter's own unavailable permission
        // semantics instead of accepting a contradictory current payload.
        .init(
            calendar: adapter.calendar,
            permissionState: .unavailable,
            readState: .failed,
            lastSuccessfulObservationAt: adapter.lastSuccessfulObservationAt
        )
    }

    private static func incompleteCoverageAdapter(from adapter: CalendarSourceAdapter) -> CalendarSourceAdapter? {
        guard adapter.permissionState == .authorized,
              case .current = adapter.readState else {
            // A source that was already degraded keeps its original observed
            // status. Only a contradictory current/complete source becomes a
            // known-incomplete refresh.
            return adapter
        }
        return .init(
            calendar: adapter.calendar,
            permissionState: .authorized,
            readState: .refreshing,
            lastSuccessfulObservationAt: adapter.lastSuccessfulObservationAt
        )
    }

    private static func selectionMismatchAdapter(from adapter: CalendarSourceAdapter) -> CalendarSourceAdapter? {
        guard adapter.permissionState == .authorized,
              case .current = adapter.readState else {
            // Keep the source's already-observed degraded state. A selection
            // receipt mismatch must never improve a source or fabricate data.
            return adapter
        }
        return .init(
            calendar: adapter.calendar,
            permissionState: .authorized,
            readState: .refreshing,
            lastSuccessfulObservationAt: adapter.lastSuccessfulObservationAt
        )
    }

    private static func containsEntireSelectedDay(
        _ interval: DateInterval,
        day: Date,
        calendar: Calendar
    ) -> Bool {
        guard let selectedDay = calendar.dateInterval(of: .day, for: day) else { return false }
        return interval.start <= selectedDay.start && interval.end >= selectedDay.end
    }

    private static func snapshots(
        on day: Date,
        from snapshots: [CalendarEventSnapshot],
        calendar: Calendar
    ) -> [CalendarEventSnapshot] {
        guard let interval = calendar.dateInterval(of: .day, for: day) else { return [] }
        return snapshots.filter { $0.start < interval.end && $0.end > interval.start }
    }

    private static func resolvedOccurrences(
        from input: Input,
        calendarID: String
    ) -> [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]? {
        guard let all = input.resolvedCalendarPresentationOccurrences,
              let interval = input.calendar.dateInterval(of: .day, for: input.day) else {
            return nil
        }
        return all.filter { presentation in
            let occurrence = presentation.occurrence
            return occurrence.id.calendarIdentifier == calendarID
                && occurrence.start < interval.end
                && occurrence.end > interval.start
        }
    }

    private static func sameRawRead(
        _ adapterSnapshots: [CalendarEventSnapshot],
        _ refreshSnapshots: [CalendarEventSnapshot]
    ) -> Bool {
        adapterSnapshots.count == refreshSnapshots.count
            && Set(adapterSnapshots).count == adapterSnapshots.count
            && Set(refreshSnapshots).count == refreshSnapshots.count
            && Set(adapterSnapshots) == Set(refreshSnapshots)
    }
}
