import Foundation
import Testing
@testable import Minder

struct TrustedProjectionRuntimeAssemblerTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func assemblesCurrentReadOnlyRowsIntoOneProjection() {
        let work = source("work")
        let result = assemble(sources: [work], rows: [rows(work, titles: ["Planning"])])

        #expect(result.cards.map { $0.primary.title } == ["Planning"])
        #expect(result.projection.viewCompleteness == .current)
        #expect(result.projection.safetyCoverage == .complete)
    }

    @Test func preservesDegradedSourceStatusWithoutInventingRows() {
        let work = source("work")
        let degraded = rows(work, titles: [], state: .failed, completeness: .unavailable)
        let result = assemble(sources: [work], rows: [degraded])

        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
        #expect(result.projection.sourceStatuses.first?.refreshState == .failed)
    }

    @Test func rejectsMismatchedEvidenceAndDuplicateScopes() {
        let work = source("work")
        var mismatched = rows(work, titles: ["Planning"])
        let row = mismatched.records[0]
        mismatched = .init(
            readResult: mismatched.readResult,
            records: [.init(item: row.item, evidenceID: .init(rawValue: UUID()), configuredSourceScopeID: work.id, kind: .calendarEvent)]
        )

        let mismatchResult = assemble(sources: [work], rows: [mismatched])
        let collisionResult = assemble(sources: [work], rows: [rows(work, titles: ["Planning"]), rows(work, titles: ["Planning"])])

        #expect(mismatchResult.cards.isEmpty)
        #expect(mismatchResult.projection.safetyCoverage == .limited)
        #expect(collisionResult.cards.isEmpty)
        #expect(collisionResult.projection.safetyCoverage == .limited)
    }

    @Test func rejectsRowsOutsideTheExactDay() {
        let work = source("work")
        let tomorrow = day.addingTimeInterval(86_400)
        let result = assemble(sources: [work], rows: [rows(work, titles: ["Tomorrow"], start: tomorrow)])

        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
    }

    @Test func rejectsRowsEndingAtSelectedDayMidnight() {
        let work = source("work")
        let previousHour = calendar.dateInterval(of: .day, for: day)!.start.addingTimeInterval(-3_600)
        let result = assemble(sources: [work], rows: [rows(work, titles: ["Previous day"], start: previousHour)])

        #expect(result.cards.isEmpty)
        #expect(result.projection.viewCompleteness == .partial)
        #expect(result.projection.safetyCoverage == .limited)
    }

    @Test func keepsTasksAndUnscheduledRecordsReachable() {
        let task = MinderActivity(id: uuid(71), title: "Pack bag", scheduleKind: .task)
        let unscheduled = MinderActivity(id: uuid(72), title: "Call school", scheduleKind: .unscheduled)
        let owned: [TrustedTodayProjector.OwnedRecord] = [
            .init(item: .minder(task), person: nil, category: nil, kind: .minderTask),
            .init(item: .minder(unscheduled), person: nil, category: nil, kind: .minderActivity)
        ]
        let result = assemble(sources: [], rows: [], owned: owned)

        #expect(result.cards.map { $0.primary.title } == ["Pack bag", "Call school"])
    }

    @Test func assemblyIsStableAcrossInputOrder() {
        let work = source("work")
        let family = source("family")
        let forward = assemble(sources: [work, family], rows: [rows(work, titles: ["Work"]), rows(family, titles: ["Family"])])
        let reverse = assemble(sources: [family, work], rows: [rows(family, titles: ["Family"]), rows(work, titles: ["Work"])])

        #expect(signatures(forward) == signatures(reverse))
    }

    private func assemble(
        sources: [ConfiguredSourceScope],
        rows: [TrustedProjectionRuntimeAssembler.SourceRows],
        owned: [TrustedTodayProjector.OwnedRecord] = []
    ) -> TrustedTodayProjector.Result {
        let all = DayView(
            id: .init(rawValue: uuid(1)),
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
        return TrustedProjectionRuntimeAssembler.assemble(.init(
            dayViewStore: .init(configuredSources: sources, dayViews: [all]),
            sourceRows: rows,
            ownedRecords: owned,
            relationships: [],
            readinessPlans: [],
            projectionID: uuid(2),
            day: day,
            now: day.addingTimeInterval(3_600),
            calendar: calendar
        ))
    }

    private func rows(
        _ scope: ConfiguredSourceScope,
        titles: [String],
        start: Date? = nil,
        state: SourceRefreshState = .current,
        completeness: SourceCompleteness = .complete
    ) -> TrustedProjectionRuntimeAssembler.SourceRows {
        let observedAt = day.addingTimeInterval(1_800)
        let records = titles.enumerated().map { offset, title in
            record(title, scope: scope, start: start ?? day.addingTimeInterval(Double(offset) * 3_600))
        }
        let evidence = records.compactMap { record -> SourceEvidence? in
            guard let id = record.evidenceID else { return nil }
            let occurrence: String
            if case let .calendar(activity) = record.item {
                occurrence = activity.id.occurrenceKey
            } else {
                return nil
            }
            return .init(id: id, configuredSourceScopeID: scope.id, exactSourceIdentity: scope.exactSourceIdentity, occurrenceIdentity: .init(rawValue: occurrence), recordKind: .calendarEvent, fieldEvidence: [], observedAt: observedAt, sourceVersion: "test")
        }
        let issue: SourceIssueReason? = state == .failed ? .refreshFailed : nil
        let snapshot = SourceSnapshot(
            id: uuid(scope.id.rawValue.hashValue),
            adapterKind: .calendar,
            configuredScope: scope,
            permissionState: .authorized,
            refreshState: state,
            completeness: completeness,
            observedAt: observedAt,
            lastSuccessfulObservationAt: observedAt,
            retainedEvidencePolicy: state == .current ? .doNotDisplay : .labeledLastKnown,
            issueReason: issue,
            recoveryRoute: .none,
            sourceVersion: "test",
            evidenceIDs: evidence.map(\.id)
        )
        return .init(readResult: .init(snapshot: snapshot, evidence: evidence), records: records)
    }

    private func record(_ title: String, scope: ConfiguredSourceScope, start: Date) -> TrustedTodayProjector.Record {
        let activity = ActivityOccurrence(
            id: .init(calendarIdentifier: scope.exactSourceIdentity.rawValue, sourceEventIdentifier: title, occurrenceStart: start),
            childName: "Nino",
            emoji: "•",
            color: .berry,
            title: title,
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: scope.displayName,
            sourceAttentionRole: .myDay
        )
        return .init(item: .calendar(activity), evidenceID: .init(rawValue: uuid("\(scope.id.rawValue)|\(title)|\(start.timeIntervalSince1970)")), configuredSourceScopeID: scope.id, kind: .calendarEvent)
    }

    private func source(_ id: String) -> ConfiguredSourceScope {
        .init(id: .init(rawValue: id), adapterKind: .calendar, exactSourceIdentity: .init(rawValue: "calendar-\(id)"), displayName: id.capitalized)
    }

    private func signatures(_ result: TrustedTodayProjector.Result) -> [String] {
        result.cards.map { "\($0.primary.id)|\($0.memberEvidenceIDs.map { $0.rawValue.uuidString }.sorted().joined(separator: ","))" }
    }

    private func uuid(_ seed: Int) -> UUID {
        uuid(String(seed))
    }

    private func uuid(_ seed: String) -> UUID {
        let value = seed.utf8.reduce(UInt64(1_469_598_103_934_665_603)) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        } & 0x0000_FFFF_FFFF_FFFF
        return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012llx", value))!
    }
}
