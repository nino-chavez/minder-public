import Foundation
import Testing
@testable import Minder

struct TrustedTaskSourceProjectionAdapterTests {
    private let now = Date(timeIntervalSinceReferenceDate: 10_000)

    @Test func selectedReminderHouseholdAndTravelScopesNeedExactMatchingReceipts() {
        let reminder = selection(id: "reminders", adapter: .reminders, source: "reminders-source", list: "personal", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let household = selection(id: "household", adapter: .taskProvider, source: "household-source", list: "chores", disclosure: .providerDeclaredScope)
        let travel = selection(id: "travel", adapter: .taskProvider, source: "travel-source", list: "itinerary", disclosure: .providerDeclaredScope)
        let snapshots = [seal(batch(selection: reminder, item: item(selection: reminder))), seal(batch(selection: household, item: item(selection: household))), seal(batch(selection: travel, item: item(selection: travel)))]

        let projections = TrustedTaskSourceProjectionAdapter.project(
            verifiedSnapshots: snapshots,
            configuredScopes: [scope(reminder), scope(household), scope(travel)],
            now: now
        )

        #expect(projections.count == 3)
        #expect(Set(projections.map(\.configuredScope.id.rawValue)) == ["reminders", "household", "travel"])
        #expect(projections.allSatisfy { $0.cards.allSatisfy(\.permitsSourceInspection) })
        #expect(projections.allSatisfy { $0.cards.allSatisfy { !$0.permitsMutation } })
    }

    @Test func changedRemovedAndCollidingAuthorityFailClosed() {
        let first = selection(id: "first", adapter: .reminders, source: "source-first", list: "list-first", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let second = selection(id: "second", adapter: .reminders, source: "source-second", list: "list-second", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let firstSnapshot = seal(batch(selection: first, item: item(selection: first)))

        #expect(TrustedTaskSourceProjectionAdapter.project(verifiedSnapshots: [firstSnapshot], configuredScopes: [scope(second)], now: now).isEmpty)
        #expect(TrustedTaskSourceProjectionAdapter.project(verifiedSnapshots: [firstSnapshot], configuredScopes: [scope(first), scope(second)], now: now).isEmpty)

        let duplicateUnderlying = TaskSourceSelection(configuredScope: .init(id: .init(rawValue: "duplicate"), adapterKind: .reminders, exactSourceIdentity: first.sourceIdentity, displayName: "Duplicate", contractVersion: .current), accountIdentity: first.accountIdentity, listIdentity: first.listIdentity, sourceIdentity: first.sourceIdentity, permissionDisclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let duplicateSnapshot = seal(batch(selection: duplicateUnderlying, item: item(selection: duplicateUnderlying)))
        #expect(TrustedTaskSourceProjectionAdapter.project(verifiedSnapshots: [firstSnapshot, duplicateSnapshot], configuredScopes: [scope(first), scope(duplicateUnderlying)], now: now).isEmpty)
    }

    @Test func provenanceTimingAndSourceVersionStayBoundToTheSealedBatch() {
        let selected = selection(id: "reminders", adapter: .reminders, source: "reminders-source", list: "personal", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let start = now.addingTimeInterval(60)
        let task = item(selection: selected, scheduled: .init(start: start, end: start.addingTimeInterval(3_600)))
        let projection = TrustedTaskSourceProjectionAdapter.project(verifiedSnapshots: [seal(batch(selection: selected, item: task))], configuredScopes: [scope(selected)], now: now).first!

        #expect(projection.sourceVersion == "v1")
        #expect(projection.evidence.map(\.id) == [task.provenance.evidenceID])
        #expect(projection.evidence[0].configuredSourceScopeID == selected.configuredScope.id)
        #expect(projection.evidence[0].exactSourceIdentity == selected.sourceIdentity)
        #expect(projection.cards[0].timing == .scheduled(.init(start: start, end: start.addingTimeInterval(3_600))))
        #expect(projection.cards[0].permitsSourceInspection)
        #expect(!projection.cards[0].permitsMutation)
    }

    @Test func sealedRowsMountAsReadOnlyImportedTasksWithExactSourceInspectionRoute() {
        let selected = selection(id: "reminders", adapter: .reminders, source: "reminders-source", list: "personal", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let start = now.addingTimeInterval(60)
        let task = item(selection: selected, scheduled: .init(start: start, end: start.addingTimeInterval(3_600)))
        let rows = TrustedTaskSourceProjectionAdapter.sourceRows(
            verifiedSnapshots: [seal(batch(selection: selected, item: task))],
            configuredScopes: [scope(selected)],
            now: now
        )

        #expect(rows.count == 1)
        #expect(rows[0].readResult.snapshot.configuredScope == selected.configuredScope)
        #expect(rows[0].readResult.snapshot.recoveryRoute.kind == .viewSource)
        #expect(rows[0].records.count == 1)
        guard case let .importedTask(card) = rows[0].records[0].item else {
            Issue.record("Expected an imported, read-only task card")
            return
        }
        #expect(card.configuredSourceScopeID == selected.configuredScope.id)
        #expect(card.evidenceID == task.provenance.evidenceID)
        #expect(!card.permitsMutation)
    }

    @Test func invalidCurrentBatchAndUnavailableRuntimePreserveLegacyFallback() {
        let selected = selection(id: "reminders", adapter: .reminders, source: "reminders-source", list: "personal", disclosure: .remindersSystemGrantMayPermitReadAndWrite)
        let unavailable = batch(selection: selected, item: item(selection: selected), observation: .init(permission: .authorized, refresh: .stale, issue: .stale))
        #expect(TrustedTaskSourceFixtureAuthorityIssuer.issueCurrent(batch: unavailable, sourceVersion: "v1", issuedAt: now, expiresAt: now.addingTimeInterval(60)) == nil)
        #expect(TrustedTaskSourceProjectionAdapter.RuntimeAuthority.currentSnapshots().isEmpty)
        #expect(TaskSourceRuntimeBoundary.currentState().availability == .unavailable(.adapterIntegrationMissing))
    }

    private func scope(_ selection: TaskSourceSelection) -> TrustedTaskSourceProjectionAdapter.ConfiguredScope { .init(selection: selection) }

    private func seal(_ batch: TaskSourceReadBatch) -> TrustedTaskSourceProjectionAdapter.VerifiedSnapshot {
        TrustedTaskSourceFixtureAuthorityIssuer.issueCurrent(batch: batch, sourceVersion: "v1", issuedAt: now, expiresAt: now.addingTimeInterval(600))!
    }

    private func selection(id: String, adapter: SourceAdapterKind, source: String, list: String, disclosure: TaskSourcePermissionDisclosure) -> TaskSourceSelection {
        .init(configuredScope: .init(id: .init(rawValue: id), adapterKind: adapter, exactSourceIdentity: .init(rawValue: source), displayName: id, contractVersion: .current), accountIdentity: .init(rawValue: "account-\(id)"), listIdentity: .init(rawValue: list), sourceIdentity: .init(rawValue: source), permissionDisclosure: disclosure)
    }

    private func item(selection: TaskSourceSelection, scheduled: TaskScheduledBlock? = nil) -> TaskSourceItem {
        let identity = TaskSourceItemIdentity(selection: selection, recordIdentity: .init(rawValue: "record-\(selection.configuredScope.id.rawValue)"), occurrenceIdentity: .init(rawValue: "occurrence-\(selection.configuredScope.id.rawValue)"), sourceVersion: "v1", recordKind: selection.configuredScope.adapterKind == .reminders ? .reminder : .externalTask)
        return .init(identity: identity, role: .task, contentFingerprint: "fingerprint-\(selection.configuredScope.id.rawValue)", temporalFacts: .init(scheduledBlock: scheduled), completion: .open, assignee: nil, providerStatus: .init(opaqueValue: "open", observedAt: now), appearanceReasons: scheduled == nil ? [.selectedList, .incomplete] : [.selectedList, .scheduledBlock], provenance: .init(configuredScopeID: selection.configuredScope.id, sourceIdentity: selection.sourceIdentity, evidenceID: .init(rawValue: UUID()), observedAt: now, sourceVersion: "v1"))
    }

    private func batch(selection: TaskSourceSelection, item: TaskSourceItem, observation: TaskSourceUntrustedAdapterObservation = .init(permission: .authorized, refresh: .current, issue: nil)) -> TaskSourceReadBatch {
        .init(selection: selection, adapterObservation: observation, observedAt: now, items: [item])
    }
}
