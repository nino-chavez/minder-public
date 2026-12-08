import Foundation

/// Explicit production authority for a complete offline checkpoint. The
/// presentation runtime receives this from the source/lifecycle owner; absence
/// means offline continuity is unavailable, never inferred from a live view.
struct TrustedTodayOfflinePublication: Sendable {
    let runtime: TrustedDayOfflineTransportRuntime
    let contractCommit: String
    let expiresAt: Date
    let accountIDs: [ConfiguredSourceScopeID: String]
    /// Reconciliation happens on every trustworthy source refresh.  Saving is
    /// a separate, explicit person action.
    let allowsSave: Bool

    func publish(
        dayViewStore: DayViewStore,
        sourceRows: [TrustedProjectionRuntimeAssembler.SourceRows],
        projection: TrustedTodayProjector.Result,
        day: Date,
        now: Date
    ) -> Bool {
        guard projection.projection.viewCompleteness == .current,
              projection.projection.safetyCoverage == .complete,
              projection.projection.expiresAt.map({ $0 > now }) == true,
              dayViewStore.configuredSources.count == sourceRows.count,
              Set(accountIDs.keys) == Set(dayViewStore.configuredSources.map(\.id)),
              Set(sourceRows.map { $0.readResult.snapshot.configuredScope.id }) == Set(dayViewStore.configuredSources.map(\.id)) else { return false }
        let sourceProvenance = sourceRows.compactMap { row in
            accountIDs[row.readResult.snapshot.configuredScope.id].flatMap { TrustedDayOfflineSourceProvenance(accountID: $0, read: row.readResult, expiresAt: expiresAt) }
        }
        guard sourceProvenance.count == sourceRows.count,
              visibleEvidenceIsBound(projection, by: sourceProvenance) else { return false }
        // Compare the newly-read rows before cache replacement. A changed or
        // conflicting source revokes the old review and requires this explicit
        // Update path to mint a new one; unchanged rows remain a no-op.
        let reconnect = runtime.applyReconnect(freshSources: sourceProvenance)
        if case .rejected = reconnect { return false }
        // A local draft against the old source state needs a review decision;
        // it must never be silently replaced by this refresh.
        if case .conflict = reconnect { return !allowsSave }
        // Normal refreshes reconcile the saved receipt but cannot mint a new
        // saved copy.  Only the Save/Update button proceeds below.
        guard allowsSave else { return true }
        guard let displays = reviewedDisplays(projection: projection, sourceRows: sourceRows, sources: sourceProvenance) else { return false }
        guard let payload = TrustedTodayOfflinePayloadComposer.compose(dayViewStore: dayViewStore, sources: sourceProvenance, projection: projection, day: day, now: now) else { return false }
        let assembled = TrustedTodayOfflineCheckpointAssembler.assemble(.init(contractCommit: contractCommit, createdAt: now, expectedViewIDs: expectedViewIDs(in: dayViewStore), sources: sourceProvenance, payloads: payload.payloads, views: payload.views), runtime: runtime)
        // Reaching this publisher already required the UI's explicit Save or
        // Update action. A successful checkpoint alone is not enough: the
        // runtime records a matching authenticated reviewed-save authority.
        return assembled.map { runtime.saveReviewedDay($0, displays: displays, now: now) } ?? false
    }

    private func expectedViewIDs(in store: DayViewStore) -> Set<String> {
        Set(store.dayViews.map { $0.kind == .builtInAllSources ? "All" : $0.id.rawValue.uuidString })
    }

    private func visibleEvidenceIsBound(_ projection: TrustedTodayProjector.Result, by sources: [TrustedDayOfflineSourceProvenance]) -> Bool {
        let evidence = Set(sources.flatMap { $0.evidence.keys })
        return Set(projection.projection.visibleEvidenceIDs).isSubset(of: evidence)
    }

    private func reviewedDisplays(projection: TrustedTodayProjector.Result, sourceRows: [TrustedProjectionRuntimeAssembler.SourceRows], sources: [TrustedDayOfflineSourceProvenance]) -> [OfflineContinuityReviewedDisplay]? {
        let provenanceByEvidence = Dictionary(uniqueKeysWithValues: sources.flatMap { source in source.evidence.map { ($0.key, (source, $0.value)) } })
        let labels = Dictionary(uniqueKeysWithValues: sourceRows.map { ($0.readResult.snapshot.configuredScope.id, $0.readResult.snapshot.configuredScope.displayName) })
        let displays = projection.cards.flatMap { card in
            card.memberEvidenceIDs.compactMap { evidenceID -> OfflineContinuityReviewedDisplay? in
                guard let pair = provenanceByEvidence[evidenceID], let sourceLabel = labels[ConfiguredSourceScopeID(rawValue: pair.0.source.scopeID)] else { return nil }
                let item = card.primary
                return .init(exactTargetID: evidenceID.rawValue.uuidString, sourceKey: OfflineContinuityCheckpointBuilder.key(pair.1), title: item.displayTitle, start: item.sortDate, end: item.end, isAllDay: item.isAllDay, sourceDisplayLabel: sourceLabel, recoveryLabel: "Review selected Calendar source")
            }
        }
        guard displays.count == projection.projection.visibleEvidenceIDs.count, Set(displays.map(\.exactTargetID)).count == displays.count else { return nil }
        return displays
    }
}
