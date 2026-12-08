import Foundation
import Testing
@testable import Minder

struct ActivityDetailPresentationTests {
    private let date = Date(timeIntervalSince1970: 1_725_000_000)

    @Test func importedActivityKeepsCalendarFactsReadOnlyAndSeparateFromMinderDetails() {
        let activity = importedActivity(location: "North School", calendar: "Caregiver calendar")
        let overlay = MinderOverlaySnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            detailText: "Park in the west lot",
            packedItems: ["Water"],
            isComplete: true,
            updatedAt: date,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.start,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            reviewState: .linked,
            reviewReason: nil
        )

        let presentation = ActivityDetailPresentation(imported: activity, overlay: overlay)

        #expect(presentation.identity == .imported(activity.id))
        #expect(presentation.authority == .calendarReadOnly)
        #expect(presentation.calendarFacts.contains(.init(label: "Title", value: "School pickup")))
        #expect(presentation.calendarFacts.contains(.init(label: "Calendar", value: "Caregiver calendar")))
        #expect(presentation.minderFacts.contains(.init(label: "Arrival instructions", value: "Park in the west lot")))
        #expect(presentation.minderFacts.contains(.init(label: "People", value: "No people added")))
        #expect(presentation.minderFacts.contains(.init(label: "Related tasks", value: "No related tasks added")))
        #expect(presentation.packingRows == [.init(name: "Water", isPacked: true)])
        // An older overlay completion flag never surfaces on an imported event.
        #expect(!presentation.isComplete)
        #expect(presentation.statusText == "Scheduled")
        #expect(presentation.canEditMinderDetails)
        #expect(presentation.canRemoveMinderDetails)
    }

    @Test func importedActivityShowsHonestEmptyMinderStateAndExactOccurrenceIdentity() {
        let first = importedActivity()
        let second = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: first.id.calendarIdentifier,
                sourceEventIdentifier: first.id.sourceEventIdentifier,
                occurrenceStart: first.start.addingTimeInterval(86_400)
            ),
            childName: first.childName,
            emoji: first.emoji,
            color: first.color,
            title: first.title,
            start: first.start.addingTimeInterval(86_400),
            end: first.end.addingTimeInterval(86_400),
            locationName: first.locationName,
            locationAddress: first.locationAddress,
            packingItems: first.packingItems,
            notes: []
        )

        let presentation = ActivityDetailPresentation(imported: first)

        #expect(presentation.minderFacts == [
            .init(label: "Arrival instructions", value: "No arrival instructions added"),
            .init(label: "People", value: "No people added"),
            .init(label: "Notes", value: "No notes added"),
            .init(label: "Reminders", value: "No reminders added"),
            .init(label: "Related tasks", value: "No related tasks added")
        ])
        #expect(!presentation.canRemoveMinderDetails)
        #expect(ActivityDetailPresentation(imported: first).identity != ActivityDetailPresentation(imported: second).identity)
    }

    @Test func minderActivityShowsExactValuesInsteadOfCountsAndTracksPackedRows() {
        let activity = MinderActivity(
            id: UUID(uuidString: "AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE")!,
            title: "Dentist",
            scheduleKind: .timed,
            start: date,
            end: date.addingTimeInterval(3_600),
            locationName: "Main Street Dental",
            people: ["Jordan", "Sam"],
            notes: ["Bring insurance card"],
            packingItems: ["Insurance card", "Water"],
            packedItemNames: ["Water"],
            reminders: ["Leave by 8:30"],
            tasks: ["Call after visit"],
            emoji: "🦷",
            colorRaw: ActivityColor.sky.rawValue
        )

        let presentation = ActivityDetailPresentation(minder: activity)

        #expect(presentation.identity == .minder(activity.id))
        #expect(presentation.authority == .minderEditable)
        #expect(presentation.calendarFacts.isEmpty)
        #expect(presentation.minderFacts.contains(.init(label: "People", value: "Jordan\nSam")))
        #expect(presentation.minderFacts.contains(.init(label: "Reminders", value: "Leave by 8:30")))
        #expect(presentation.minderFacts.contains(.init(label: "Related tasks", value: "Call after visit")))
        #expect(presentation.packingRows == [
            .init(name: "Insurance card", isPacked: false),
            .init(name: "Water", isPacked: true)
        ])
        #expect(presentation.appearanceText == "🦷 Sky")
        #expect(!presentation.isComplete)
    }

    @Test func taskDetailUsesTaskLanguageAndNoScheduleLanguage() {
        let task = MinderActivity(
            title: "Send permission slip",
            scheduleKind: .task,
            isComplete: false
        )

        let presentation = ActivityDetailPresentation(minder: task)

        #expect(presentation.itemKind == .task)
        #expect(presentation.navigationTitle == "Task details")
        #expect(presentation.minderSectionTitle == "Minder task")
        #expect(presentation.scheduleText == "No date or time")
        #expect(presentation.statusText == "Task")
        #expect(presentation.completionActionTitle == "Mark task complete")
        #expect(presentation.editActionTitle == "Edit task")
    }

    @Test func actionAvailabilityMatchesTheSourceAuthority() {
        let imported = ActivityDetailPresentation(imported: importedActivity())
        let owned = ActivityDetailPresentation(minder: MinderActivity(title: "Call pharmacy"))

        #expect(imported.canEditMinderDetails)
        #expect(imported.canEditAppearance)
        #expect(!imported.canUseMinderDefaults)
        #expect(!imported.canRemoveMinderDetails)
        #expect(owned.canEditMinderDetails)
        #expect(owned.canEditAppearance)
        #expect(!owned.canUseMinderDefaults)
        #expect(!owned.canRemoveMinderDetails)
        #expect(imported.authority.sourceLabel.contains("read-only"))
        #expect(owned.authority.sourceLabel.contains("editable"))
    }

    @Test func customColorUsesCanonicalAppearanceText() {
        let custom = ActivityColor(rawValue: "#a1b2c3")!
        let activity = MinderActivity(title: "Art class", emoji: "🎨", colorRaw: custom.rawValue)

        let presentation = ActivityDetailPresentation(minder: activity)

        #expect(presentation.color == custom)
        #expect(presentation.appearanceText == "🎨 Custom #A1B2C3")
        #expect(presentation.canUseMinderDefaults)
    }

    @Test func importedStructuredDetailsRemainIndependentFromCalendarNotesAndEnableRemoval() {
        let activity = importedActivity(notes: ["Calendar note that cannot become a Minder note"])
        let overlay = MinderOverlaySnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            detailText: "",
            localPeople: ["Jordan", "Sam"],
            localNotes: ["Use the side gate"],
            localReminders: ["Leave at 3:15"],
            localTasks: ["Bring blue folder"],
            packedItems: ["Water"],
            isComplete: true,
            updatedAt: date,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.start,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            reviewState: .linked,
            reviewReason: nil
        )

        let presentation = ActivityDetailPresentation(imported: activity, overlay: overlay)

        #expect(presentation.minderFacts.contains(.init(label: "People", value: "Jordan\nSam")))
        #expect(presentation.minderFacts.contains(.init(label: "Notes", value: "Use the side gate")))
        #expect(!presentation.minderFacts.contains(.init(label: "Notes", value: "Calendar note that cannot become a Minder note")))
        #expect(presentation.canRemoveMinderDetails)
    }

    @Test func importedPackingAndCompletionAloneDoNotEnableDetailRemoval() {
        let activity = importedActivity()
        let overlay = MinderOverlaySnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            detailText: " ",
            packedItems: ["Water"],
            isComplete: true,
            updatedAt: date,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.start,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            reviewState: .linked,
            reviewReason: nil
        )

        #expect(!ActivityDetailPresentation(imported: activity, overlay: overlay).canRemoveMinderDetails)
    }

    private func importedActivity(
        location: String? = nil,
        calendar: String? = nil,
        notes: [String] = []
    ) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "calendar-1",
                sourceEventIdentifier: "event-1",
                occurrenceStart: date
            ),
            childName: "Jordan",
            emoji: "🎒",
            color: .sunflower,
            title: "School pickup",
            start: date,
            end: date.addingTimeInterval(1_800),
            locationName: location,
            locationAddress: nil,
            packingItems: ["Water"],
            notes: notes,
            sourceCalendarTitle: calendar
        )
    }
}
