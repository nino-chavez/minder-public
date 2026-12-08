import Foundation
import Testing
@testable import Minder

@MainActor
struct CalendarTrustedDayRecordMapperTests {
    private let calendar = Calendar(identifier: .gregorian)
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func mapsOneRawCalendarReadToOneExactEvidenceBoundRecord() {
        let choice = calendarChoice("work")
        let event = snapshot(calendar: choice, title: "Planning")
        let evidence = CalendarSourceAdapter(
            calendar: choice,
            permissionState: .authorized,
            readState: .current([event]),
            lastSuccessfulObservationAt: day
        ).readSource(at: day).evidence

        let records = CalendarTrustedDayRecordMapper.records(
            rawEventSnapshots: [event],
            evidence: evidence,
            calendar: choice,
            attentionRole: .reference,
            day: day,
            dayCalendar: calendar,
            resolvedPresentationOccurrences: [resolved(event, attentionRole: .reference)]
        )

        #expect(records?.count == 1)
        #expect(records?.first?.evidenceID == evidence.first?.id)
        #expect(records?.first?.item.attentionRole == .reference)
    }

    @Test func rejectsCanceledWrongDayAndMismatchedEvidence() {
        let choice = calendarChoice("work")
        let event = snapshot(calendar: choice, title: "Planning")
        let adapter = CalendarSourceAdapter(
            calendar: choice,
            permissionState: .authorized,
            readState: .current([event]),
            lastSuccessfulObservationAt: day
        )
        let evidence = adapter.readSource(at: day).evidence
        var canceled = event
        canceled = CalendarEventSnapshot(
            calendarIdentifier: event.calendarIdentifier,
            calendarTitle: event.calendarTitle,
            calendarItemIdentifier: event.calendarItemIdentifier,
            title: event.title,
            start: event.start,
            end: event.end,
            originalOccurrenceStart: event.originalOccurrenceStart,
            location: event.location,
            isAllDay: event.isAllDay,
            isCanceled: true
        )

        #expect(map([canceled], evidence: evidence, choice: choice) == nil)
        #expect(map([event], evidence: evidence, choice: choice, selectedDay: day.addingTimeInterval(86_400)) == nil)
        #expect(map([event], evidence: [], choice: choice) == nil)
    }

    @Test func preservesOnlyCallerResolvedAppearanceDestinationOrBoth() {
        let choice = calendarChoice("work")
        let event = snapshot(calendar: choice, title: "Flight")
        let evidence = CalendarSourceAdapter(
            calendar: choice,
            permissionState: .authorized,
            readState: .current([event]),
            lastSuccessfulObservationAt: day
        ).readSource(at: day).evidence
        let appearance = ActivityAppearanceSnapshot(
            stableKey: ActivityAppearanceIdentity(calendarIdentifier: choice.id, sourceEventIdentifier: event.calendarItemIdentifier).stableKey,
            calendarIdentifier: choice.id,
            sourceEventIdentifier: event.calendarItemIdentifier,
            emoji: "✈️",
            color: .sky,
            updatedAt: day
        )
        let destination = ExactDestination(name: "Airport", displayAddress: "1 Airport Way", latitude: 41.9, longitude: -87.9)
        let reviewedDestination = reviewedDestination(destination, for: event)

        for presentation in [
            resolved(event),
            resolved(event, appearance: appearance),
            resolved(event, destination: reviewedDestination),
            resolved(event, appearance: appearance, destination: reviewedDestination)
        ] {
            #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [presentation])?.count == 1)
        }
    }

