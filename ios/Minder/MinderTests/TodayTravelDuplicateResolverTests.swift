import Foundation
import Testing
@testable import Minder

/// S8 defect 1: the same flight rendered twice on Today's quiet list when two
/// connected calendars both carried it — "Flight to Chicago (UA 1342)" from
/// `work@example.com` and again from `Personal`, both at 2:19 PM.
///
/// `travelFingerprint(for:)` does fingerprint both calendar-sourced rows —
/// `calendarFlightEvidence(title:location:)` finds the flight number and a
/// nil `airportPair` is accepted. The break is downstream, in `matches(_:_:)`:
/// when neither side carries a parsed route, the `(nil, nil)` branch of the
/// flight-fingerprint switch returns `false` unconditionally, before it ever
/// looks at the two instants. Two calendar-sourced flights with no in-title
/// route can never collapse, regardless of how close their start times are.
struct TodayTravelDuplicateResolverTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000) // 2:19 PM reference instant

    @Test func sameFlightFromTwoCalendarsWithNoParsedRouteCollapsesIntoOneCard() {
        let workCopy = flightActivity(
            id: "work-copy",
            calendar: "work@example.com",
            start: start
        )
        // A few seconds' display disagreement between the two calendars'
        // stored instants for the same flight.
        let personalCopy = flightActivity(
            id: "personal-copy",
            calendar: "Personal",
            start: start.addingTimeInterval(4)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .calendar(workCopy),
            .calendar(personalCopy),
        ])

        #expect(
            resolution.items.count == 1,
            "expected the two calendar copies of UA 1342 to collapse into one card, got \(resolution.items.count)"
        )
        if let only = resolution.items.first {
            #expect(resolution.sourceCount(for: only) == 2)
        }
    }

    /// Same shape, but the two calendar copies disagree by more than a
    /// day — these are NOT the same flight and must never collapse. Proves
    /// the fix adds a bounded tolerance rather than deleting the timing
    /// check outright.
    @Test func sameFlightNumberFromTwoCalendarsOnDifferentDaysStaysSeparate() {
        let today = flightActivity(id: "today", calendar: "work@example.com", start: start)
        let nextWeek = flightActivity(
            id: "next-week",
            calendar: "Personal",
            start: start.addingTimeInterval(7 * 24 * 3_600)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(today), .calendar(nextWeek)])

        #expect(resolution.items.count == 2)
    }

    private func flightActivity(id: String, calendar: String, start: Date) -> ActivityOccurrence {
        ActivityOccurrence(
            id: .init(calendarIdentifier: calendar, sourceEventIdentifier: id, occurrenceStart: start),
            childName: "Unassigned",
            emoji: "✈️",
            color: .lavender,
            title: "Flight to Chicago (UA 1342)",
            start: start,
            end: start.addingTimeInterval(3 * 3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: calendar
        )
    }
}
