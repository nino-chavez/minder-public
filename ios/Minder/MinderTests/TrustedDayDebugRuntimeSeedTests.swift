import XCTest
@testable import Minder

@MainActor
final class TrustedDayDebugRuntimeSeedTests: XCTestCase {
    private let day = Date(timeIntervalSince1970: 1_700_000_000)
    private let now = Date(timeIntervalSince1970: 1_700_000_123)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    func testNamedScenarioSeedsCoverEveryCaseWithTheirExactExpectedData() throws {
        for scenario in TrustedDayUIScenarios.Scenario.allCases {
            let seed = try XCTUnwrap(make([TrustedDayDebugRuntimeSeed.scenarioArgument, scenario.rawValue]))
            let expected = TrustedDayUIScenarios.make(scenario, day: day, now: now, calendar: calendar).expected

            XCTAssertEqual(seed.expected?.compactStatusTitle, expected.compactStatusTitle)
            XCTAssertEqual(seed.expected?.compactMustNotContain, expected.compactMustNotContain)
            XCTAssertEqual(seed.expected?.recoveryRoute, expected.recoveryRoute)
            XCTAssertEqual(seed.expected?.inspectionSourceLabels, expected.inspectionSourceLabels)
            XCTAssertEqual(seed.result.projection.dayViewID, seed.dayViewStore.activeDayViewID)
            assertSourcesAreExact(seed)
        }
    }

    func testLegacyRelationshipSeedCarriesTheExactMatchingStore() throws {
        let seed = try XCTUnwrap(make([TrustedDayDebugRuntimeSeed.legacyRelationshipArgument]))

        XCTAssertNil(seed.expected)
        XCTAssertEqual(seed.result.projection.dayViewID, seed.dayViewStore.activeDayViewID)
        assertSourcesAreExact(seed)
        XCTAssertEqual(seed.dayViewStore.activeDayView?.membership, .allConfigured)
        XCTAssertEqual(seed.result.timelineItems.filter { $0.title == "Maya science fair" }.count, 1)
    }

    func testLaunchResolverUsesOneLegacyInstantForRuntimeAndCalendarFixture() throws {
        let legacyNow = Date(timeIntervalSince1970: 1_700_012_345)
        let seed = try XCTUnwrap(TrustedDayDebugRuntimeSeed.launchSeed(
            arguments: [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument],
            legacyNow: legacyNow,
            legacyCalendar: calendar
        ))
        let fixture = try XCTUnwrap(TrustedDayDebugRuntimeSeed.calendarFixture(for: seed))

        XCTAssertEqual(seed.day, legacyNow)
        XCTAssertEqual(seed.now, legacyNow)
        XCTAssertEqual(
            fixture.occurrences,
            seed.result.cards.flatMap(\.memberItems).compactMap { item -> ActivityOccurrence? in
                guard case let .calendar(activity) = item else { return nil }
                return activity
            }
        )
    }

    func testMixedNamedAndLegacyScenarioFailsClosed() {
        let arguments = [
            TrustedDayDebugRuntimeSeed.legacyRelationshipArgument,
            TrustedDayDebugRuntimeSeed.scenarioArgument,
            TrustedDayUIScenarios.Scenario.refreshingIncluded.rawValue
        ]

        XCTAssertNil(make(arguments))
        XCTAssertNil(TrustedDayDebugRuntimeSeed.seedIfRequested(
            arguments: arguments,
            legacyDay: day,
            legacyNow: now,
            legacyCalendar: calendar
        ))
    }

