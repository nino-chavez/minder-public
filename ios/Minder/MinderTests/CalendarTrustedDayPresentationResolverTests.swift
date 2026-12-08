import Foundation
import Testing
@testable import Minder

@MainActor
struct CalendarTrustedDayPresentationResolverTests {
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func suppliesTheSameAppearanceAndReviewedDestinationLegacyTodayUses() {
        let raw = event()
        let appearance = ActivityAppearanceSnapshot(
            stableKey: ActivityAppearanceIdentity(calendarIdentifier: raw.calendarIdentifier, sourceEventIdentifier: raw.calendarItemIdentifier).stableKey,
            calendarIdentifier: raw.calendarIdentifier,
            sourceEventIdentifier: raw.calendarItemIdentifier,
            emoji: "✈️",
            color: .sky,
            updatedAt: day
        )
        let destination = ExactDestination(name: "Airport", displayAddress: "1 Airport Way", latitude: 41.9, longitude: -87.9)
        var legacy = CalendarOccurrenceMapper.occurrence(from: raw)
        legacy.sourceAttentionRole = .reference
        legacy = ActivityAppearanceStore.apply(appearance, to: legacy)
        legacy.exactDestination = destination
        let reviewed = CalendarTrustedDayPresentationResolver.ReviewedDestination(
            ReviewedCalendarDestination(activity: CalendarOccurrenceMapper.occurrence(from: raw), destination: destination, updatedAt: day)
        )

        let result = CalendarTrustedDayPresentationResolver.resolve(
            rawEventSnapshots: [raw],
            legacyOccurrences: [legacy],
            appearanceSnapshots: [appearance],
            reviewedDestinations: [reviewed]
        )

        let resolved = try! #require(result?.first)
        #expect(resolved.occurrence == legacy)
        #expect(resolved.appearance == appearance)
        #expect(resolved.reviewedDestination?.destination == destination)
    }

    @Test func failsClosedForMissingChangedDuplicateOrUnboundState() {
        let raw = event()
        let legacy = CalendarOccurrenceMapper.occurrence(from: raw)
        let changed = event(title: "Changed")
        let reviewRecord = ReviewedCalendarDestination(
            activity: CalendarOccurrenceMapper.occurrence(from: raw),
            destination: .init(name: "Airport", displayAddress: nil, latitude: 41.9, longitude: -87.9),
            updatedAt: day
        )
        let duplicate = CalendarTrustedDayPresentationResolver.ReviewedDestination(reviewRecord)

        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [], appearanceSnapshots: [], reviewedDestinations: []) == nil)
        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [CalendarOccurrenceMapper.occurrence(from: changed)], appearanceSnapshots: [], reviewedDestinations: []) == nil)
        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [legacy], appearanceSnapshots: [], reviewedDestinations: [duplicate, duplicate]) == nil)
        reviewRecord.sourceLocationFingerprint = "wrong"
        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [legacy], appearanceSnapshots: [], reviewedDestinations: [duplicate]) == nil)
    }

    @Test func failsClosedForDuplicateRawOrAppearanceAndExtraLegacyState() {
        let raw = event()
        let legacy = CalendarOccurrenceMapper.occurrence(from: raw)
        let appearance = ActivityAppearanceSnapshot(
            stableKey: ActivityAppearanceIdentity(activity: legacy).stableKey,
            calendarIdentifier: raw.calendarIdentifier,
            sourceEventIdentifier: raw.calendarItemIdentifier,
            emoji: "✈️",
            color: .sky,
            updatedAt: day
        )
        let extraLegacy = CalendarOccurrenceMapper.occurrence(from: event(id: "extra-event"))

        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw, raw], legacyOccurrences: [legacy], appearanceSnapshots: [], reviewedDestinations: []) == nil)
        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [legacy], appearanceSnapshots: [appearance, appearance], reviewedDestinations: []) == nil)
        #expect(CalendarTrustedDayPresentationResolver.resolve(rawEventSnapshots: [raw], legacyOccurrences: [legacy, extraLegacy], appearanceSnapshots: [], reviewedDestinations: []) == nil)
    }

    private func event(id: String = "event", title: String = "Flight") -> CalendarEventSnapshot {
        .init(
            calendarIdentifier: "work",
            calendarTitle: "Work",
            calendarItemIdentifier: id,
            title: title,
            start: day.addingTimeInterval(3_600),
            end: day.addingTimeInterval(7_200),
            originalOccurrenceStart: nil,
            location: "Terminal",
            isAllDay: false,
            isCanceled: false
        )
    }
}
