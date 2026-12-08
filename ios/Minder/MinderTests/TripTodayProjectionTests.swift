import Foundation
import Testing
@testable import Minder

@MainActor
struct TripTodayProjectionTests {
    @Test func overnightFlightProjectsDepartureAndArrivalOnTheirReviewedSourceDays() throws {
        let departure = date(2026, 8, 26, 23, 30, in: "America/Chicago")
        let arrival = date(2026, 8, 27, 2, 0, in: "America/New_York")
        let segment = try flight(id: uuid(201), start: departure, end: arrival)

        let departureItems = TripTodayProjector(calendar: calendar(in: "America/Chicago")).items(
            from: [segment],
            on: date(2026, 8, 26, 0, 0, in: "America/Chicago")
        )
        let arrivalItems = TripTodayProjector(calendar: calendar(in: "America/New_York")).items(
            from: [segment],
            on: date(2026, 8, 27, 0, 0, in: "America/New_York")
        )

        #expect(departureItems.map(\.projectionKind) == [.flightDeparture])
        #expect(arrivalItems.map(\.projectionKind) == [.flightArrival])
        #expect(departureItems[0].id != arrivalItems[0].id)
        #expect(departureItems[0].projectionInstant == departure)
        #expect(arrivalItems[0].projectionInstant == arrival)
        #expect(segment.startInstant == departure)
        #expect(segment.endInstant == arrival)
        #expect(departureItems[0].compactTimingDescription.contains("Departs"))
        #expect(arrivalItems[0].compactTimingDescription.contains("Arrives"))
    }

    @Test func sameNominalDayFlightHasStableDistinctDepartureAndArrivalContexts() throws {
        let segment = try flight(
            id: uuid(202),
            start: date(2026, 8, 26, 9, 0, in: "America/Chicago"),
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let day = date(2026, 8, 26, 0, 0, in: "America/Chicago")
        let first = TripTodayProjector(calendar: calendar(in: "America/Chicago")).items(from: [segment], on: day)
        let second = TripTodayProjector(calendar: calendar(in: "America/Chicago")).items(from: [segment], on: day)

        #expect(first.map(\.projectionKind) == [.flightDeparture, .flightArrival])
        #expect(first.map(\.id) == second.map(\.id))
        #expect(Set(first.map(\.id)).count == 2)
        #expect(first[0].sourceTimeZoneLabel.contains("CDT"))
        #expect(first[1].sourceTimeZoneLabel.contains("EDT"))
    }

    @Test func lodgingUsesTimedCheckInAndCheckOutWithOnlyInteriorDaysAllDay() throws {
        let checkIn = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let checkOut = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let segment = try lodging(id: uuid(203), checkIn: checkIn, checkOut: checkOut)
        let projector = TripTodayProjector(calendar: calendar(in: "America/New_York"))

        let checkInItems = projector.items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/New_York"))
        let stayItems = projector.items(from: [segment], on: date(2026, 8, 27, 0, 0, in: "America/New_York"))
        let checkOutItems = projector.items(from: [segment], on: date(2026, 8, 28, 0, 0, in: "America/New_York"))

        #expect(checkInItems.map(\.projectionKind) == [.lodgingCheckIn])
        #expect(checkInItems[0].isAllDay == false)
        #expect(checkInItems[0].projectionInstant == checkIn)
        #expect(checkInItems[0].compactTimingDescription.contains("Check-in"))
        #expect(stayItems.map(\.projectionKind) == [.lodgingStay])
        #expect(stayItems[0].isAllDay == true)
        #expect(checkOutItems.map(\.projectionKind) == [.lodgingCheckOut])
        #expect(checkOutItems[0].isAllDay == false)
        #expect(checkOutItems[0].projectionInstant == checkOut)
        #expect(checkOutItems[0].compactTimingDescription.contains("Check-out"))
        #expect(!checkOutItems[0].compactTimingDescription.contains("All day"))
    }

    @Test func exactTimeTieKeepsCalendarThenMinderThenTripAndPersonFilterFailsClosed() throws {
        let instant = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(204),
            start: instant,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let calendarActivity = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "family",
                sourceEventIdentifier: "calendar-tie",
                occurrenceStart: instant
            ),
            childName: "Harper",
            emoji: "📅",
            color: .lavender,
            title: "Calendar tie",
            start: instant,
            end: instant.addingTimeInterval(1_800),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: []
        )
        let owned = MinderActivity(
            id: uuid(205),
            title: "Minder tie",
            scheduleKind: .timed,
            start: instant,
            end: instant.addingTimeInterval(1_800),
            people: ["Harper"]
        )
        let day = date(2026, 8, 26, 0, 0, in: "America/Chicago")

