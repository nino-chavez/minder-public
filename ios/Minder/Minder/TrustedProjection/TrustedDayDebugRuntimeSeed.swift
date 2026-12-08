#if DEBUG
import Foundation

/// DEBUG-only deterministic inputs for Trusted Day proof. This boundary only
/// builds immutable values; it does not mount UI, read product state, or mutate sources.
enum TrustedDayDebugRuntimeSeed {
    static let scenarioArgument = "-uiTestTrustedDayScenario"
    static let legacyRelationshipArgument = "-uiTestTrustedDayProjection"

    private static let namedScenarioDay = Date(timeIntervalSince1970: 1_700_000_000)
    private static let namedScenarioNow = Date(timeIntervalSince1970: 1_700_000_123)

    private static var namedScenarioCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    /// The only process-launch seed. Both the runtime and the Calendar fixture
    /// consume this same immutable pair, so a legacy test cannot cross a clock
    /// or calendar boundary while the app is being constructed.
    private static let processLaunchSeed: Seed? = {
        let now = Date.now
        return launchSeed(
            arguments: ProcessInfo.processInfo.arguments,
            legacyNow: now,
            legacyCalendar: .current
        )
    }()

    struct Seed {
        let result: TrustedTodayProjector.Result
        let dayViewStore: DayViewStore
        let expected: TrustedDayUIScenarios.Expected?
        /// The exact UTC inputs that constructed this pair. A later mount must
        /// use these instead of consulting the device clock or calendar again.
        let day: Date
        let now: Date
        let calendar: Calendar

        var flags: TrustedDayFeatureFlags {
            .init(
                sourceSnapshotsEnabled: true,
                sourceHealthEnabled: true,
                dayViewsEnabled: true,
                trustedProjectionEnabled: true
            )
        }
    }

    /// Calendar setup facts derived from the same immutable scenario pair.
    /// This is DEBUG-only and exists solely so the ordinary Calendar setup
    /// screen does not contradict a named trusted-status scenario.
    struct CalendarFixture {
        let selectedCalendarIDs: Set<String>
        let attentionRoles: [String: CalendarAttentionRole]
        let calendarChoices: [CalendarChoice]
        let occurrences: [ActivityOccurrence]
    }

    static func calendarFixtureIfRequested() -> CalendarFixture? {
        guard let seed = processLaunchSeedIfRequested() else { return nil }
        return calendarFixture(for: seed)
    }

    static func calendarFixture(for seed: Seed) -> CalendarFixture? {
        let calendarSources = seed.dayViewStore.configuredSources.filter { $0.adapterKind == .calendar }
        guard !calendarSources.isEmpty else { return nil }
        let occurrences = seed.result.cards.flatMap(\.memberItems).compactMap { item -> ActivityOccurrence? in
            guard case let .calendar(activity) = item else { return nil }
            return activity
        }
        let choices = calendarSources.map { source in
            CalendarChoice(
                id: source.id.rawValue,
                title: source.displayName,
                sourceID: "ui-trusted-scenario-\(source.exactSourceIdentity.rawValue)",
                sourceTitle: source.displayName
            )
        }
        let roles = Dictionary(uniqueKeysWithValues: occurrences.map { activity in
            (activity.id.calendarIdentifier, activity.sourceAttentionRole)
        })
        return .init(
            selectedCalendarIDs: Set(choices.map(\.id)),
            attentionRoles: roles,
            calendarChoices: choices,
            occurrences: occurrences
        )
    }

    /// Returns the process-lifetime DEBUG pair shared by the runtime and
    /// Calendar fixture. Named scenarios retain their fixed UTC inputs; the
    /// legacy relationship proof retains current-day behavior from one instant.
    static func processLaunchSeedIfRequested() -> Seed? {
        processLaunchSeed
    }

    /// Pure launch resolver. One legacy instant intentionally supplies both
    /// `day` and `now`, preventing a midnight split in callers and tests.
    static func launchSeed(
        arguments: [String],
        legacyNow: Date,
        legacyCalendar: Calendar
    ) -> Seed? {
        return seedIfRequested(
            arguments: arguments,
            legacyDay: legacyNow,
            legacyNow: legacyNow,
            legacyCalendar: legacyCalendar
        )
    }

    static func seedIfRequested(
        arguments: [String],
        legacyDay: Date,
        legacyNow: Date,
        legacyCalendar: Calendar
    ) -> Seed? {
        switch requestedScenario(arguments: arguments) {
        case let .valid(scenario):
            return make(
                arguments: [scenarioArgument, scenario.rawValue],
                day: namedScenarioDay,
                now: namedScenarioNow,
                calendar: namedScenarioCalendar
            )
        case .malformed:
            return nil
        case .absent:
            return make(arguments: arguments, day: legacyDay, now: legacyNow, calendar: legacyCalendar)
        }
    }

    static func make(
        arguments: [String],
        day: Date,
        now: Date,
        calendar: Calendar
    ) -> Seed? {
        switch requestedScenario(arguments: arguments) {
        case let .valid(scenario):
            let bundle = TrustedDayUIScenarios.make(scenario, day: day, now: now, calendar: calendar)
            return .init(result: bundle.result, dayViewStore: bundle.dayViewStore, expected: bundle.expected, day: day, now: now, calendar: calendar)
        case .malformed:
            return nil
        case .absent:
            guard arguments.contains(legacyRelationshipArgument) else { return nil }
            return TrustedDayUITestFixture.makeSeed(day: day, now: now, calendar: calendar)
        }
    }

    private enum ScenarioRequest {
        case absent
        case valid(TrustedDayUIScenarios.Scenario)
        case malformed
    }

    private static func requestedScenario(arguments: [String]) -> ScenarioRequest {
        let legacyFlagCount = arguments.filter { $0 == legacyRelationshipArgument }.count
        let flagIndices = arguments.indices.filter { arguments[$0] == scenarioArgument }
        guard !flagIndices.isEmpty else {
            return legacyFlagCount <= 1 ? .absent : .malformed
        }
        let valueIndex = flagIndices.first.map { $0 + 1 }
        guard legacyFlagCount == 0,
              flagIndices.count == 1,
              let valueIndex,
              valueIndex < arguments.endIndex,
              let scenario = TrustedDayUIScenarios.Scenario(rawValue: arguments[valueIndex]) else {
            return .malformed
        }
        return .valid(scenario)
    }
}
#endif
