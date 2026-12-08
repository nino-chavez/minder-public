import Foundation

/// Owns the release Calendar freshness policy for the trusted Day projection.
/// ADR-0020 (2026-09-24): the policy is accepted on every install, so nothing
/// is persisted and no control acknowledges it. A current, active
/// selected-calendar read is still required each time Today is mounted.
@MainActor
final class TrustedDayCalendarLifecycleOwner {
    static let releasePolicy = TrustedDayCalendarFreshnessPolicy.Configuration(
        policyIdentity: "trusted-day.calendar-freshness.v1",
        maximumAge: 15 * 60
    )

    init() {}

    func authority(
        refresh: CalendarRefresh?,
        access: CalendarAccessState,
        lifecycle: TrustedDayCalendarFreshnessPolicy.Lifecycle,
        selectedCalendarIDs: Set<String>,
        now: Date
    ) -> TrustedDayTodayRuntime.FreshnessAuthority? {
        TrustedDayCalendarFreshnessPolicy.authority(from: .init(
            configuration: Self.releasePolicy,
            lifecycle: lifecycle,
            calendarAccess: access,
            calendarRefresh: refresh,
            currentSelectedCalendarIDs: selectedCalendarIDs,
            now: now
        ))
    }
}
