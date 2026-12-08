import Foundation
import Testing
@testable import Minder

struct MinderNoticePresentationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let enabled = LocalSuggestionPreferenceState(enabledKinds: [.departurePacking])

    @Test func ordinaryDayAndImportedPackingDoNotCreateAnInterruption() {
        let item = calendarItem(packingItems: ["Imported list"])
        #expect(MinderNoticePresentation.active(items: [item], overlays: [], preferences: enabled, now: now).isEmpty)
        #expect(MinderNoticePresentation.active(items: [item], overlays: [overlay(items: ["Local list"], packed: ["Local list"])], preferences: enabled, now: now).isEmpty)
        #expect(MinderNoticePresentation.active(items: [item], overlays: [overlay()], preferences: .init(), now: now).isEmpty)
    }

    @Test func localCalendarOverlayPackingCreatesOneExactNotice() throws {
        let item = calendarItem()
        let notice = try #require(MinderNoticePresentation.active(
            items: [item], overlays: [overlay()], preferences: enabled, now: now
        ).first)

        #expect(notice.title == "Finish packing")
        #expect(notice.reason.contains("Flight to Newark starts at"))
        #expect(notice.reason.contains("2 items left to pack"))
        #expect(notice.provenance.contains("Local Minder packing"))
        #expect(notice.item.id == item.id)
    }

    @Test func hideIsExactAndChangedLocalPackingEvidenceReturns() throws {
        let store = InMemorySuggestionStateStore()
        let controller = try LocalSuggestionPreferenceController(store: store, clock: FixedNoticeClock(now: now))
        try controller.setEnabled(true, for: .departurePacking)
        let item = calendarItem()
        let first = try #require(MinderNoticePresentation.active(
            items: [item], overlays: [overlay()], preferences: controller.state, now: now
        ).first)
        try controller.dismiss(first.suggestion)
        #expect(MinderNoticePresentation.active(items: [item], overlays: [overlay()], preferences: controller.state, now: now).isEmpty)
        #expect(MinderNoticePresentation.active(
            items: [item], overlays: [overlay(items: ["Passport", "Charger", "Adapter"])], preferences: controller.state, now: now
        ).count == 1)
    }

    @Test func onlySelectedTodayTimedPriorityActivityCanEmit() {
        let tomorrow = calendarItem(start: now.addingTimeInterval(26 * 60 * 60))
        let allDay = ActivityOccurrence(
            id: ActivityIdentity(calendarIdentifier: "calendar", sourceEventIdentifier: "all-day", occurrenceStart: now),
            childName: "Nino", emoji: "✈️", color: .sky, title: "Flight to Newark", start: now,
            end: now.addingTimeInterval(3_600), locationName: nil, locationAddress: nil,
            packingItems: [], notes: [], sourceCalendarTitle: "Travel", isAllDay: true
        )
        let allDayItem = TodayCardItem.calendar(allDay)
        #expect(MinderNoticePresentation.active(
            items: [tomorrow, allDayItem], overlays: [overlay(for: tomorrow), overlay(for: allDayItem)], preferences: enabled, now: now
        ).isEmpty)
    }

    private func calendarItem(
        start: Date? = nil,
        packingItems: [String] = []
    ) -> TodayCardItem {
        let start = start ?? now.addingTimeInterval(3_600)
        return .calendar(ActivityOccurrence(
            id: ActivityIdentity(calendarIdentifier: "calendar", sourceEventIdentifier: "flight", occurrenceStart: start),
            childName: "Nino", emoji: "✈️", color: .sky, title: "Flight to Newark", start: start,
            end: start.addingTimeInterval(7_200), locationName: nil, locationAddress: nil,
            packingItems: packingItems, notes: [], sourceCalendarTitle: "Travel", isAllDay: false
        ))
    }

    private func overlay(
        for item: TodayCardItem? = nil,
        items: [String] = ["Passport", "Charger"],
        packed: [String] = []
    ) -> MinderOverlay {
        let target = item ?? calendarItem()
        guard case .calendar(let activity) = target else { fatalError("Fixture must be calendar") }
        return MinderOverlay(
            occurrenceKey: activity.id.occurrenceKey,
            localPackingItems: items,
            packedItems: packed,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.id.occurrenceStart,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle
        )
    }
}

private struct FixedNoticeClock: LocalSuggestionClock { let now: Date }

private final class InMemorySuggestionStateStore: LocalSuggestionStateStoring {
    var state = LocalSuggestionPreferenceState()
    func load() throws -> LocalSuggestionPreferenceState { state }
    func save(_ state: LocalSuggestionPreferenceState) throws { self.state = state }
}
