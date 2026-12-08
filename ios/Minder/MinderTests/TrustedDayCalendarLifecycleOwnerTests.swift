import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedDayCalendarLifecycleOwnerTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_100)

    /// ADR-0020: no install has to accept anything. A current read from the
    /// selected calendars is the whole requirement.
    @Test func releasePolicyIsAcceptedOnEveryInstall() {
        let owner = TrustedDayCalendarLifecycleOwner()

        let minted = authority(from: owner)

        #expect(minted?.policyIdentity == "trusted-day.calendar-freshness.v1")
        #expect(minted?.fetchedAt == refresh().fetchedAt)
        #expect(minted?.validUntil == refresh().fetchedAt.addingTimeInterval(15 * 60))
    }

    /// The policy's future-receipt guard is why the caller must judge a receipt
    /// against a reference clock it has just advanced.
    @Test func aReceiptNewerThanTheReferenceClockMintsNothing() {
        let owner = TrustedDayCalendarLifecycleOwner()
        let receipt = refresh()

        #expect(authority(from: owner, refresh: receipt, now: receipt.fetchedAt.addingTimeInterval(-1)) == nil)
        #expect(authority(from: owner, refresh: receipt, now: receipt.fetchedAt) != nil)
    }

    @Test func everyLifecycleInvalidationClearsAuthorityWithoutAReplacementRead() {
        let owner = TrustedDayCalendarLifecycleOwner()
        let invalidations: [TrustedDayCalendarFreshnessPolicy.Lifecycle] = [
            .storeChanged, .suspended, .permissionLost, .selectionChanged,
            .refreshInFlight, .refreshFailed, .offlineOrUnavailable
        ]

        for lifecycle in invalidations {
            #expect(authority(from: owner, lifecycle: lifecycle) == nil)
        }
        #expect(authority(from: owner, access: .denied) == nil)
        #expect(authority(from: owner, selectedIDs: ["other"]) == nil)
        #expect(owner.authority(
            refresh: nil,
            access: .fullAccess,
            lifecycle: .active,
            selectedCalendarIDs: ["work"],
            now: now
        ) == nil)
    }

    /// The lifecycle owner only receives immutable refresh facts. This guards
    /// against expanding the mount path into a provider, reminder, or Calendar
    /// write entry point.
    @Test func authorityUsesOnlyTheProvidedReadReceipt() {
        let owner = TrustedDayCalendarLifecycleOwner()
        let receipt = refresh()

        let result = authority(from: owner, refresh: receipt)

        #expect(result?.fetchedAt == receipt.fetchedAt)
        #expect(result?.policyIdentity == TrustedDayCalendarLifecycleOwner.releasePolicy.policyIdentity)
    }

    private func authority(
        from owner: TrustedDayCalendarLifecycleOwner,
        refresh: CalendarRefresh? = nil,
        access: CalendarAccessState = .fullAccess,
        lifecycle: TrustedDayCalendarFreshnessPolicy.Lifecycle = .active,
        selectedIDs: Set<String> = ["work"],
        now: Date? = nil
    ) -> TrustedDayTodayRuntime.FreshnessAuthority? {
        owner.authority(
            refresh: refresh ?? self.refresh(),
            access: access,
            lifecycle: lifecycle,
            selectedCalendarIDs: selectedIDs,
            now: now ?? self.now
        )
    }

    private func refresh() -> CalendarRefresh {
        .init(
            fetchedAt: now.addingTimeInterval(-60),
            eventStoreIdentifier: "receipt",
            queriedInterval: DateInterval(start: now.addingTimeInterval(-3_600), end: now.addingTimeInterval(3_600)),
            selectedCalendarIDs: ["work"],
            occurrences: [],
            unavailableCalendarIDs: []
        )
    }
}