    func testNamedScenarioLaunchBoundaryUsesTheFixedUTCInputs() throws {
        var nonUTC = Calendar(identifier: .gregorian)
        nonUTC.timeZone = TimeZone(secondsFromGMT: -25_200)!
        let seed = try XCTUnwrap(TrustedDayDebugRuntimeSeed.seedIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentSavedView.rawValue],
            legacyDay: Date(timeIntervalSince1970: 9),
            legacyNow: Date(timeIntervalSince1970: 10),
            legacyCalendar: nonUTC
        ))

        XCTAssertEqual(seed.day, Date(timeIntervalSince1970: 1_700_000_000))
        XCTAssertEqual(seed.now, Date(timeIntervalSince1970: 1_700_000_123))
        XCTAssertEqual(seed.calendar.identifier, .gregorian)
        XCTAssertEqual(seed.calendar.timeZone.secondsFromGMT(), 0)
    }

    func testCompatibilityResultPathRejectsNamedScenarios() {
        XCTAssertNotNil(TrustedDayUITestFixture.resultIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument],
            day: day,
            now: now,
            calendar: calendar
        ))
        XCTAssertNil(TrustedDayUITestFixture.resultIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentAllSources.rawValue],
            day: day,
            now: now,
            calendar: calendar
        ))
        XCTAssertNil(TrustedDayUITestFixture.resultIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument, TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentAllSources.rawValue],
            day: day,
            now: now,
            calendar: calendar
        ))
    }

    func testMalformedOrDuplicateScenarioArgumentsFailClosed() {
        let malformed: [[String]] = [
            [TrustedDayDebugRuntimeSeed.scenarioArgument],
            [TrustedDayDebugRuntimeSeed.scenarioArgument, "unknown"],
            [TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentAllSources.rawValue, TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentSavedView.rawValue],
            [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument, TrustedDayDebugRuntimeSeed.scenarioArgument],
            [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument, TrustedDayDebugRuntimeSeed.legacyRelationshipArgument]
        ]

        malformed.forEach { XCTAssertNil(make($0), "\($0)") }
    }

    func testNoArgumentLeavesSeedAndProductionFlagsInert() {
        XCTAssertNil(make([]))
        XCTAssertEqual(TrustedDayFeatureFlags(), .init())
    }

    func testScenarioSeedsAcceptTheExactGateOrRemainExplicitlyUnavailable() throws {
        for scenario in TrustedDayUIScenarios.Scenario.allCases {
            let seed = try XCTUnwrap(make([TrustedDayDebugRuntimeSeed.scenarioArgument, scenario.rawValue]))
            let presentation = TrustedDayTrustSurfaceMountGate.presentation(
                flags: seed.flags,
                projection: seed.result.projection,
                dayViewStore: seed.dayViewStore,
                now: now
            )

            if scenario == .danglingSavedViewPartial {
                XCTAssertEqual(presentation?.authority, .unavailable, "\(scenario)")
            } else {
                XCTAssertEqual(presentation?.authority, .trusted, "\(scenario)")
            }
        }
    }

    func testFixedUTCInputsProduceStableIdentifiers() throws {
        let arguments = [TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentSavedView.rawValue]
        let first = try XCTUnwrap(make(arguments))
        let second = try XCTUnwrap(make(arguments))

        XCTAssertEqual(first.result.projection, second.result.projection)
        XCTAssertEqual(first.dayViewStore, second.dayViewStore)
        XCTAssertEqual(first.result.timelineItems.map(\.id), second.result.timelineItems.map(\.id))
    }

    func testNamedScenarioCalendarFixtureDerivesSelectionAndRowsFromTheExactSeedPair() throws {
        for scenario in TrustedDayUIScenarios.Scenario.allCases {
            let seed = try XCTUnwrap(make([TrustedDayDebugRuntimeSeed.scenarioArgument, scenario.rawValue]))
            let fixture = try XCTUnwrap(TrustedDayDebugRuntimeSeed.calendarFixture(for: seed))
            let expectedSourceIDs = Set(seed.dayViewStore.configuredSources
                .filter { $0.adapterKind == .calendar }
                .map { $0.id.rawValue })
            let expectedOccurrences = seed.result.cards.flatMap(\.memberItems).compactMap { item -> ActivityOccurrence? in
                guard case let .calendar(activity) = item else { return nil }
                return activity
            }

            XCTAssertEqual(fixture.selectedCalendarIDs, expectedSourceIDs, "\(scenario)")
            XCTAssertEqual(Set(fixture.calendarChoices.map(\.id)), expectedSourceIDs, "\(scenario)")
            XCTAssertEqual(fixture.occurrences, expectedOccurrences, "\(scenario)")
            XCTAssertEqual(
                fixture.attentionRoles,
                Dictionary(uniqueKeysWithValues: expectedOccurrences.map { ($0.id.calendarIdentifier, $0.sourceAttentionRole) }),
                "\(scenario)"
            )
        }
    }

    func testRecognizedSeedEnablesOnlyTheRequiredFourFlags() throws {
        let seed = try XCTUnwrap(make([TrustedDayDebugRuntimeSeed.scenarioArgument, TrustedDayUIScenarios.Scenario.currentAllSources.rawValue]))
        let flags = seed.flags

        XCTAssertTrue(flags.sourceSnapshotsEnabled)
        XCTAssertTrue(flags.sourceHealthEnabled)
        XCTAssertTrue(flags.dayViewsEnabled)
        XCTAssertTrue(flags.trustedProjectionEnabled)
        XCTAssertFalse(flags.relationshipReviewEnabled)
        XCTAssertFalse(flags.travelReadinessEnabled)
        XCTAssertFalse(flags.onDeviceUnderstandingEnabled)
        XCTAssertFalse(flags.reviewExperienceEnabled)
        XCTAssertFalse(flags.proactiveInsightsEnabled)
        XCTAssertFalse(flags.remindersReadAdapterEnabled)
        XCTAssertFalse(flags.systemSurfacesEnabled)
    }

    private func make(_ arguments: [String]) -> TrustedDayDebugRuntimeSeed.Seed? {
        TrustedDayDebugRuntimeSeed.make(arguments: arguments, day: day, now: now, calendar: calendar)
    }

    private func assertSourcesAreExact(_ seed: TrustedDayDebugRuntimeSeed.Seed) {
        XCTAssertEqual(
            Set(seed.result.projection.sourceStatuses.map(\.configuredScope.id)),
            Set(seed.dayViewStore.configuredSources.map(\.id))
        )
        seed.result.projection.sourceStatuses.forEach { status in
            XCTAssertTrue(seed.dayViewStore.configuredSources.contains(status.configuredScope))
        }
    }
}
