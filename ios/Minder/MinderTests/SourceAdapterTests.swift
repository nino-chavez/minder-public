import Foundation
import Testing
@testable import Minder

struct SourceAdapterTests {
    private let observedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let lastSuccessfulAt = Date(timeIntervalSince1970: 1_799_996_400)

    @Test func calendarScopeUsesStableCalendarIdentifierInsteadOfDisplayName() {
        let renamed = CalendarChoice(id: "family-id", title: "Family 2026", sourceID: "icloud", sourceTitle: "iCloud")
        let original = CalendarChoice(id: "family-id", title: "Family", sourceID: "icloud", sourceTitle: "iCloud")

        #expect(renamed.trustedDayConfiguredScope.id == original.trustedDayConfiguredScope.id)
        #expect(renamed.trustedDayConfiguredScope.exactSourceIdentity == original.trustedDayConfiguredScope.exactSourceIdentity)
        #expect(renamed.trustedDayConfiguredScope.displayName == "Family 2026")
        #expect(renamed.trustedDayConfiguredScope.adapterKind == .calendar)
    }

    @Test func calendarAccessMapsIntoReadOnlySourcePermissionVocabulary() {
        #expect(CalendarAccessState.notDetermined.trustedDayPermissionState == .notRequested)
        #expect(CalendarAccessState.fullAccess.trustedDayPermissionState == .authorized)
        #expect(CalendarAccessState.denied.trustedDayPermissionState == .denied)
        #expect(CalendarAccessState.restricted.trustedDayPermissionState == .restricted)
        #expect(CalendarAccessState.writeOnly.trustedDayPermissionState == .denied)
        #expect(CalendarAccessState.unavailable("offline").trustedDayPermissionState == .unavailable)
    }

    @Test func currentCalendarMapsBoundedEvidenceDeterministically() {
        let adapter = CalendarSourceAdapter(
            calendar: calendar(),
            permissionState: .authorized,
            readState: .current([event(), unrelatedEvent()]),
            lastSuccessfulObservationAt: lastSuccessfulAt
        )

        let first = adapter.readSource(at: observedAt)
        let second = adapter.readSource(at: observedAt)

        #expect(first == second)
        #expect(first.snapshot.refreshState == .current)
        #expect(first.snapshot.completeness == .complete)
        #expect(first.snapshot.issueReason == nil)
        #expect(first.snapshot.lastSuccessfulObservationAt == observedAt)
        #expect(first.snapshot.recoveryRoute == .none)
        #expect(first.evidence.count == 1)
        #expect(first.snapshot.evidenceIDs == first.evidence.map(\.id))
        #expect(first.evidence[0].configuredSourceScopeID == calendar().trustedDayConfiguredScope.id)
        #expect(first.evidence[0].occurrenceIdentity?.rawValue == "family|event-1|1800000000")
        #expect(first.evidence[0].fieldEvidence.map(\.meaning) == [.title, .start, .end, .status, .location])
        #expect(first.evidence[0].fieldEvidence.map(\.visibility) == [.activeView, .activeView, .activeView, .sourceInspectionOnly, .sourceInspectionOnly])
    }

    @Test func evidenceOccurrenceIdentityMatchesMapperAndCannotCollideAcrossCalendars() {
        let fractionalOccurrence = Date(timeIntervalSince1970: 1_800_000_000.6)
        let family = event(calendarID: "family", occurrenceStart: fractionalOccurrence)
        let work = event(calendarID: "work", occurrenceStart: fractionalOccurrence)

        let familyEvidence = CalendarSourceAdapter(
            calendar: calendar(id: "family"),
            permissionState: .authorized,
            readState: .current([family]),
            lastSuccessfulObservationAt: lastSuccessfulAt
        ).readSource(at: observedAt).evidence
        let workEvidence = CalendarSourceAdapter(
            calendar: calendar(id: "work"),
            permissionState: .authorized,
            readState: .current([work]),
            lastSuccessfulObservationAt: lastSuccessfulAt
        ).readSource(at: observedAt).evidence

        let mappedFamily = CalendarOccurrenceMapper.occurrence(from: family)
        let mappedWork = CalendarOccurrenceMapper.occurrence(from: work)

        #expect(familyEvidence.first?.occurrenceIdentity?.rawValue == mappedFamily.id.occurrenceKey)
        #expect(workEvidence.first?.occurrenceIdentity?.rawValue == mappedWork.id.occurrenceKey)
        #expect(mappedFamily.id.occurrenceKey == "family|event-1|1800000001")
        #expect(mappedWork.id.occurrenceKey == "work|event-1|1800000001")
        #expect(familyEvidence.first?.occurrenceIdentity != workEvidence.first?.occurrenceIdentity)
    }

