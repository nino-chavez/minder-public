import Foundation

/// Source-neutral runtime assembly for the Trusted Today projector.
///
/// Considered shapes:
/// 1. Let each adapter construct `TrustedTodayProjector.SourceInput`. This would
///    couple source readers to Today presentation and duplicate ledger checks.
/// 2. Let a UI caller combine its rows and projector inputs. This would make
///    `DayViewStore` state and the exact-day boundary optional at every call site.
/// 3. Keep one value-only assembler between the read ledger and projector. This
///    preserves adapter neutrality while making unsafe rows fail closed. Chosen.
struct TrustedProjectionRuntimeAssembler {
    struct SourceRows {
        let readResult: SourceAdapterReadResult
        let records: [TrustedTodayProjector.Record]

        init(readResult: SourceAdapterReadResult, records: [TrustedTodayProjector.Record]) {
            self.readResult = readResult
            self.records = records
        }
    }

    struct Input {
        let dayViewStore: DayViewStore
        let sourceRows: [SourceRows]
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
            sourceRows: [SourceRows],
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
            self.sourceRows = sourceRows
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

    static func assemble(_ input: Input) -> TrustedTodayProjector.Result {
        // The ledger is the source snapshot authority. A duplicate scope makes
        // every source row unavailable rather than choosing a winner.
        let ledger = try? SourceRefreshLedger(results: input.sourceRows.map(\.readResult))
        let configured = Dictionary(grouping: input.dayViewStore.configuredSources, by: \.id)
        let hasOnlyConfiguredScopes = input.sourceRows.allSatisfy { rows in
            configured[rows.readResult.snapshot.configuredScope.id] == [rows.readResult.snapshot.configuredScope]
        }
        let sourceInputs: [TrustedTodayProjector.SourceInput] = (ledger != nil && hasOnlyConfiguredScopes) ? ledger!.snapshots.compactMap { snapshot in
            guard let rows = input.sourceRows.first(where: { $0.readResult.snapshot == snapshot }),
                  rowsAreOnExactDay(rows.records, day: input.day, calendar: input.calendar) else {
                return nil
            }
            return .init(snapshot: snapshot, evidence: rows.readResult.evidence, records: rows.records)
        } : []

        return TrustedTodayProjector.project(.init(
            configuredSources: input.dayViewStore.configuredSources,
            activeDayView: input.dayViewStore.activeDayView ?? unavailableDayView(),
            temporaryFilters: input.dayViewStore.temporaryFilters,
            sourceInputs: sourceInputs,
            ownedRecords: input.ownedRecords,
            relationships: input.relationships,
            readinessPlans: input.readinessPlans,
            projectionID: input.projectionID,
            now: input.now,
            freshnessReceipt: input.freshnessReceipt
        ))
    }

    private static func rowsAreOnExactDay(
        _ records: [TrustedTodayProjector.Record],
        day: Date,
        calendar: Calendar
    ) -> Bool {
        let interval = calendar.dateInterval(of: .day, for: day) ?? DateInterval(start: day, duration: 0)
        return records.allSatisfy { record in
            let end = record.item.end ?? record.item.sortDate
            return record.item.sortDate < interval.end && end > interval.start
        }
    }

    private static func unavailableDayView() -> DayView {
        .init(
            id: .init(rawValue: UUID()),
            name: "Unavailable",
            kind: .saved,
            membership: .exact([]),
            sortOrder: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
    }
}
