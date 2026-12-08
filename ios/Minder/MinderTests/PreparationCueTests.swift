import Foundation
import Testing
@testable import Minder

struct PreparationCueTests {
    @Test func importedCueUsesOnlyTheExactOverlayLocalPacking() {
        let activity = importedActivity(key: "family|practice|100", packingItems: ["Calendar bag"])
        let sibling = MinderOverlay(
            occurrenceKey: "family|practice|200",
            localPackingItems: ["Sibling water"]
        )
        let target = MinderOverlay(
            occurrenceKey: activity.id.occurrenceKey,
            localPackingItems: ["Water", "Towel"],
            packedItems: ["Water"]
        )

        let cue = PreparationCue.make(for: .calendar(activity), overlays: [sibling, target], now: .distantPast)

        #expect(cue?.activityID == "calendar:\(activity.id.occurrenceKey)")
        #expect(cue?.displayTitle == "⚽️ Maya — Practice")
        #expect(cue?.remainingCount == 1)
        #expect(cue?.stateSignature.hasPrefix("v1:") == true)
    }

    @Test func importedCueIgnoresCalendarPackingAndExcludesInvalidLocalState() {
        let activity = importedActivity(key: "family|practice|100", packingItems: ["Calendar bag"])
        let noLocalPacking = MinderOverlay(occurrenceKey: activity.id.occurrenceKey)
        let packed = MinderOverlay(
            occurrenceKey: activity.id.occurrenceKey,
            localPackingItems: ["Water"],
            packedItems: ["Water"]
        )
        let completed = MinderOverlay(
            occurrenceKey: activity.id.occurrenceKey,
            localPackingItems: ["Water"],
            isComplete: true
        )

        #expect(PreparationCue.make(for: .calendar(activity), overlays: [], now: .distantPast) == nil)
        #expect(PreparationCue.make(for: .calendar(activity), overlays: [noLocalPacking], now: .distantPast) == nil)
        #expect(PreparationCue.make(for: .calendar(activity), overlays: [packed], now: .distantPast) == nil)
        // A stale completion flag on an imported event does not hide its cue (ADR-0016).
        #expect(PreparationCue.make(for: .calendar(activity), overlays: [completed], now: .distantPast)?.remainingCount == 1)
    }

    @Test func minderOwnedCueCountsItsOwnUnpackedItems() {
        let id = UUID(uuidString: "CF279D9E-D9E6-4CE9-B56A-0BCBC8AA0FAE")!
        let activity = MinderActivity(
            id: id,
            title: "Tennis lesson",
            scheduleKind: .timed,
            start: Date(timeIntervalSince1970: 100),
            end: Date(timeIntervalSince1970: 3_700),
            packingItems: ["Racket", "Water", "Towel"],
            packedItemNames: ["Racket"]
        )

        let cue = PreparationCue.make(for: .minder(activity), overlays: [], now: .distantPast)

        #expect(cue?.activityID == "minder:\(id.uuidString)")
        #expect(cue?.displayTitle == "✨ Tennis lesson")
        #expect(cue?.remainingCount == 2)
    }

    @Test func cueExcludesReferenceAllDayCanceledAndCompletedActivities() {
        let overlay = MinderOverlay(occurrenceKey: "family|practice|100", localPackingItems: ["Water"])
        var reference = importedActivity(key: overlay.occurrenceKey)
        reference.sourceAttentionRole = .reference
        var allDay = importedActivity(key: overlay.occurrenceKey)
        allDay.isAllDay = true
        var canceled = importedActivity(key: overlay.occurrenceKey)
        canceled.sourceStatus = .canceled
        let completedOwned = MinderActivity(
            title: "Completed lesson",
            scheduleKind: .timed,
            packingItems: ["Water"],
            isComplete: true
        )

        #expect(PreparationCue.make(for: .calendar(reference), overlays: [overlay], now: .distantPast) == nil)
        #expect(PreparationCue.make(for: .calendar(allDay), overlays: [overlay], now: .distantPast) == nil)
        #expect(PreparationCue.make(for: .calendar(canceled), overlays: [overlay], now: .distantPast) == nil)
        #expect(PreparationCue.make(for: .minder(completedOwned), overlays: [], now: .distantPast) == nil)
    }

    @Test func remainingItemsLabelUsesSingularAndPlural() {
        #expect(PreparationCue(activityID: "one", displayTitle: "One", remainingCount: 1, stateSignature: "one").remainingItemsLabel == "1 item left to pack")
        #expect(PreparationCue(activityID: "two", displayTitle: "Two", remainingCount: 2, stateSignature: "two").remainingItemsLabel == "2 items left to pack")
    }

    @Test func cueExpiresWhenItsTimedActivityStarts() {
        let activity = importedActivity(key: "family|practice|100")
        let overlay = MinderOverlay(occurrenceKey: activity.id.occurrenceKey, localPackingItems: ["Water"])

        #expect(PreparationCue.make(for: .calendar(activity), overlays: [overlay], now: activity.start) == nil)
    }

    private func importedActivity(
        key: String,
        packingItems: [String] = []
    ) -> ActivityOccurrence {
        let components = key.split(separator: "|").map(String.init)
        let occurrenceStart = Date(timeIntervalSince1970: TimeInterval(components[2])!)
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: components[0],
                sourceEventIdentifier: components[1],
                occurrenceStart: occurrenceStart
            ),
            childName: "Maya",
            emoji: "⚽️",
            color: .lavender,
            title: "Practice",
            start: occurrenceStart,
            end: occurrenceStart.addingTimeInterval(3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: packingItems,
            notes: []
        )
    }
}