    @Test(arguments: [
        (SourcePermissionState.denied, CalendarSourceReadState.current([]), SourceRefreshState.failed, SourceCompleteness.unavailable, SourceIssueReason.permissionDenied, SourceRecoveryRouteKind.openSettings),
        (.revoked, .current([]), .failed, .unavailable, .permissionRevoked, .openSettings),
        (.authorized, .failed, .failed, .unavailable, .refreshFailed, .retryRefresh),
        (.authorized, .stale, .stale, .partial, .stale, .retryRefresh),
        (.authorized, .removed, .removed, .unavailable, .removed, .reconfigureSource),
        (.authorized, .unsupported, .unsupported, .unavailable, .unsupported, .reconfigureSource)
    ])
    func deniedFailedStaleRemovedAndUnsupportedSourcesStayExplicit(
        permission: SourcePermissionState,
        readState: CalendarSourceReadState,
        expectedRefresh: SourceRefreshState,
        expectedCompleteness: SourceCompleteness,
        expectedIssue: SourceIssueReason,
        expectedRoute: SourceRecoveryRouteKind
    ) {
        let result = CalendarSourceAdapter(calendar: calendar(), permissionState: permission, readState: readState, lastSuccessfulObservationAt: lastSuccessfulAt)
            .readSource(at: observedAt)

        #expect(result.evidence.isEmpty)
        #expect(result.snapshot.refreshState == expectedRefresh)
        #expect(result.snapshot.completeness == expectedCompleteness)
        #expect(result.snapshot.issueReason == expectedIssue)
        #expect(result.snapshot.lastSuccessfulObservationAt == lastSuccessfulAt)
        #expect(result.snapshot.recoveryRoute.kind == expectedRoute)
        #expect(result.snapshot.recoveryRoute.opaqueRouteID?.contains(result.snapshot.configuredScope.id.rawValue) == true)
    }

    @Test func refreshLedgerIsDeterministicAndRejectsDuplicateConfiguredScopes() throws {
        let current = CalendarSourceAdapter(calendar: calendar(id: "work"), permissionState: .authorized, readState: .current([]), lastSuccessfulObservationAt: lastSuccessfulAt)
            .readSource(at: observedAt)
        let failed = CalendarSourceAdapter(calendar: calendar(id: "family"), permissionState: .authorized, readState: .failed, lastSuccessfulObservationAt: lastSuccessfulAt)
            .readSource(at: observedAt)

        let ledger = try SourceRefreshLedger(results: [failed, current])
        #expect(ledger.snapshots.map(\.configuredScope.id.rawValue) == ["eventkit-calendar:family", "eventkit-calendar:work"])
        #expect(!ledger.allConfiguredSourcesCurrent)
        #expect(ledger.degradedScopeIDs == [failed.snapshot.configuredScope.id])
        #expect(ledger.snapshot(for: current.snapshot.configuredScope.id) == current.snapshot)
        #expect(throws: SourceRefreshLedgerError.duplicateConfiguredScope) {
            _ = try SourceRefreshLedger(results: [current, current])
        }
    }

    @Test func adapterProtocolHasOnlyReadEntryPoint() {
        let adapter: any TrustedDaySourceReading = CalendarSourceAdapter(
            calendar: calendar(),
            permissionState: .authorized,
            readState: .refreshing,
            lastSuccessfulObservationAt: lastSuccessfulAt
        )

        let result = adapter.readSource(at: observedAt)
        #expect(result.snapshot.refreshState == .refreshing)
        #expect(result.snapshot.completeness == .partial)
        #expect(result.snapshot.retainedEvidencePolicy == .labeledLastKnown)
    }

    private func calendar(id: String = "family") -> CalendarChoice {
        CalendarChoice(id: id, title: id.capitalized, sourceID: "icloud", sourceTitle: "iCloud")
    }

    private func event(
        calendarID: String = "family",
        occurrenceStart: Date? = nil
    ) -> CalendarEventSnapshot {
        CalendarEventSnapshot(
            calendarIdentifier: calendarID,
            calendarTitle: calendarID.capitalized,
            calendarItemIdentifier: "event-1",
            title: "Soccer practice",
            start: observedAt,
            end: observedAt.addingTimeInterval(3_600),
            originalOccurrenceStart: occurrenceStart ?? observedAt,
            location: "Community Field",
            isAllDay: false,
            isCanceled: false
        )
    }

    private func unrelatedEvent() -> CalendarEventSnapshot {
        CalendarEventSnapshot(
            calendarIdentifier: "work",
            calendarTitle: "Work",
            calendarItemIdentifier: "event-2",
            title: "Planning",
            start: observedAt,
            end: observedAt.addingTimeInterval(3_600),
            originalOccurrenceStart: nil,
            location: nil,
            isAllDay: false,
            isCanceled: false
        )
    }
}