    @Test func rejectsMissingExtraDuplicateChangedAndForgedResolvedPresentation() {
        let choice = calendarChoice("work")
        let event = snapshot(calendar: choice, title: "Planning")
        let extra = CalendarEventSnapshot(
            calendarIdentifier: choice.id,
            calendarTitle: choice.title,
            calendarItemIdentifier: "extra",
            title: "Extra",
            start: day.addingTimeInterval(10_800),
            end: day.addingTimeInterval(14_400),
            originalOccurrenceStart: nil,
            location: "Office",
            isAllDay: false,
            isCanceled: false
        )
        let evidence = CalendarSourceAdapter(
            calendar: choice,
            permissionState: .authorized,
            readState: .current([event]),
            lastSuccessfulObservationAt: day
        ).readSource(at: day).evidence
        let exact = resolved(event)
        var changedOccurrence = exact.occurrence
        changedOccurrence.sourceCalendarTitle = "Changed calendar"
        let changed = CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence(occurrence: changedOccurrence)
        let forgedAppearance = CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence(
            occurrence: exact.occurrence,
            appearance: .init(
                stableKey: ActivityAppearanceIdentity(calendarIdentifier: choice.id, sourceEventIdentifier: "wrong").stableKey,
                calendarIdentifier: choice.id,
                sourceEventIdentifier: "wrong",
                emoji: "✈️",
                color: .sky,
                updatedAt: day
            )
        )

        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: []) == nil)
        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [exact, resolved(extra)]) == nil)
        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [exact, exact]) == nil)
        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [changed]) == nil)
        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [forgedAppearance]) == nil)
    }

    @Test func rejectsReviewedDestinationBoundToAnotherOccurrenceOrLocation() {
        let choice = calendarChoice("work")
        let event = snapshot(calendar: choice, title: "Flight")
        let evidence = CalendarSourceAdapter(
            calendar: choice,
            permissionState: .authorized,
            readState: .current([event]),
            lastSuccessfulObservationAt: day
        ).readSource(at: day).evidence
        let destination = ExactDestination(name: "Airport", displayAddress: "1 Airport Way", latitude: 41.9, longitude: -87.9)
        let wrongOccurrence = snapshot(calendar: choice, title: "Different flight")
        let wrongLocation = snapshot(calendar: choice, title: "Flight", location: "Other terminal")

        let wrongOccurrenceReview = reviewedDestination(destination, for: wrongOccurrence)
        let wrongLocationReview = reviewedDestination(destination, for: wrongLocation)

        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [resolved(event, destination: wrongOccurrenceReview)]) == nil)
        #expect(map([event], evidence: evidence, choice: choice, resolvedPresentation: [resolved(event, destination: wrongLocationReview)]) == nil)
    }

    private func map(
        _ snapshots: [CalendarEventSnapshot],
        evidence: [SourceEvidence],
        choice: CalendarChoice,
        selectedDay: Date? = nil,
        resolvedPresentation: [CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence]? = nil
    ) -> [TrustedTodayProjector.Record]? {
        CalendarTrustedDayRecordMapper.records(
            rawEventSnapshots: snapshots,
            evidence: evidence,
            calendar: choice,
            attentionRole: .myDay,
            day: selectedDay ?? day,
            dayCalendar: calendar,
            resolvedPresentationOccurrences: resolvedPresentation ?? snapshots.map { resolved($0) }
        )
    }

    private func calendarChoice(_ id: String) -> CalendarChoice {
        .init(id: id, title: id.capitalized, sourceID: "icloud", sourceTitle: "iCloud")
    }

    private func snapshot(calendar choice: CalendarChoice, title: String, location: String = "Office") -> CalendarEventSnapshot {
        .init(
            calendarIdentifier: choice.id,
            calendarTitle: choice.title,
            calendarItemIdentifier: title,
            title: title,
            start: day.addingTimeInterval(3_600),
            end: day.addingTimeInterval(7_200),
            originalOccurrenceStart: nil,
            location: location,
            isAllDay: false,
            isCanceled: false
        )
    }

    private func resolved(
        _ event: CalendarEventSnapshot,
        attentionRole: CalendarAttentionRole = .myDay,
        appearance: ActivityAppearanceSnapshot? = nil,
        destination: ReviewedCalendarDestinationBinding? = nil
    ) -> CalendarTrustedDayRecordMapper.ResolvedPresentationOccurrence {
        var occurrence = CalendarOccurrenceMapper.occurrence(from: event)
        occurrence.sourceAttentionRole = attentionRole
        if let appearance {
            occurrence = ActivityAppearanceStore.apply(appearance, to: occurrence)
        }
        if let destination {
            occurrence.exactDestination = destination.destination
        }
        return .init(occurrence: occurrence, appearance: appearance, reviewedDestination: destination)
    }

    private func reviewedDestination(
        _ destination: ExactDestination,
        for event: CalendarEventSnapshot
    ) -> ReviewedCalendarDestinationBinding {
        let occurrence = CalendarOccurrenceMapper.occurrence(from: event)
        let persisted = ReviewedCalendarDestination(activity: occurrence, destination: destination, updatedAt: day)
        return try! #require(ReviewedCalendarDestinationBinding(persistedReview: persisted, for: occurrence))
    }
}