        let all = TodayPresentationInput(
            importedActivities: [calendarActivity],
            minderActivities: [owned],
            tripSegments: [segment],
            selectedDay: day,
            selectedPerson: "All",
            referenceDate: day,
            calendar: calendar(in: "America/Chicago")
        ).timeline.activeItems
        #expect(Array(all.prefix(3).map(\.title)) == ["Calendar tie", "Minder tie", "ORD to EWR"])

        let filtered = TodayPresentationInput(
            importedActivities: [calendarActivity],
            minderActivities: [owned],
            tripSegments: [segment],
            selectedDay: day,
            selectedPerson: "Harper",
            referenceDate: day,
            calendar: calendar(in: "America/Chicago")
        ).timeline.activeItems
        #expect(filtered.map(\.title) == ["Calendar tie", "Minder tie"])
        #expect(!filtered.contains { if case .trip = $0 { true } else { false } })
    }

    @Test func sameFlightAcrossReviewedTripAndTwoCalendarsRendersOnceWithAllSources() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(210),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let projection = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let work = flightCalendarActivity(
            id: "work-ua661",
            calendarTitle: "Work calendar",
            title: "Flight UA 661 ORD to EWR",
            start: departure
        )
        let travel = flightCalendarActivity(
            id: "travel-ua661",
            calendarTitle: "Travel calendar",
            title: "Flight UA661 to Newark",
            start: departure.addingTimeInterval(15 * 60)
        )

        let resolution = TodayTravelDuplicateResolver.resolve(
            [.calendar(work), .calendar(travel), .trip(projection)],
            calendar: calendar(in: "America/Chicago")
        )

        #expect(resolution.items.count == 1)
        guard case .trip = resolution.items[0] else {
            Issue.record("Reviewed Trip should be the primary presentation")
            return
        }
        #expect(resolution.sourceCount(for: resolution.items[0]) == 3)
        #expect(resolution.sourceLabels(for: resolution.items[0]) == ["Travel calendar", "Trip", "Work calendar"])
        #expect(TodayTravelDuplicateResolver.isDetectedTravel(resolution.items[0]))
    }

    @Test func disclosureSeparatesMatchingRecordsFromDistinctCalendars() {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let workFirst = flightCalendarActivity(
            id: "work-first",
            calendarTitle: "Work",
            title: "Flight AS 331 ORD to SEA",
            start: departure
        )
        let workSecond = flightCalendarActivity(
            id: "work-second",
            calendarTitle: "Work",
            title: "AS331 ORD → SEA",
            start: departure.addingTimeInterval(5 * 60)
        )
        let family = flightCalendarActivity(
            id: "family",
            calendarTitle: "Family",
            title: "Flight AS 331 ORD to SEA",
            start: departure.addingTimeInterval(10 * 60)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(workFirst), .calendar(workSecond), .calendar(family)])
        let item = try! #require(resolution.items.first)
        let disclosure = try! #require(resolution.duplicateDisclosure(for: item))

        #expect(resolution.matchingRecordCount(for: item) == 3)
        #expect(resolution.distinctSourceCount(for: item) == 2)
        #expect(resolution.distinctCalendarCount(for: item) == 2)
        #expect(disclosure.matchingRecordCount == 3)
        #expect(disclosure.distinctCalendarCount == 2)
        #expect(Set(disclosure.records.map(\.source)) == ["Family", "Work"])
        #expect(TodayTravelDuplicateResolver.requiresAirportReadiness(item))
    }

    @Test func sameCalendarCopiesStillDiscloseTheirSeparateRecords() {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let first = flightCalendarActivity(
            id: "same-calendar-first",
            calendarTitle: "Travel",
            title: "Flight NZ 28 ORD to AKL",
            start: departure
        )
        let second = flightCalendarActivity(
            id: "same-calendar-second",
            calendarTitle: "Travel",
            title: "NZ28 ORD → AKL",
            start: departure.addingTimeInterval(5 * 60)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(first), .calendar(second)])
        let item = try! #require(resolution.items.first)

        #expect(resolution.matchingRecordCount(for: item) == 2)
        #expect(resolution.distinctCalendarCount(for: item) == 1)
        #expect(resolution.duplicateDisclosure(for: item)?.records.count == 2)
    }

    @Test func reviewedDisplayPreferenceCanSeparateAndRecombineWithoutChangingRecords() {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let work = flightCalendarActivity(
            id: "preference-work",
            calendarTitle: "Work",
            title: "Flight AS 331 ORD to SEA",
            start: departure
        )
        let family = flightCalendarActivity(
            id: "preference-family",
            calendarTitle: "Family",
            title: "AS331 ORD → SEA",
            start: departure.addingTimeInterval(5 * 60)
        )
        let combined = TodayTravelDuplicateResolver.resolve([.calendar(work), .calendar(family)])
        let primary = try! #require(combined.items.first)
        let disclosure = try! #require(combined.duplicateDisclosure(for: primary))

        let separated = combined.applyingDisplayPreferences([disclosure.id: .separate])
        #expect(separated.items.count == 2)
        #expect(separated.items.allSatisfy { separated.members(for: $0).count == 1 })
        #expect(separated.items.allSatisfy { separated.duplicateDisclosure(for: $0)?.id == disclosure.id })

        let recombined = combined.applyingDisplayPreferences([disclosure.id: .combined])
        let recombinedPrimary = try! #require(recombined.items.first)
        #expect(recombined.items.count == 1)
        #expect(recombined.members(for: recombinedPrimary).count == 2)
    }

    @Test func providerNeutralFlightDesignatorsCoalesceWithoutACarrierAllowlist() {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let examples = [
            "Flight DL 1482 ORD to ATL",
            "WN204 ORD → DEN",
            "B6 611 ORD to JFK",
            "BA 294 ORD to LHR",
            "LH431 ORD to FRA",
            "AC 508 ORD to YYZ",
            "EK236 ORD to DXB",
            "SQ12 ORD to SIN",
            "Flight SWA 123 ORD to DEN"
        ]

        for (index, title) in examples.enumerated() {
            let work = flightCalendarActivity(
                id: "provider-work-\(index)",
                calendarTitle: "Work",
                title: title,
                start: departure
            )
            let family = flightCalendarActivity(
                id: "provider-family-\(index)",
                calendarTitle: "Family",
                title: title.replacingOccurrences(of: "Flight ", with: ""),
                start: departure.addingTimeInterval(10 * 60)
            )
            let resolution = TodayTravelDuplicateResolver.resolve([.calendar(work), .calendar(family)])

            #expect(resolution.items.count == 1, "Expected provider-neutral match for \(title)")
            #expect(resolution.sourceCount(for: resolution.items[0]) == 2)
            #expect(TodayTravelDuplicateResolver.isDetectedTravel(resolution.items[0]))
        }
    }

    @Test func flightLikeCodesWithoutTravelContextDoNotBecomeTravel() {
        let start = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let first = flightCalendarActivity(
            id: "project-ab123-work",
            calendarTitle: "Work",
            title: "AB123 project review",
            start: start,
            locationName: nil
        )
        let second = flightCalendarActivity(
            id: "project-ab123-family",
            calendarTitle: "Family",
            title: "AB123 project review to planning",
            start: start,
            locationName: nil
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(first), .calendar(second)])

        #expect(resolution.items.count == 2)
        #expect(!TodayTravelDuplicateResolver.isDetectedTravel(.calendar(first)))
    }

    @Test func opaqueExactFlightCodeWithoutTravelEvidenceDoesNotBecomeTravel() {
        let start = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let opaqueCode = flightCalendarActivity(
            id: "opaque-ab123",
            calendarTitle: "Work",
            title: "AB123",
            start: start,
            locationName: nil
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(opaqueCode)])

        #expect(resolution.items.count == 1)
        #expect(!TodayTravelDuplicateResolver.isDetectedTravel(.calendar(opaqueCode)))
    }

    @Test func sameFlightNumberWithDifferentKnownRoutesOrLegsNeverCoalesces() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(214),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let reviewed = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let differentRoute = flightCalendarActivity(
            id: "ua661-ord-atl",
            calendarTitle: "Work",
            title: "Flight UA 661 ORD to ATL",
            start: departure
        )
        let laterLeg = flightCalendarActivity(
            id: "ua661-ewr-bos",
            calendarTitle: "Travel",
            title: "Flight UA 661 EWR to BOS",
            start: departure.addingTimeInterval(45 * 60)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .trip(reviewed), .calendar(differentRoute), .calendar(laterLeg)
        ])

        #expect(resolution.items.count == 3)
    }

    @Test func unknownRouteCalendarFlightOnlyJoinsReviewedRouteWithTightTravelEvidence() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(215),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let reviewed = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let closeTravelCopy = flightCalendarActivity(
            id: "ua661-close-unknown-route",
            calendarTitle: "Family",
            title: "Flight UA 661",
            start: departure.addingTimeInterval(60 * 60),
            locationName: nil
        )
        let distantTravelCopy = flightCalendarActivity(
            id: "ua661-distant-unknown-route",
            calendarTitle: "Work",
            title: "Flight UA 661",
            start: departure.addingTimeInterval(2 * 60 * 60),
            locationName: nil
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .trip(reviewed), .calendar(closeTravelCopy), .calendar(distantTravelCopy)
        ])

        #expect(resolution.items.count == 2)
        #expect(resolution.sourceCount(for: resolution.items.first { item in
            if case .trip = item { return true }
            return false
        }!) == 2)
    }

    @Test func notesAndGenericRouteProseCannotSupplyCalendarFlightRouteAuthority() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(216),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let reviewed = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let staleNotes = flightCalendarActivity(
            id: "ua661-stale-notes",
            calendarTitle: "Work",
            title: "Flight UA 661",
            start: departure.addingTimeInterval(30 * 60),
            locationName: nil,
            notes: ["Previous itinerary: LAX -> SFO", "SAM to BOB"]
        )
        let genericRouteOnlyLocation = flightCalendarActivity(
            id: "ua661-generic-location",
            calendarTitle: "Family",
            title: "Flight UA 661",
            start: departure.addingTimeInterval(45 * 60),
            locationName: "SAM to BOB"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .trip(reviewed), .calendar(staleNotes), .calendar(genericRouteOnlyLocation)
        ])

        #expect(resolution.items.count == 2)
        let reviewedPrimary = try #require(resolution.items.first { item in
            if case .trip = item { return true }
            return false
        })
        #expect(resolution.sourceCount(for: reviewedPrimary) == 2)
    }

    @Test func exactRouteOnlyLocationBindsToExplicitFlightTitle() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(217),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let reviewed = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let calendarCopy = flightCalendarActivity(
            id: "ua661-route-location",
            calendarTitle: "Travel",
            title: "Flight UA 661",
            start: departure.addingTimeInterval(2 * 60 * 60),
            locationName: "ORD -> EWR"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.trip(reviewed), .calendar(calendarCopy)])

        #expect(resolution.items.count == 1)
        #expect(resolution.sourceCount(for: resolution.items[0]) == 2)
    }

    @Test func reviewedLodgingAndSharedCalendarReservationsRenderOnceWithAllSources() throws {
        let checkIn = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let checkOut = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let segment = try lodging(id: uuid(213), checkIn: checkIn, checkOut: checkOut)
        let projection = try #require(
            TripTodayProjector(calendar: calendar(in: "America/New_York"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/New_York"))
                .first(where: { $0.projectionKind == .lodgingCheckIn })
        )
        let allDayStart = date(2026, 8, 26, 0, 0, in: "America/New_York")
        let allDayEnd = date(2026, 8, 29, 0, 0, in: "America/New_York")
        let work = lodgingCalendarActivity(
            id: "example-hotel-work",
            calendarTitle: "Work",
            title: "Example Harbor Hotel reservation",
            start: allDayStart,
            end: allDayEnd,
            isAllDay: true
        )
        let family = lodgingCalendarActivity(
            id: "example-hotel-family",
            calendarTitle: "Family",
            title: "Hotel: Example Harbor Hotel",
            start: checkIn,
            end: checkOut
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .calendar(work),
            .calendar(family),
            .trip(projection)
        ])

        #expect(resolution.items.count == 1)
        guard case .trip = resolution.items[0] else {
            Issue.record("Reviewed lodging should be the primary presentation")
            return
        }
        #expect(resolution.sourceCount(for: resolution.items[0]) == 3)
        #expect(resolution.sourceLabels(for: resolution.items[0]) == ["Family", "Trip", "Work"])
        #expect(TodayTravelDuplicateResolver.isDetectedTravel(.calendar(work)))
        #expect(!TodayTravelDuplicateResolver.requiresAirportReadiness(resolution.items[0]))
        #expect(resolution.duplicateDisclosure(for: resolution.items[0])?.kind == .lodging)
    }

    @Test func differentHotelOrNonOverlappingStayNeverCoalesces() {
        let firstStart = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let firstEnd = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let anotherProperty = lodgingCalendarActivity(
            id: "another-property",
            calendarTitle: "Work",
            title: "Another Hotel reservation",
            start: firstStart,
            end: firstEnd
        )
        let example = lodgingCalendarActivity(
            id: "example-property",
            calendarTitle: "Family",
            title: "Example Harbor Hotel reservation",
            start: firstStart,
            end: firstEnd
        )
        let laterExample = lodgingCalendarActivity(
            id: "later-example-property",
            calendarTitle: "Travel",
            title: "Example Harbor Hotel reservation",
            start: firstStart.addingTimeInterval(7 * 86_400),
            end: firstEnd.addingTimeInterval(7 * 86_400)
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .calendar(anotherProperty),
            .calendar(example),
            .calendar(laterExample)
        ])

        #expect(resolution.items.count == 3)
    }

    @Test func sharedLodgingBrandOrPropertySubsetAtDifferentAddressesNeverCoalesces() {
        let start = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let end = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let holidayDowntown = lodgingCalendarActivity(
            id: "holiday-downtown",
            calendarTitle: "Work",
            title: "Holiday Inn reservation",
            start: start,
            end: end,
            address: "101 First Avenue, New York, NY"
        )
        let holidayAirport = lodgingCalendarActivity(
            id: "holiday-airport",
            calendarTitle: "Family",
            title: "Holiday Inn reservation",
            start: start,
            end: end,
            address: "500 Airport Road, Newark, NJ"
        )
        let westin = lodgingCalendarActivity(
            id: "westin-new-york",
            calendarTitle: "Travel",
            title: "Westin New York reservation",
            start: start,
            end: end,
            address: "200 Park Avenue, New York, NY"
        )
        let westinTimesSquare = lodgingCalendarActivity(
            id: "westin-times-square",
            calendarTitle: "Personal",
            title: "Westin New York Times Square reservation",
            start: start,
            end: end,
            address: "270 West 43rd Street, New York, NY"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([
            .calendar(holidayDowntown),
            .calendar(holidayAirport),
            .calendar(westin),
            .calendar(westinTimesSquare)
        ])

        #expect(resolution.items.count == 4)
    }

    @Test func exactAddressCanCoalesceShortLodgingBrandAcrossSelectedCalendars() {
        let start = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let end = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let work = lodgingCalendarActivity(
            id: "hilton-work",
            calendarTitle: "Work",
            title: "Hilton Hotel reservation",
            start: start,
            end: end,
            address: "1335 Avenue of the Americas, New York, NY"
        )
        let family = lodgingCalendarActivity(
            id: "hilton-family",
            calendarTitle: "Family",
            title: "Hilton booking",
            start: start,
            end: end,
            address: "1335 Avenue of the Americas, New York, NY"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(work), .calendar(family)])

        #expect(resolution.items.count == 1)
        #expect(resolution.sourceCount(for: resolution.items[0]) == 2)
    }

    @Test func sameAddressCannotOverrideContradictoryNamedProperties() {
        let start = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let end = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let hotel = lodgingCalendarActivity(
            id: "harbor-hotel",
            calendarTitle: "Work",
            title: "Example Harbor Hotel reservation",
            start: start,
            end: end,
            address: "1 Harbor Plaza, New York, NY"
        )
        let apartment = lodgingCalendarActivity(
            id: "harbor-apartment",
            calendarTitle: "Family",
            title: "Harbor Residence booking",
            start: start,
            end: end,
            address: "1 Harbor Plaza, New York, NY"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(hotel), .calendar(apartment)])

        #expect(resolution.items.count == 2)
        #expect(resolution.items.allSatisfy { resolution.duplicateDisclosure(for: $0) == nil })
    }

    @Test func sameAddressWithDifferentLodgingTypesNeverCoalesces() {
        let start = date(2026, 8, 26, 15, 0, in: "America/New_York")
        let end = date(2026, 8, 28, 11, 0, in: "America/New_York")
        let courtyardInn = lodgingCalendarActivity(
            id: "courtyard-inn",
            calendarTitle: "Work",
            title: "Courtyard Inn reservation",
            start: start,
            end: end,
            address: "1 Harbor Plaza, New York, NY"
        )
        let courtyardHotel = lodgingCalendarActivity(
            id: "courtyard-hotel",
            calendarTitle: "Family",
            title: "Courtyard Hotel reservation",
            start: start,
            end: end,
            address: "1 Harbor Plaza, New York, NY"
        )

        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(courtyardInn), .calendar(courtyardHotel)])

        #expect(resolution.items.count == 2)
    }

    @Test func coalescedTripKeepsTheCalendarTravelGuidanceDestination() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(211),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let projection = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let calendarActivity = flightCalendarActivity(
            id: "calendar-ua661",
            calendarTitle: "Travel",
            title: "Flight UA 661 ORD to EWR",
            start: departure,
            exactDestination: ExactDestination(
                name: "O'Hare International Airport",
                displayAddress: "10000 W O'Hare Ave, Chicago, IL",
                latitude: 41.9742,
                longitude: -87.9073
            )
        )

        let resolution = TodayTravelDuplicateResolver.resolve(
            [.calendar(calendarActivity), .trip(projection)],
            calendar: calendar(in: "America/Chicago")
        )
        let primary = try #require(resolution.items.first)

        guard case .trip = primary else {
            Issue.record("Reviewed Trip should remain the primary presentation")
            return
        }
        #expect(resolution.travelGuidanceActivity(for: primary) == calendarActivity)
        #expect(resolution.travelGuidanceActivity(for: primary)?.exactDestination == calendarActivity.exactDestination)
    }

    @Test func differentFlightAndNonTravelTitlesAreNeverCoalesced() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let first = flightCalendarActivity(
            id: "ua661",
            calendarTitle: "Work",
            title: "UA 661 ORD to EWR",
            start: departure
        )
        let second = flightCalendarActivity(
            id: "ua662",
            calendarTitle: "Travel",
            title: "UA 662 ORD to EWR",
            start: departure
        )
        let meeting = flightCalendarActivity(
            id: "meeting",
            calendarTitle: "Work",
            title: "Travel planning",
            start: departure
        )

        let resolution = TodayTravelDuplicateResolver.resolve(
            [.calendar(first), .calendar(second), .calendar(meeting)],
            calendar: calendar(in: "America/Chicago")
        )
        #expect(resolution.items.count == 3)
        #expect(!TodayTravelDuplicateResolver.isDetectedTravel(.calendar(meeting)))
    }

    @Test func crossSourceFlightMatchUsesAbsoluteInstantNotCurrentCalendarDay() throws {
        let departure = date(2026, 8, 26, 23, 30, in: "America/Chicago")
        let segment = try flight(
            id: uuid(211),
            start: departure,
            end: date(2026, 8, 27, 2, 0, in: "America/New_York")
        )
        let projection = try #require(
            TripTodayProjector(calendar: calendar(in: "America/Chicago"))
                .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
                .first(where: { $0.projectionKind == .flightDeparture })
        )
        let calendarCopy = flightCalendarActivity(
            id: "ua661-calendar-eastern-day",
            calendarTitle: "Travel calendar",
            title: "Flight UA 661 to Newark",
            start: departure.addingTimeInterval(20 * 60)
        )

        let resolution = TodayTravelDuplicateResolver.resolve(
            [.calendar(calendarCopy), .trip(projection)],
            calendar: calendar(in: "America/Los_Angeles")
        )

        #expect(resolution.items.count == 1)
        #expect(resolution.sourceCount(for: resolution.items[0]) == 2)
    }

    @Test func sameFlightOnDifferentDayAndArrivalProjectionStayDistinct() throws {
        let departure = date(2026, 8, 26, 9, 0, in: "America/Chicago")
        let segment = try flight(
            id: uuid(212),
            start: departure,
            end: date(2026, 8, 26, 12, 0, in: "America/New_York")
        )
        let projections = TripTodayProjector(calendar: calendar(in: "America/Chicago"))
            .items(from: [segment], on: date(2026, 8, 26, 0, 0, in: "America/Chicago"))
        let departureProjection = try #require(projections.first(where: { $0.projectionKind == .flightDeparture }))
        let arrivalProjection = try #require(projections.first(where: { $0.projectionKind == .flightArrival }))
        let nextDayCopy = flightCalendarActivity(
            id: "ua661-next-day",
            calendarTitle: "Travel calendar",
            title: "Flight UA 661 to Newark",
            start: departure.addingTimeInterval(24 * 3_600)
        )

        let resolution = TodayTravelDuplicateResolver.resolve(
            [.trip(departureProjection), .trip(arrivalProjection), .calendar(nextDayCopy)]
        )

        #expect(resolution.items.count == 3)
        #expect(resolution.items.contains { item in
            if case .trip(let projection) = item {
                return projection.id == arrivalProjection.id && projection.projectionKind == .flightArrival
            }
            return false
        })
    }

    private func flight(id: UUID, start: Date, end: Date) throws -> TripSegment {
        let draft = try TripSegmentDraft(
            review: review(text: "United\nFlight UA 661\nORD -> EWR"),
            title: "ORD to EWR",
            startInstant: start,
            endInstant: end,
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-26 23:30",
            reviewedEndWallTime: "2026-08-27 02:00"
        )
        return TripSegment(
            id: id,
            tripID: uuid(299),
            draft: draft,
            sourceReferenceID: uuid(298),
            createdAt: start,
            updatedAt: start
        )
    }

    private func lodging(id: UUID, checkIn: Date, checkOut: Date) throws -> TripSegment {
        let draft = try TripSegmentDraft(
            review: review(text: "Example Harbor\nHotel: Example Harbor Hotel\nCheck-in: Aug 26, 2026\nCheck-out: Aug 28, 2026"),
            title: "Example Harbor Hotel",
            startInstant: checkIn,
            endInstant: checkOut,
            startTimeZoneIdentifier: "America/New_York",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-26 15:00",
            reviewedEndWallTime: "2026-08-28 11:00"
        )
        return TripSegment(
            id: id,
            tripID: uuid(297),
            draft: draft,
            sourceReferenceID: uuid(296),
            createdAt: checkIn,
            updatedAt: checkIn
        )
    }

    private func flightCalendarActivity(
        id: String,
        calendarTitle: String,
        title: String,
        start: Date,
        locationName: String? = "ORD → EWR",
        exactDestination: ExactDestination? = nil,
        notes: [String] = []
    ) -> ActivityOccurrence {
        ActivityOccurrence(
            id: .init(
                calendarIdentifier: calendarTitle,
                sourceEventIdentifier: id,
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "✈️",
            color: .lavender,
            title: title,
            start: start,
            end: start.addingTimeInterval(3 * 3_600),
            locationName: locationName,
            locationAddress: nil,
            packingItems: [],
            notes: notes,
            sourceCalendarTitle: calendarTitle,
            exactDestination: exactDestination
        )
    }

    private func lodgingCalendarActivity(
        id: String,
        calendarTitle: String,
        title: String,
        start: Date,
        end: Date,
        isAllDay: Bool = false,
        address: String? = nil
    ) -> ActivityOccurrence {
        ActivityOccurrence(
            id: .init(
                calendarIdentifier: calendarTitle,
                sourceEventIdentifier: id,
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "🏨",
            color: .lavender,
            title: title,
            start: start,
            end: end,
            locationName: title,
            locationAddress: address,
            packingItems: [],
            notes: ["Check-in reservation"],
            sourceCalendarTitle: calendarTitle,
            isAllDay: isAllDay
        )
    }

    private func review(text: String) throws -> ManualTravelIntakeReview {
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: text,
            sourceURLText: "https://travel.example.com/exact",
            selectedDay: date(2026, 8, 25, 0, 0, in: "America/Chicago"),
            now: date(2026, 8, 25, 12, 0, in: "America/Chicago")
        )
        guard case .ready(let review) = prepared else {
            throw TripPersistenceError.unresolvedSchedule
        }
        return review
    }

    private func calendar(in identifier: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: identifier) ?? .current
        return calendar
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int, in identifier: String) -> Date {
        guard let date = calendar(in: identifier).date(from: DateComponents(
            year: year,
            month: month,
            day: day,
            hour: hour,
            minute: minute
        )) else {
            fatalError("Test date could not be constructed")
        }
        return date
    }

    private func uuid(_ suffix: Int) -> UUID {
        let number = String(suffix)
        let tail = String(repeating: "0", count: max(0, 12 - number.count)) + number
        guard let id = UUID(uuidString: "00000000-0000-0000-0000-\(tail)") else {
            fatalError("Test UUID could not be constructed")
        }
        return id
    }
}
