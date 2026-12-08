import XCTest
@testable import Minder

@MainActor
final class TrustedDayUITestFixtureTests: XCTestCase {
    func testTrustedDaySeedKeepsLegacyResolvedMembersExactlyBoundToProjection() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_788_307_200)
        let seed = TrustedDayUITestFixture.makeSeed(day: now, now: now, calendar: calendar)
        let fixture = try XCTUnwrap(TrustedDayUITestFixture.legacyCalendarFixtureIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument],
            day: now,
            now: now,
            calendar: calendar
        ))
        let legacy = TodayTravelDuplicateResolver.resolve(fixture.occurrences.map(TodayCardItem.calendar))
        let legacyMembers = legacy.items
            .flatMap { legacy.members(for: $0) }
            .compactMap { item -> ActivityOccurrence? in
                guard case let .calendar(activity) = item else { return nil }
                return activity
            }

        XCTAssertEqual(
            legacyMembers.sorted { $0.id.occurrenceKey < $1.id.occurrenceKey },
            seed.result.cards.flatMap(\.memberItems).compactMap { item -> ActivityOccurrence? in
                guard case let .calendar(activity) = item else { return nil }
                return activity
            }.sorted { $0.id.occurrenceKey < $1.id.occurrenceKey }
        )
        XCTAssertEqual(fixture.selectedCalendarIDs, Set(fixture.calendarChoices.map(\.id)))
        XCTAssertEqual(fixture.attentionRoles["ui-trusted-family"], .myDay)
        XCTAssertEqual(fixture.attentionRoles["ui-trusted-school"], .myDay)
        XCTAssertEqual(fixture.attentionRoles["ui-trusted-reference"], .reference)
        XCTAssertEqual(
            fixture.occurrences
                .map { "\($0.id.calendarIdentifier)|\($0.sourceAttentionRole.rawValue)" }
                .sorted(),
            [
                "ui-trusted-family|myDay",
                "ui-trusted-reference|reference",
                "ui-trusted-school|myDay",
            ]
        )
    }

    func testReviewedTogetherCardNamesEveryMemberAndItsSource() throws {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_788_307_200)
        let seed = TrustedDayUITestFixture.makeSeed(day: now, now: now, calendar: calendar)
        let grouped = try XCTUnwrap(seed.result.cards.first { $0.memberItems.count > 1 })
        XCTAssertNil(
            TodayTravelDuplicateResolver.disclosure(for: grouped.memberItems),
            "The fixture's grouped card is a reviewed relationship, not a travel match."
        )

        let disclosure = try XCTUnwrap(TodayTravelDuplicateResolver.reviewedTogetherDisclosure(for: grouped.memberItems))
        XCTAssertEqual(disclosure.kind, .reviewedTogether)
        XCTAssertEqual(disclosure.records.map(\.id), grouped.memberItems.map(\.id))
        XCTAssertEqual(disclosure.records.map(\.source), grouped.memberItems.map(\.sourceFilterLabel))
        XCTAssertEqual(disclosure.distinctSourceCount, 2)
        XCTAssertFalse(disclosure.kind.offersPresentationChoices, "The reviewed relationship keeps one owner.")

        let single = try XCTUnwrap(seed.result.cards.first { $0.memberItems.count == 1 })
        XCTAssertNil(TodayTravelDuplicateResolver.reviewedTogetherDisclosure(for: single.memberItems))
    }

    func testTrustedDaySeedRejectsMalformedAndNonlegacyLaunches() {
        XCTAssertNil(TrustedDayUITestFixture.legacyCalendarFixtureIfRequested(arguments: [], day: .now, now: .now, calendar: .current))
        XCTAssertNil(TrustedDayUITestFixture.legacyCalendarFixtureIfRequested(arguments: ["-uiTestCalendarFixture", "connected-event"], day: .now, now: .now, calendar: .current))
        XCTAssertNil(TrustedDayUITestFixture.legacyCalendarFixtureIfRequested(arguments: [
            TrustedDayDebugRuntimeSeed.legacyRelationshipArgument,
            TrustedDayDebugRuntimeSeed.legacyRelationshipArgument,
        ], day: .now, now: .now, calendar: .current))
        XCTAssertNil(TrustedDayUITestFixture.resultIfRequested(
            arguments: [TrustedDayDebugRuntimeSeed.legacyRelationshipArgument, TrustedDayDebugRuntimeSeed.scenarioArgument, "current"],
            day: .now,
            now: .now,
            calendar: .current
        ))
    }
}
