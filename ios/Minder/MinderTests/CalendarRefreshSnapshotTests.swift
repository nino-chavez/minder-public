import Foundation
import Testing
@testable import Minder

@MainActor
struct CalendarRefreshSnapshotTests {
    @Test func retainsTheExactRawReadSnapshotInMemory() async throws {
        let suiteName = "CalendarRefreshSnapshotTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["family-calendar"], forKey: CalendarSetupModel.selectionKey)
        let raw = CalendarEventSnapshot(
            calendarIdentifier: "family-calendar",
            calendarTitle: "Family",
            calendarItemIdentifier: "family-event",
            title: "Family event",
            start: Date(timeIntervalSince1970: 1_800_000_000),
            end: Date(timeIntervalSince1970: 1_800_001_800),
            originalOccurrenceStart: nil,
            location: "School",
            isAllDay: false,
            isCanceled: false
        )
        let reader = SnapshotReader(raw: raw)
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()

        #expect(model.lastCalendarRefresh?.rawEventSnapshots == [raw])
        #expect(model.lastCalendarRefresh?.occurrences == [CalendarOccurrenceMapper.occurrence(from: raw)])
        #expect(model.lastCalendarRefresh?.selectedCalendarIDs == [raw.calendarIdentifier])
    }

    private final class SnapshotReader: CalendarReading {
        let raw: CalendarEventSnapshot

        init(raw: CalendarEventSnapshot) {
            self.raw = raw
        }

        func accessState() -> CalendarAccessState { .fullAccess }
        func requestEventReadAccess() async throws -> CalendarAccessState { .fullAccess }
        func availableCalendars() throws -> [CalendarChoice] {
            [.init(id: raw.calendarIdentifier, title: raw.calendarTitle, sourceTitle: "iCloud")]
        }

        func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh {
            .init(
                fetchedAt: raw.start,
                eventStoreIdentifier: "test-store",
                queriedInterval: interval,
                selectedCalendarIDs: selectedCalendarIDs,
                rawEventSnapshots: [raw],
                occurrences: [.init(
                    id: .init(calendarIdentifier: raw.calendarIdentifier, sourceEventIdentifier: raw.calendarItemIdentifier, occurrenceStart: raw.originalOccurrenceStart ?? raw.start),
                    childName: "Unassigned",
                    emoji: "📅",
                    color: .lavender,
                    title: raw.title,
                    start: raw.start,
                    end: raw.end,
                    locationName: raw.location,
                    locationAddress: nil,
                    packingItems: [],
                    notes: [],
                    sourceCalendarTitle: raw.calendarTitle
                )],
                unavailableCalendarIDs: []
            )
        }
    }
}
