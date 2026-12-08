import Foundation
import Testing
@testable import Minder

@MainActor
struct TripTodayProjectionLocaleTests {
    @Test func englishLocalesMatchFoundationForTheSuppliedPresentationAndSourceZones() throws {
        let chicago = try zone("America/Chicago")
        let newYork = try zone("America/New_York")
        let departure = try date(2026, 11, 8, 18, 5, in: chicago)
        let arrival = try date(2026, 11, 8, 21, 20, in: newYork)
        let segment = try flight(
            id: "10000000-0000-0000-0000-000000000001",
            start: departure,
            end: arrival,
            startZone: chicago,
            endZone: newYork
        )

        for localeID in ["en_US", "en_GB"] {
            let locale = Locale(identifier: localeID)
            let calendar = try calendar(locale: locale, timeZone: newYork)
            let selectedDay = try date(2026, 11, 8, 0, 0, in: newYork)
            let projection = try #require(
                TripTodayProjector(calendar: calendar)
                    .items(from: [segment], on: selectedDay)
                    .first(where: { $0.projectionKind == .flightDeparture })
            )

            #expect(projection.localActedOnTime == formatted(departure, locale: locale, timeZone: newYork))
            #expect(projection.sourceActedOnTime == formatted(departure, locale: locale, timeZone: chicago))
            #expect(projection.sourceTimeZoneLabel == (chicago.abbreviation(for: departure) ?? chicago.identifier))

            let formatter = formatter(locale: locale, timeZone: newYork)
            #expect(formatter.string(from: departure) == projection.localActedOnTime)
            #expect(formatter.locale.identifier == locale.identifier)
            #expect(formatter.timeZone.identifier == newYork.identifier)
        }
    }

    @Test func arabicAndHebrewKeepLocaleAndSourceTimeEvidenceNonempty() throws {
        let chicago = try zone("America/Chicago")
        let newYork = try zone("America/New_York")
        let departure = try date(2026, 8, 26, 9, 5, in: chicago)
        let arrival = try date(2026, 8, 26, 12, 15, in: newYork)
        let segment = try flight(
            id: "10000000-0000-0000-0000-000000000002",
            start: departure,
            end: arrival,
            startZone: chicago,
            endZone: newYork
        )

        for localeID in ["ar", "he"] {
            let locale = Locale(identifier: localeID)
            let calendar = try calendar(locale: locale, timeZone: newYork)
            let selectedDay = try date(2026, 8, 26, 0, 0, in: newYork)
            let projection = try #require(
                TripTodayProjector(calendar: calendar)
                    .items(from: [segment], on: selectedDay)
                    .first(where: { $0.projectionKind == .flightDeparture })
            )
            let local = projection.localActedOnTime.trimmingCharacters(in: .whitespacesAndNewlines)
            let source = projection.sourceActedOnTime.trimmingCharacters(in: .whitespacesAndNewlines)
            let sourceLabel = projection.sourceTimeZoneLabel.trimmingCharacters(in: .whitespacesAndNewlines)
            let summary = projection.accessibilitySummary.trimmingCharacters(in: .whitespacesAndNewlines)

            #expect(!local.isEmpty)
            #expect(!source.isEmpty)
            #expect(!sourceLabel.isEmpty)
            #expect(!summary.isEmpty)
            #expect(local == formatted(departure, locale: locale, timeZone: newYork))
            #expect(source == formatted(departure, locale: locale, timeZone: chicago))
            #expect(sourceLabel == (chicago.abbreviation(for: departure) ?? chicago.identifier))
            #expect(summary.contains(local))
            #expect(summary.contains(source))
            #expect(summary.contains(sourceLabel))
        }
    }

    @Test func crossZoneBoundaryPreservesTheDepartureProjectionAndItsExactInstant() throws {
        let chicago = try zone("America/Chicago")
        let losAngeles = try zone("America/Los_Angeles")
        let newYork = try zone("America/New_York")
        let departure = try date(2026, 8, 27, 0, 30, in: chicago)
        let arrival = try date(2026, 8, 27, 4, 0, in: newYork)
        let segmentID = "10000000-0000-0000-0000-000000000003"
        let segment = try flight(
            id: segmentID,
            start: departure,
            end: arrival,
            startZone: chicago,
            endZone: newYork
        )
        let locale = Locale(identifier: "en_GB")
        let calendar = try calendar(locale: locale, timeZone: losAngeles)
        let selectedDay = try date(2026, 8, 27, 0, 0, in: losAngeles)
        let first = TripTodayProjector(calendar: calendar).items(from: [segment], on: selectedDay)
        let second = TripTodayProjector(calendar: calendar).items(from: [segment], on: selectedDay)
        let projection = try #require(first.first(where: { $0.projectionKind == .flightDeparture }))

        #expect(first.map(\.id) == second.map(\.id))
        #expect(projection.id == "\(segmentID.uppercased()):flightDeparture:2026-08-27")
        #expect(projection.projectionKind == .flightDeparture)
        #expect(projection.projectionInstant == departure)
        #expect(projection.projectionEnd == arrival)
        #expect(projection.sourceDayKey == "2026-08-27")
        #expect(projection.localActedOnTime == formatted(departure, locale: locale, timeZone: losAngeles))
        #expect(projection.sourceActedOnTime == formatted(departure, locale: locale, timeZone: chicago))
        #expect(segment.startInstant == departure)
        #expect(segment.endInstant == arrival)
    }

    private func flight(id: String, start: Date, end: Date, startZone: TimeZone, endZone: TimeZone) throws -> TripSegment {
        let segmentID = try #require(UUID(uuidString: id))
        let draft = try TripSegmentDraft(
            review: try review(),
            title: "ORD to EWR",
            startInstant: start,
            endInstant: end,
            startTimeZoneIdentifier: startZone.identifier,
            endTimeZoneIdentifier: endZone.identifier,
            reviewedStartWallTime: "reviewed-start",
            reviewedEndWallTime: "reviewed-end"
        )
        return TripSegment(
            id: segmentID,
            tripID: try #require(UUID(uuidString: "20000000-0000-0000-0000-000000000001")),
            draft: draft,
            sourceReferenceID: try #require(UUID(uuidString: "30000000-0000-0000-0000-000000000001")),
            createdAt: start,
            updatedAt: start
        )
    }

    private func review() throws -> ManualTravelIntakeReview {
        let chicago = try zone("America/Chicago")
        let selectedDay = try date(2026, 8, 25, 0, 0, in: chicago)
        let now = try date(2026, 8, 25, 12, 0, in: chicago)
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661\nORD -> EWR",
            sourceURLText: "https://travel.example.com/exact",
            selectedDay: selectedDay,
            now: now
        )
        guard case .ready(let review) = prepared else {
            throw TripPersistenceError.unresolvedSchedule
        }
        return review
    }

    private func calendar(locale: Locale, timeZone: TimeZone) throws -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = locale
        calendar.timeZone = timeZone
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, in timeZone: TimeZone) throws -> Date {
        let calendar = try calendar(locale: Locale(identifier: "en_US_POSIX"), timeZone: timeZone)
        return try #require(calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)))
    }

    private func zone(_ identifier: String) throws -> TimeZone {
        try #require(TimeZone(identifier: identifier))
    }

    private func formatter(locale: Locale, timeZone: TimeZone) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }

    private func formatted(_ instant: Date, locale: Locale, timeZone: TimeZone) -> String {
        formatter(locale: locale, timeZone: timeZone).string(from: instant)
    }
}
