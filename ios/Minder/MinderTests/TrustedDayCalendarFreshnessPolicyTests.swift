import Foundation
import Testing
@testable import Minder

struct TrustedDayCalendarFreshnessPolicyTests {
    private let fetchedAt = Date(timeIntervalSince1970: 1_800_000_000)
    private let calendar = Calendar(identifier: .gregorian)
    // Test-only configuration. Its age is not a proposed or accepted policy.
    private let validTestConfiguration = TrustedDayCalendarFreshnessPolicy.Configuration(
        policyIdentity: "trusted-day.calendar-freshness.v1",
        maximumAge: 900
    )

    @Test func activeExactReceiptMintsAnExactlyBoundAuthority() {
        let authority = TrustedDayCalendarFreshnessPolicy.authority(from: observation())

        #expect(authority?.policyIdentity == validTestConfiguration.policyIdentity)
        #expect(authority?.fetchedAt == fetchedAt)
        #expect(authority?.validUntil == fetchedAt.addingTimeInterval(validTestConfiguration.maximumAge))
    }

    @Test func lifecycleStopsNeverMintAuthority() {
        let stops: [TrustedDayCalendarFreshnessPolicy.Lifecycle] = [
            .storeChanged,
            .suspended,
            .permissionLost,
            .selectionChanged,
            .refreshInFlight,
            .refreshFailed,
            .offlineOrUnavailable
        ]

        for lifecycle in stops {
            #expect(
                TrustedDayCalendarFreshnessPolicy.authority(
                    from: observation(lifecycle: lifecycle)
                ) == nil
            )
        }
    }

    @Test func accessLossMissingReceiptUnavailableScopeAndSelectionMismatchNeverMintAuthority() {
        #expect(TrustedDayCalendarFreshnessPolicy.authority(from: observation(calendarAccess: .denied)) == nil)
        #expect(
            TrustedDayCalendarFreshnessPolicy.authority(
                from: observation(calendarRefresh: nil, usesDefaultRefresh: false)
            ) == nil
        )
        #expect(TrustedDayCalendarFreshnessPolicy.authority(from: observation(unavailableCalendarIDs: ["work"])) == nil)
        #expect(TrustedDayCalendarFreshnessPolicy.authority(from: observation(currentSelection: ["personal"])) == nil)
        #expect(TrustedDayCalendarFreshnessPolicy.authority(from: observation(refreshSelection: ["personal"])) == nil)
        #expect(TrustedDayCalendarFreshnessPolicy.authority(from: observation(currentSelection: [])) == nil)
    }

    @Test func absentInvalidFutureAndExpiredConfigurationOrReceiptNeverMintAuthority() {
        let invalidConfigurations: [TrustedDayCalendarFreshnessPolicy.Configuration?] = [
            nil,
            .init(policyIdentity: " ", maximumAge: validTestConfiguration.maximumAge),
            .init(policyIdentity: "v1", maximumAge: validTestConfiguration.maximumAge),
            .init(policyIdentity: "trusted-day.calendar-freshness", maximumAge: validTestConfiguration.maximumAge),
            .init(policyIdentity: "trusted-day.calendar-freshness.v0", maximumAge: validTestConfiguration.maximumAge),
            .init(policyIdentity: validTestConfiguration.policyIdentity, maximumAge: 0),
            .init(policyIdentity: validTestConfiguration.policyIdentity, maximumAge: -Double.infinity)
        ]
        for configuration in invalidConfigurations {
            #expect(
                TrustedDayCalendarFreshnessPolicy.authority(
                    from: observation(configuration: configuration, usesDefaultValidTestConfiguration: false)
                ) == nil
            )
        }

        #expect(
            TrustedDayCalendarFreshnessPolicy.authority(
                from: observation(now: fetchedAt.addingTimeInterval(-1))
            ) == nil
        )
        #expect(
            TrustedDayCalendarFreshnessPolicy.authority(
                from: observation(now: fetchedAt.addingTimeInterval(validTestConfiguration.maximumAge))
            ) == nil
        )
    }

    @Test func recompositionDoesNotExtendTheOriginalReceiptAndFailureCannotReuseIt() {
        let first = TrustedDayCalendarFreshnessPolicy.authority(from: observation(now: fetchedAt.addingTimeInterval(1)))
        let recomposed = TrustedDayCalendarFreshnessPolicy.authority(from: observation(now: fetchedAt.addingTimeInterval(600)))

        #expect(first?.validUntil == recomposed?.validUntil)
        #expect(first?.fetchedAt == recomposed?.fetchedAt)
        #expect(
            TrustedDayCalendarFreshnessPolicy.authority(
                from: observation(lifecycle: .refreshFailed, now: fetchedAt.addingTimeInterval(600))
            ) == nil
        )
    }

    private func observation(
        configuration: TrustedDayCalendarFreshnessPolicy.Configuration? = nil,
        usesDefaultValidTestConfiguration: Bool = true,
        lifecycle: TrustedDayCalendarFreshnessPolicy.Lifecycle = .active,
        calendarAccess: CalendarAccessState = .fullAccess,
        calendarRefresh: CalendarRefresh? = nil,
        usesDefaultRefresh: Bool = true,
        currentSelection: Set<String> = ["work"],
        refreshSelection: Set<String> = ["work"],
        unavailableCalendarIDs: Set<String> = [],
        now: Date? = nil
    ) -> TrustedDayCalendarFreshnessPolicy.Observation {
        let refresh = calendarRefresh ?? (usesDefaultRefresh ? CalendarRefresh(
            fetchedAt: fetchedAt,
            eventStoreIdentifier: "test-receipt",
            queriedInterval: calendar.dateInterval(of: .day, for: fetchedAt)!,
            selectedCalendarIDs: refreshSelection,
            rawEventSnapshots: [],
            occurrences: [],
            unavailableCalendarIDs: unavailableCalendarIDs
        ) : nil)
        return .init(
            configuration: usesDefaultValidTestConfiguration ? configuration ?? validTestConfiguration : configuration,
            lifecycle: lifecycle,
            calendarAccess: calendarAccess,
            calendarRefresh: refresh,
            currentSelectedCalendarIDs: currentSelection,
            now: now ?? fetchedAt.addingTimeInterval(1)
        )
    }
}
