import Foundation
import Testing
@testable import Minder

struct ReviewedWallTimeResolverTests {
    @Test func resolvesOneValidWallTimeDeterministically() throws {
        let wall = displayDate(2026, 8, 26, 9, 15)
        let first = try ReviewedWallTimeResolver.resolve(
            wall,
            timeZoneIdentifier: "America/Chicago",
            displayCalendar: displayCalendar
        )
        let second = try ReviewedWallTimeResolver.resolve(
            wall,
            timeZoneIdentifier: "America/Chicago",
            displayCalendar: displayCalendar
        )
        #expect(first == second)
        #expect(first.canonicalValue == "2026-08-26 09:15")

        var sourceCalendar = Calendar(identifier: .gregorian)
        sourceCalendar.timeZone = TimeZone(identifier: "America/Chicago") ?? .current
        #expect(sourceCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: first.instant) == DateComponents(
            year: 2026,
            month: 8,
            day: 26,
            hour: 9,
            minute: 15
        ))
    }

    @Test func rejectsNonexistentAndHourFoldWallTimes() {
        #expect(throws: TripPersistenceError.unresolvedSchedule) {
            try ReviewedWallTimeResolver.resolve(
                displayDate(2026, 3, 8, 2, 30),
                timeZoneIdentifier: "America/New_York",
                displayCalendar: displayCalendar
            )
        }
        #expect(throws: TripPersistenceError.unresolvedSchedule) {
            try ReviewedWallTimeResolver.resolve(
                displayDate(2026, 11, 1, 1, 30),
                timeZoneIdentifier: "America/New_York",
                displayCalendar: displayCalendar
            )
        }
    }

    @Test func rejectsLordHoweThirtyMinuteFoldAndGap() {
        #expect(throws: TripPersistenceError.unresolvedSchedule) {
            try ReviewedWallTimeResolver.resolve(
                displayDate(2026, 4, 5, 1, 45),
                timeZoneIdentifier: "Australia/Lord_Howe",
                displayCalendar: displayCalendar
            )
        }
        #expect(throws: TripPersistenceError.unresolvedSchedule) {
            try ReviewedWallTimeResolver.resolve(
                displayDate(2026, 10, 4, 2, 15),
                timeZoneIdentifier: "Australia/Lord_Howe",
                displayCalendar: displayCalendar
            )
        }
    }

    private var displayCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        return calendar
    }

    private func displayDate(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int) -> Date {
        guard let date = displayCalendar.date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )) else {
            fatalError("Test wall time could not be constructed")
        }
        return date
    }
}
