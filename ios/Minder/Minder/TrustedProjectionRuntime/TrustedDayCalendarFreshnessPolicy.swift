import Foundation

/// Pure policy seam for converting one completed Calendar receipt into the
/// runtime's explicit freshness authority. It reads no source, persists no
/// receipt, and has no accepted default configuration.
struct TrustedDayCalendarFreshnessPolicy {
    struct Configuration: Codable, Equatable, Sendable {
        /// A versioned decision identifier, for example
        /// `trusted-day.calendar-freshness.v1`.
        let policyIdentity: String
        /// Supplied only after a lifecycle policy is accepted. This type does
        /// not choose a duration.
        let maximumAge: TimeInterval

        init(policyIdentity: String, maximumAge: TimeInterval) {
            self.policyIdentity = policyIdentity
            self.maximumAge = maximumAge
        }
    }

    /// Caller-observed lifecycle facts. Any non-active state invalidates the
    /// prior Calendar receipt instead of extending or reinterpreting it.
    enum Lifecycle: Equatable {
        case active
        case storeChanged
        case suspended
        case permissionLost
        case selectionChanged
        case refreshInFlight
        case refreshFailed
        case offlineOrUnavailable
    }

    struct Observation {
        let configuration: Configuration?
        let lifecycle: Lifecycle
        let calendarAccess: CalendarAccessState
        let calendarRefresh: CalendarRefresh?
        let currentSelectedCalendarIDs: Set<String>
        let now: Date

        init(
            configuration: Configuration?,
            lifecycle: Lifecycle,
            calendarAccess: CalendarAccessState,
            calendarRefresh: CalendarRefresh?,
            currentSelectedCalendarIDs: Set<String>,
            now: Date
        ) {
            self.configuration = configuration
            self.lifecycle = lifecycle
            self.calendarAccess = calendarAccess
            self.calendarRefresh = calendarRefresh
            self.currentSelectedCalendarIDs = currentSelectedCalendarIDs
            self.now = now
        }
    }

    static func authority(
        from observation: Observation
    ) -> TrustedDayTodayRuntime.FreshnessAuthority? {
        guard let configuration = observation.configuration,
              isValid(configuration),
              observation.lifecycle == .active,
              observation.calendarAccess == .fullAccess,
              let refresh = observation.calendarRefresh,
              !observation.currentSelectedCalendarIDs.isEmpty,
              refresh.selectedCalendarIDs == observation.currentSelectedCalendarIDs,
              refresh.unavailableCalendarIDs.isEmpty,
              refresh.queriedInterval.start < refresh.queriedInterval.end,
              refresh.fetchedAt <= observation.now
        else { return nil }

        let validUntil = refresh.fetchedAt.addingTimeInterval(configuration.maximumAge)
        guard validUntil.timeIntervalSinceReferenceDate.isFinite,
              validUntil > refresh.fetchedAt,
              validUntil > observation.now else { return nil }

        return .init(
            policyIdentity: configuration.policyIdentity,
            fetchedAt: refresh.fetchedAt,
            validUntil: validUntil
        )
    }

    static func isValid(_ configuration: Configuration) -> Bool {
        let identity = configuration.policyIdentity
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let components = identity.split(separator: ".")
        guard components.count >= 2,
              components.dropLast().allSatisfy({ !$0.isEmpty }),
              let version = components.last,
              version.first == "v",
              let number = Int(version.dropFirst()),
              number > 0 else { return false }
        return identity == configuration.policyIdentity
            && configuration.maximumAge.isFinite
            && configuration.maximumAge > 0
    }
}
