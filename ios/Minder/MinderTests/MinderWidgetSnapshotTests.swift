import Foundation
import Testing
import WidgetKit
@testable import Minder

struct MinderWidgetSnapshotTests {
    @MainActor
    @Test func publishedSnapshotKeepsOnlyGlanceableActivityFields() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let imported = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "calendar",
                sourceEventIdentifier: "event",
                occurrenceStart: now
            ),
            childName: "Private Person",
            emoji: "📅",
            color: .lavender,
            title: "Appointment",
            start: now,
            end: now.addingTimeInterval(3_600),
            locationName: "Private address",
            locationAddress: "Private address detail",
            packingItems: ["Private access code"],
            notes: ["Private medical detail"]
        )
        let owned = MinderActivity(
            title: "Class",
            scheduleKind: .timed,
            start: now.addingTimeInterval(7_200),
            end: now.addingTimeInterval(10_800),
            locationName: "Private owned address",
            people: ["Private owned person"],
            notes: ["Private owned note"]
        )

        let snapshot = MinderWidgetSnapshotPublisher.snapshot(
            items: [.calendar(imported), .minder(owned)],
            completedItemIDs: [],
            at: now
        )
        let data = try JSONEncoder().encode(snapshot)
        let encoded = try #require(String(data: data, encoding: .utf8))

        #expect(snapshot.activities.map(\.title) == ["Appointment", "Class"])
        #expect(!encoded.contains("Private Person"))
        #expect(!encoded.contains("Private address"))
        #expect(!encoded.contains("Private access code"))
        #expect(!encoded.contains("Private medical detail"))
        #expect(!encoded.contains("Private owned person"))
        #expect(!encoded.contains("Private owned note"))
    }

    @MainActor
    @Test func publisherOmitsCompletedAndCanceledActivities() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let completed = MinderActivity(
            title: "Finished task",
            scheduleKind: .timed,
            start: now,
            end: now.addingTimeInterval(3_600),
            isComplete: true
        )
        var canceled = importedActivity(id: "canceled", start: now)
        canceled.sourceStatus = .canceled

        let snapshot = MinderWidgetSnapshotPublisher.snapshot(
            items: [.minder(completed), .calendar(canceled)],
            completedItemIDs: ["minder:\(completed.id.uuidString)"],
            at: now
        )

        #expect(snapshot.activities.isEmpty)
    }

    @MainActor
    @Test func publisherOmitsReferenceCalendarActivitiesFromRightNowAndUpNext() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let myDay = importedActivity(id: "my-day", start: now)
        var reference = importedActivity(id: "reference", start: now.addingTimeInterval(600))
        reference.sourceAttentionRole = .reference

        let snapshot = MinderWidgetSnapshotPublisher.snapshot(
            items: [.calendar(reference), .calendar(myDay)],
            completedItemIDs: [],
            at: now
        )

        #expect(snapshot.activities.map(\.id) == [myDay.id.occurrenceKey])
    }

    @Test func policyChoosesRightNowThenUpNextWithoutShowingAllDayAsCurrent() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let current = activity(id: "current", start: now.addingTimeInterval(-600), end: now.addingTimeInterval(600))
        let next = activity(id: "next", start: now.addingTimeInterval(1_200), end: now.addingTimeInterval(2_400))
        let allDay = MinderWidgetActivitySnapshot(
            id: "all-day",
            source: .calendar,
            title: "School closed",
            emoji: "📅",
            start: Calendar.current.startOfDay(for: now),
            end: Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? now,
            isAllDay: true
        )
        let snapshot = MinderWidgetSnapshot(
            generatedAt: now,
            validUntil: now.addingTimeInterval(1_800),
            activities: [allDay, next, current]
        )

        #expect(
            MinderWidgetSnapshotPolicy.content(snapshot: snapshot, at: now)
                == .activity(role: .rightNow, activity: current, refreshedAt: now)
        )
        #expect(
            MinderWidgetSnapshotPolicy.content(snapshot: snapshot, at: now.addingTimeInterval(700))
                == .activity(role: .upNext, activity: next, refreshedAt: now)
        )
    }

    @Test func policySeparatesEmptyStaleAndUnavailableStates() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = MinderWidgetSnapshot(
            generatedAt: now,
            validUntil: now.addingTimeInterval(1_800),
            activities: []
        )

        #expect(MinderWidgetSnapshotPolicy.content(snapshot: snapshot, at: now) == .empty(refreshedAt: now))
        #expect(
            MinderWidgetSnapshotPolicy.content(snapshot: snapshot, at: now.addingTimeInterval(1_800))
                == .stale(refreshedAt: now)
        )
        #expect(MinderWidgetSnapshotPolicy.content(snapshot: nil, at: now) == .unavailable)
        #expect(MinderWidgetSnapshotPolicy.content(snapshot: nil, at: now).deepLink == MinderWidgetDeepLink.todayURL)
    }

    @Test func timelineIncludesActivityBoundariesAndFreshnessDeadline() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let next = activity(id: "next", start: now.addingTimeInterval(600), end: now.addingTimeInterval(1_200))
        let snapshot = MinderWidgetSnapshot(
            generatedAt: now,
            validUntil: now.addingTimeInterval(1_800),
            activities: [next]
        )

        #expect(
            MinderWidgetSnapshotPolicy.timelineDates(snapshot: snapshot, from: now)
                == [now, next.start, next.end, snapshot.validUntil]
        )
        #expect(
            MinderWidgetSnapshotPolicy.timelineDates(snapshot: snapshot, from: snapshot.validUntil)
                == [snapshot.validUntil]
        )
    }

    @Test func deepLinkRoundTripsAnExactCalendarOccurrenceKey() throws {
        let occurrenceKey = "calendar|event|1800000000"
        let original = MinderWidgetDeepLink(source: .calendar, activityID: occurrenceKey)
        let url = try #require(original.url)

        #expect(MinderWidgetDeepLink(url: url) == original)
    }

    @Test func widgetSupportsSmallAndMediumFamiliesWithAnActionableVoiceOverSummary() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let upcoming = activity(
            id: "accessible",
            start: now.addingTimeInterval(600),
            end: now.addingTimeInterval(1_200)
        )
        let presentation = MinderWidgetActivityPresentation(
            role: .upNext,
            activity: upcoming,
            refreshedAt: now
        )

        #expect(MinderWidgetConfiguration.supportedFamilies == [.systemSmall, .systemMedium])
        #expect(presentation.roleLabel == "Up Next")
        #expect(presentation.accessibilitySummary.contains(upcoming.title))
        #expect(presentation.accessibilitySummary.contains("Tap to open this activity in Minder."))
    }

    @Test func snapshotStoreRoundTripsInAnExplicitDirectory() throws {
        let directory = FileManager.default.temporaryDirectory
            .appending(path: "MinderWidgetSnapshotTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = MinderWidgetSnapshotStore(directoryURL: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let snapshot = MinderWidgetSnapshot(
            generatedAt: now,
            validUntil: now.addingTimeInterval(1_800),
            activities: [activity(id: "stored", start: now, end: now.addingTimeInterval(900))]
        )

        try store.save(snapshot)

        #expect(try store.load() == snapshot)
    }

    private func activity(id: String, start: Date, end: Date) -> MinderWidgetActivitySnapshot {
        MinderWidgetActivitySnapshot(
            id: id,
            source: .minder,
            title: "Activity \(id)",
            emoji: "✨",
            start: start,
            end: end,
            isAllDay: false
        )
    }

    private func importedActivity(id: String, start: Date) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "calendar",
                sourceEventIdentifier: id,
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: "Imported",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: []
        )
    }
}
