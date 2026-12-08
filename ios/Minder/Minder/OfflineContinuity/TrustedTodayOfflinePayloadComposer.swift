import Foundation

/// Translates reviewed Calendar identity receipts into the source-account map
/// needed by the checkpoint publisher. It intentionally has no fallback from
/// calendar title, source title, display label, or device account state.
enum CalendarOfflineProvenanceComposer {
    @MainActor
    static func accountIDs(
        refresh: CalendarRefresh,
        availableCalendars: [CalendarChoice],
        selectedCalendarIDs: Set<String>,
        store: CalendarOfflineProvenanceStore
    ) -> [ConfiguredSourceScopeID: String]? {
        let choices = Dictionary(grouping: availableCalendars, by: \.id)
        guard Set(choices.keys).isSuperset(of: selectedCalendarIDs),
              choices.values.allSatisfy({ $0.count == 1 }) else { return nil }
        var values = [ConfiguredSourceScopeID: String]()
        for id in selectedCalendarIDs {
            guard let choice = choices[id]?.first,
                  let receipt = store.receipt(calendarIdentifier: choice.id, sourceIdentifier: choice.sourceID),
                  !receipt.accountIdentity.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  // This is an explicit account binding, not a copy of the
                  // observed EventKit source identifier in another field.
                  receipt.accountIdentity != choice.sourceID else { return nil }
            values[.init(rawValue: "calendar:\(choice.id)")] = receipt.accountIdentity
        }
        return values
    }
}

/// Every non-calendar projection kind needs its own reviewed authority. This
/// repository has no production issuer for those TD-50/54/59 values yet, so
/// this facade returns nil rather than reusing Calendar cards as capacity,
/// retrieval, task, relationship, or route evidence.
enum TrustedTodayOfflinePayloadComposer {
    struct Output: Sendable { let payloads: [OfflineContinuityProjectionPayload]; let views: [OfflineContinuityDayView] }

    /// Builds the complete schema shape from exact source evidence. Only the
    /// three source-backed kinds receive values. The remaining typed payloads
    /// are intentionally empty: they are not capacity, retrieval, or action
    /// authority and therefore cannot make those surfaces available offline.
    static func compose(
        dayViewStore: DayViewStore,
        sources: [TrustedDayOfflineSourceProvenance],
        projection: TrustedTodayProjector.Result,
        day: Date,
        now: Date
    ) -> Output? {
        guard projection.projection.visibleEvidenceIDs.allSatisfy({ id in sources.contains { $0.evidence[id] != nil } }),
              let all = makeView(id: "All", sourceKeys: Set(sources.map { key($0.source) }), dayIdentity: dayIdentity(day), sources: sources, visibleEvidence: Set(projection.projection.visibleEvidenceIDs)) else { return nil }
        let named = dayViewStore.dayViews.compactMap { view -> OfflineContinuityDayView? in
            guard view.kind == .saved else { return nil }
            let scopeIDs: Set<String> = switch view.membership { case .allConfigured: Set(sources.map { $0.source.scopeID }); case let .exact(ids): Set(ids.map(\.rawValue)) }
            return makeView(id: view.id.rawValue.uuidString, sourceKeys: Set(sources.filter { scopeIDs.contains($0.source.scopeID) }.map { key($0.source) }), dayIdentity: dayIdentity(day), sources: sources, visibleEvidence: Set(projection.projection.visibleEvidenceIDs))
        }
        guard named.count == dayViewStore.dayViews.filter({ $0.kind == .saved }).count else { return nil }
        let views = [all] + named
        // The checkpoint contract requires All to be the exact union of named
        // views. If a source is not represented by a saved view, saving a
        // contradictory All cache would be worse than leaving offline disabled.
        guard Set(named.flatMap(\.memberSourceKeys)) == Set(all.memberSourceKeys) else { return nil }
        return .init(payloads: all.payloads, views: views)
    }

    static func available(
        runtime: TrustedDayOfflineTransportRuntime,
        accountIDs: [ConfiguredSourceScopeID: String],
        expiresAt: Date,
        allowsSave: Bool
    ) -> TrustedTodayOfflinePublication? {
        guard !accountIDs.isEmpty else { return nil }
        return .init(runtime: runtime, contractCommit: "trusted-day-offline-v1", expiresAt: expiresAt, accountIDs: accountIDs, allowsSave: allowsSave)
    }

    private static func makeView(id: String, sourceKeys: Set<String>, dayIdentity: String, sources: [TrustedDayOfflineSourceProvenance], visibleEvidence: Set<SourceEvidenceID>) -> OfflineContinuityDayView? {
        guard !sourceKeys.isEmpty else { return nil }
        let selected = sources.filter { sourceKeys.contains(key($0.source)) }
        let values: [OfflineContinuityRenderableValue] = selected.flatMap { source in
            source.evidence.compactMap { element -> OfflineContinuityRenderableValue? in
                let (evidenceID, provenance) = element
                guard visibleEvidence.contains(evidenceID) else { return nil }
                return OfflineContinuityRenderableValue(exactTargetID: evidenceID.rawValue.uuidString, routeID: evidenceID.rawValue.uuidString, display: .reviewedFact, ordinal: 0, provenance: provenance)
            }
        }.sorted { $0.exactTargetID < $1.exactTargetID }.enumerated().map { index, value in
            OfflineContinuityRenderableValue(exactTargetID: value.exactTargetID, routeID: value.routeID, display: value.display, ordinal: index, provenance: value.provenance)
        }
        let kindsWithSourceValues: Set<OfflineContinuityProjectionKind> = [.today, .dayView, .sourceState]
        let payloads = OfflineContinuityProjectionKind.allCases.map { kind in
            OfflineContinuityProjectionPayload(kind: kind, scopeID: id, values: kindsWithSourceValues.contains(kind) ? values : [])
        }
        return .init(viewID: id, dayIdentity: dayIdentity, memberSourceKeys: sourceKeys.sorted(), payloads: payloads)
    }
    private static func key(_ source: OfflineContinuitySourceState) -> String { [source.accountID, source.sourceID, source.scopeID].map { "\($0.utf8.count):\($0)" }.joined() }
    private static func dayIdentity(_ day: Date) -> String { ISO8601DateFormatter().string(from: Calendar.current.startOfDay(for: day)) }
}
