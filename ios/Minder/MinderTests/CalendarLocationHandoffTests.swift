import Foundation
import Testing
@testable import Minder

struct CalendarLocationHandoffTests {
    private let date = Date(timeIntervalSince1970: 1_725_000_000)
    private let zoom = URL(string: "https://zoom.us/j/5551112222")!
    private let meet = URL(string: "https://meet.google.com/abc-defg-hij")!
    private let teams = URL(string: "https://teams.microsoft.com/l/meetup-join/19%3ameeting")!

    private let address = "1601 Barton Springs Rd, Austin, TX 78704"

    /// Device, 2026-09-22: a conference-room location sent Maps to
    /// "8 Armadillo Rd". Without a reviewed map place, a room or venue name gets
    /// no Directions; Choose map place is the route for those.
    @Test func roomNameWithoutAnAddressGetsNoDirections() {
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: "Austin-8-Violet Crown (150)",
                exactDestination: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: "Austin-8-Armadillo (824) (10) [Google Meet]",
                exactDestination: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: nil,
                locationName: "Austin-8-Violet Crown (150)"
            ) == nil
        )
    }

    @Test func recognizedStreetAddressOpensAppleMapsDirections() throws {
        let handoff = try #require(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: "Zilker Park, \(address)",
                exactDestination: nil
            )
        )
        guard case .directions(let url) = handoff else {
            Issue.record("Expected maps directions for a street address")
            return
        }
        #expect(url.host == "maps.apple.com")
        let daddr = try #require(queryValue(url, name: "daddr"))
        #expect(daddr.contains("1601 Barton Springs Rd"))
        #expect(!daddr.contains("Zilker Park"))
    }

    /// Nino, 2026-09-22: a Meet or Zoom link in the event notes becomes Join;
    /// any other link in the notes is ignored.
    @Test func knownMeetingLinkInNotesBecomesJoin() throws {
        let notes = """
        Agenda: https://docs.example.com/agenda
        Join with Google Meet: https://meet.google.com/abc-defg-hij
        """
        let conference = try #require(CalendarLocationHandoffResolver.conferenceURL(inNotes: notes))
        #expect(conference == meet)
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: nil,
                locationName: "Austin-8-Armadillo (824) (10) [Google Meet]",
                conferenceURL: conference
            ) == .join(meet)
        )
    }

    @Test func otherLinksInNotesAreNotAJoin() {
        #expect(CalendarLocationHandoffResolver.conferenceURL(inNotes: "Slides: https://docs.example.com/deck") == nil)
        #expect(CalendarLocationHandoffResolver.conferenceURL(inNotes: "fake https://meet.google.com.evil.example/x") == nil)
        #expect(CalendarLocationHandoffResolver.conferenceURL(inNotes: nil) == nil)
        #expect(CalendarLocationHandoffResolver.conferenceURL(inNotes: "https://acme.zoom.us/j/123") == URL(string: "https://acme.zoom.us/j/123"))
    }

    @Test func eventURLStillWinsOverANotesMeetingLink() {
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: zoom,
                locationName: nil,
                conferenceURL: meet
            ) == .join(zoom)
        )
    }

    @Test func exactCoordinatesPreferMapsPinOverPlaceName() throws {
        let destination = ExactDestination(
            name: "Violet Crown",
            displayAddress: "Austin-8-Violet Crown (150)",
            latitude: 30.2672,
            longitude: -97.7431
        )
        let handoff = try #require(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: "Austin-8-Violet Crown (150)",
                exactDestination: destination
            )
        )
        guard case .directions(let url) = handoff else {
            Issue.record("Expected maps directions for a geocoded place")
            return
        }
        #expect(queryValue(url, name: "daddr") == "30.2672,-97.7431")
    }

    @Test func zoomLocationOpensZoomAndDoesNotDuplicateJoin() throws {
        let handoff = try #require(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: zoom.absoluteString,
                exactDestination: nil
            )
        )
        #expect(handoff == .join(zoom))
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: zoom,
                locationName: zoom.absoluteString
            ) == nil
        )
        #expect(CalendarLocationHandoffResolver.displayName(for: zoom) == "Zoom")
    }

    @Test func googleMeetAndTeamsLocationOpenTheirApps() {
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: meet.absoluteString,
                exactDestination: nil
            ) == .join(meet)
        )
        #expect(CalendarLocationHandoffResolver.displayName(for: meet) == "Google Meet")
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: teams.absoluteString,
                exactDestination: nil
            ) == .join(teams)
        )
        #expect(CalendarLocationHandoffResolver.displayName(for: teams) == "Microsoft Teams")
    }

    @Test func addressPlusEventURLKeepsMapsOnLocationAndJoinOnTheURL() throws {
        let location = try #require(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: address,
                exactDestination: nil
            )
        )
        let join = try #require(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: zoom,
                locationName: address
            )
        )
        guard case .directions = location else {
            Issue.record("Expected maps for the street address")
            return
        }
        #expect(join == .join(zoom))
    }

    @Test func mixedAddressAndMeetingLinkInLocationSplitsDirectionsAndJoin() throws {
        let locationText = "\(address) \(zoom.absoluteString)"
        let location = try #require(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: locationText,
                exactDestination: nil
            )
        )
        let join = try #require(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: nil,
                locationName: locationText
            )
        )
        guard case .directions(let mapsURL) = location else {
            Issue.record("Expected maps for the address part")
            return
        }
        #expect(queryValue(mapsURL, name: "daddr")?.contains("1601 Barton Springs Rd") == true)
        #expect(join == .join(zoom))

    }

    @Test func roomNameWithMeetingLinkStillJoinsWithoutDirections() {
        let locationText = "Austin-8-Violet Crown (150) \(zoom.absoluteString)"
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: locationText,
                exactDestination: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: nil,
                locationName: locationText
            ) == .join(zoom)
        )
    }

    @Test func javascriptAndMissingFactsFailClosed() {
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: "javascript:alert(1)",
                exactDestination: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: URL(string: "javascript:alert(1)"),
                locationName: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.locationHandoff(
                locationName: nil,
                exactDestination: nil
            ) == nil
        )
        #expect(
            CalendarLocationHandoffResolver.joinHandoff(
                sourceURL: nil,
                locationName: nil
            ) == nil
        )
    }

    @Test func mapperCopiesEventURLOntoTheOccurrence() {
        let snapshot = CalendarEventSnapshot(
            calendarIdentifier: "work",
            calendarTitle: "Work",
            calendarItemIdentifier: "all-hands",
            title: "Global All Hands",
            start: date,
            end: date.addingTimeInterval(3_600),
            originalOccurrenceStart: nil,
            location: "Austin-8-Violet Crown (150)",
            isAllDay: false,
            isCanceled: false,
            sourceURL: zoom
        )
        let occurrence = CalendarOccurrenceMapper.occurrence(from: snapshot)
        #expect(occurrence.sourceURL == zoom)
        #expect(occurrence.locationName == "Austin-8-Violet Crown (150)")
    }

    @Test func importedDetailsMakeLocationAndJoinActionableFromSourceFacts() throws {
        let activity = occurrence(
            location: "Austin-8-Violet Crown (150)",
            sourceURL: zoom
        )
        let presentation = ActivityDetailPresentation(imported: activity, now: date)
        let location = try #require(presentation.calendarFacts.first { $0.label == "Location" })
        let join = try #require(presentation.calendarFacts.first { $0.label == "Join" })
        // A room name is shown but not handed to Maps (no recognized address).
        #expect(location.handoff == nil)
        #expect(location.value == "Austin-8-Violet Crown (150)")
        #expect(join.handoff == .join(zoom))
        #expect(join.value == "Zoom")
    }

    /// Nino, 2026-09-22: once the occurrence ends, Join goes away; a recurring
    /// meeting's link would otherwise open the next occurrence.
    @Test func joinDisappearsOnceTheOccurrenceHasEnded() {
        let activity = occurrence(location: "Austin-8-Violet Crown (150)", sourceURL: zoom)
        let during = ActivityDetailPresentation(imported: activity, now: date.addingTimeInterval(1_800))
        let after = ActivityDetailPresentation(imported: activity, now: date.addingTimeInterval(3_601))
        #expect(during.calendarFacts.contains { $0.label == "Join" })
        #expect(!after.calendarFacts.contains { $0.label == "Join" })
    }

    @Test func importedMeetingLocationDoesNotAddASecondJoinRow() throws {
        let activity = occurrence(location: zoom.absoluteString, sourceURL: zoom)
        let presentation = ActivityDetailPresentation(imported: activity, now: date)
        let location = try #require(presentation.calendarFacts.first { $0.label == "Location" })
        #expect(location.handoff == .join(zoom))
        #expect(!presentation.calendarFacts.contains { $0.label == "Join" })
    }

    @Test func minderOwnedAddressOpensMapsAndEmptyLocationDoesNot() throws {
        let withPlace = MinderActivity(
            title: "Dentist",
            scheduleKind: .timed,
            start: date,
            end: date.addingTimeInterval(3_600),
            locationName: "Main Street Dental, 200 Main St, Springfield, IL 62701"
        )
        let empty = MinderActivity(title: "Call school", scheduleKind: .task)
        let placeFact = try #require(
            ActivityDetailPresentation(minder: withPlace).minderFacts.first { $0.label == "Location" }
        )
        let emptyFact = try #require(
            ActivityDetailPresentation(minder: empty).minderFacts.first { $0.label == "Location" }
        )
        guard case .directions = placeFact.handoff else {
            Issue.record("Minder location should launch Maps")
            return
        }
        #expect(emptyFact.handoff == nil)
    }

    private func occurrence(location: String?, sourceURL: URL?) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "work",
                sourceEventIdentifier: "all-hands",
                occurrenceStart: date
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: "Global All Hands",
            start: date,
            end: date.addingTimeInterval(3_600),
            locationName: location,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Work",
            sourceURL: sourceURL
        )
    }

    private func queryValue(_ url: URL, name: String) -> String? {
        URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?
            .first { $0.name == name }?
            .value
    }
}
