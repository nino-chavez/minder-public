import Foundation
import SwiftData
import Testing
@testable import Minder

@Suite(.serialized)
struct PreparationRoutineTests {
    @Test func routineDraftExists() {
        #expect(PreparationRoutineDraft().title.isEmpty)
    }

    @Test @MainActor func routineSaveReorderAndValidation() throws {
        let container = try routineContainer()
        let context = container.mainContext
        var draft = PreparationRoutineDraft()
        #expect(throws: PreparationRoutineError.missingTitle) { try PreparationRoutineStore.save(draft, to: nil, in: context) }
        draft.title = "Swim"; draft.packingItems = ["Suit", "Towel", "Suit"]
        let routine = try PreparationRoutineStore.save(draft, to: nil, in: context)
        #expect(routine.packingItems == ["Suit", "Towel"])
        try PreparationRoutineStore.move(routine, itemAt: 1, direction: -1, in: context)
        #expect(routine.packingItems == ["Towel", "Suit"])
        let removed = try PreparationRoutineStore.delete(routine, in: context)
        try PreparationRoutineStore.restore(removed, in: context)
        #expect(try context.fetch(FetchDescriptor<PreparationRoutine>()).map(\.id) == [routine.id])
    }

    @Test @MainActor func importedApplyAndUndoPreservesCompleteOverlay() throws {
        let container = try importedContainer()
        let context = container.mainContext
        let activity = occurrence(key: "cal|source|100")
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water", "Towel"], handoffNote: "Call parent")
        context.insert(routine)
        let existing = MinderOverlay(occurrenceKey: activity.id.occurrenceKey, localNotes: ["Existing"], localPackingItems: ["Water"], packedItems: ["Water"], isComplete: true, calendarIdentifier: "saved-calendar", sourceEventIdentifier: "saved-source", occurrenceStart: Date(timeIntervalSince1970: 42), sourceTitle: "Saved title", sourceCalendarTitle: "Saved calendar", reviewStateRaw: OverlayReviewState.needsReview.rawValue, reviewReasonRaw: OverlayReviewReason.missingOccurrence.rawValue)
        context.insert(existing); try context.save()
        let snapshot = try RoutineApplicationStore.apply(routine, to: activity, in: context)
        #expect(existing.localPackingItems == ["Water", "Towel"]); #expect(existing.packedItems == ["Water"]); #expect(existing.localNotes == ["Existing", "Call parent"]); #expect(existing.isComplete)
        #expect(existing.calendarIdentifier == "saved-calendar"); #expect(existing.sourceEventIdentifier == "saved-source"); #expect(existing.occurrenceStart == Date(timeIntervalSince1970: 42)); #expect(existing.reviewState == .needsReview); #expect(existing.reviewReason == .missingOccurrence)
        try RoutineApplicationStore.undo(snapshot, minderActivities: [], in: context)
        let restored = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        #expect(restored.localPackingItems == ["Water"]); #expect(restored.packedItems == ["Water"]); #expect(restored.localNotes == ["Existing"]); #expect(restored.isComplete)
    }

    @Test @MainActor func importedApplyCreatesOnlyExactOccurrenceAndUndoRemovesIt() throws {
        let container = try importedContainer()
        let context = container.mainContext
        let target = occurrence(key: "cal|source|100")
        let nextDate = occurrence(key: "cal|source|200")
        let unrelated = occurrence(key: "other|source|100")
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water"], handoffNote: "Text parent")
        let sibling = MinderOverlay(occurrenceKey: nextDate.id.occurrenceKey, localNotes: ["Sibling"], localPackingItems: ["Bag"], packedItems: ["Bag"])
        let other = MinderOverlay(occurrenceKey: unrelated.id.occurrenceKey, localNotes: ["Other"], localPackingItems: ["Coat"])
        context.insert(routine); context.insert(sibling); context.insert(other); try context.save()
        let snapshot = try RoutineApplicationStore.apply(routine, to: target, in: context)
        let targetOverlay = try #require(try MinderOverlayStore.overlay(for: target.id, in: context))
        #expect(targetOverlay.localPackingItems == ["Water"]); #expect(targetOverlay.packedItems.isEmpty); #expect(targetOverlay.localNotes == ["Text parent"])
        #expect(sibling.localPackingItems == ["Bag"]); #expect(sibling.packedItems == ["Bag"]); #expect(sibling.localNotes == ["Sibling"]); #expect(other.localPackingItems == ["Coat"])
        try RoutineApplicationStore.undo(snapshot, minderActivities: [], in: context)
        #expect(try MinderOverlayStore.overlay(for: target.id, in: context) == nil)
        #expect(sibling.localPackingItems == ["Bag"]); #expect(sibling.packedItems == ["Bag"]); #expect(other.localNotes == ["Other"])
    }

    @Test @MainActor func minderApplyAndUndoPreservesIdentityAndExistingFields() throws {
        let container = try ownedContainer()
        let context = container.mainContext
        let id = UUID(); let start = Date(timeIntervalSince1970: 123_456); let activity = MinderActivity(id: id, title: "Lesson", scheduleKind: .timed, start: start, end: start.addingTimeInterval(3600), timeZoneIdentifier: "America/Chicago", locationName: "Gym", people: ["Maya"], notes: ["Existing"], packingItems: ["Shoes"], packedItemNames: ["Shoes"], reminders: ["Leave early"], tasks: ["Check in"], emoji: "🎾", colorRaw: ActivityColor.ocean.rawValue, isComplete: true)
        let sibling = MinderActivity(title: "Sibling")
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Shoes", "Water"], handoffNote: "Call parent")
        context.insert(activity); context.insert(sibling); context.insert(routine); try context.save()
        let snapshot = try RoutineApplicationStore.apply(routine, to: activity, in: context)
        #expect(activity.id == id); #expect(activity.packingItems == ["Shoes", "Water"]); #expect(activity.packedItemNames == ["Shoes"]); #expect(activity.notes == ["Existing", "Call parent"]); #expect(activity.people == ["Maya"]); #expect(activity.reminders == ["Leave early"]); #expect(activity.tasks == ["Check in"]); #expect(activity.emoji == "🎾"); #expect(activity.color == .ocean); #expect(activity.start == start); #expect(activity.timeZoneIdentifier == "America/Chicago")
        try RoutineApplicationStore.undo(snapshot, minderActivities: [activity, sibling], in: context)
        #expect(activity.id == id); #expect(activity.packingItems == ["Shoes"]); #expect(activity.packedItemNames == ["Shoes"]); #expect(activity.notes == ["Existing"]); #expect(activity.people == ["Maya"]); #expect(activity.reminders == ["Leave early"]); #expect(activity.tasks == ["Check in"]); #expect(activity.emoji == "🎾"); #expect(activity.color == .ocean); #expect(activity.start == start); #expect(activity.timeZoneIdentifier == "America/Chicago"); #expect(sibling.title == "Sibling")
    }

    @Test @MainActor func importedReceiptCapturesExactPreviousAndCurrentOverlay() throws {
        let container = try importedContainer()
        let context = container.mainContext
        let activity = occurrence(key: "cal|receipt|100")
        let routine = PreparationRoutine(
            title: "Practice",
            packingItems: ["Water"],
            handoffNote: "Text parent"
        )
        let existing = MinderOverlay(
            occurrenceKey: activity.id.occurrenceKey,
            localNotes: ["Existing"],
            localPackingItems: ["Shoes"]
        )
        context.insert(routine)
        context.insert(existing)
        try context.save()
        let previous = MinderOverlayStore.snapshot(of: existing)
        let appliedAt = Date(timeIntervalSince1970: 987_654)

        let receipt = try RoutineApplicationStore.apply(
            routine,
            to: activity,
            in: context,
            now: appliedAt
        )

        guard case .imported(let receiptActivity, let receiptPrevious, let current) = receipt else {
            Issue.record("Expected an imported routine receipt")
            return
        }
        #expect(receiptActivity.id == activity.id)
        #expect(receiptPrevious == previous)
        #expect(current == MinderOverlayStore.snapshot(of: existing))
        #expect(current.localPackingItems == ["Shoes", "Water"])
        #expect(current.localNotes == ["Existing", "Text parent"])
        #expect(current.updatedAt == appliedAt)
    }

    @Test @MainActor func importedUndoRefusesToOverwriteNewerOverlayChanges() throws {
        let container = try importedContainer()
        let context = container.mainContext
        let activity = occurrence(key: "cal|stale|100")
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water"])
        context.insert(routine)
        try context.save()
        let receipt = try RoutineApplicationStore.apply(routine, to: activity, in: context)
        let overlay = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        overlay.localNotes = ["Newer note"]
        overlay.updatedAt = .now.addingTimeInterval(1)
        try context.save()

        #expect(throws: RoutineApplicationError.changedAfterUndoOffered) {
            try RoutineApplicationStore.undo(receipt, minderActivities: [], in: context)
        }
        #expect(try #require(try MinderOverlayStore.overlay(for: activity.id, in: context)).localNotes == ["Newer note"])
    }

    @Test @MainActor func minderUndoRefusesToOverwriteNewerActivityChanges() throws {
        let container = try ownedContainer()
        let context = container.mainContext
        let activity = MinderActivity(title: "Lesson", packingItems: ["Shoes"])
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water"])
        context.insert(activity)
        context.insert(routine)
        try context.save()
        let receipt = try RoutineApplicationStore.apply(routine, to: activity, in: context)
        activity.locationName = "Newer gym"
        activity.updatedAt = .now.addingTimeInterval(1)
        try context.save()

        #expect(throws: RoutineApplicationError.changedAfterUndoOffered) {
            try RoutineApplicationStore.undo(receipt, minderActivities: [activity], in: context)
        }
        #expect(activity.locationName == "Newer gym")
        #expect(activity.packingItems == ["Shoes", "Water"])
    }

    @Test @MainActor func importedApplyFailureRollsBackBeforeLaterSave() throws {
        let container = try importedContainer()
        let context = container.mainContext
        let activity = occurrence(key: "cal|apply-failure|100")
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water"])
        context.insert(routine)
        try context.save()

        #expect(throws: RoutinePersistenceFailure.expected) {
            try RoutineApplicationStore.apply(
                routine,
                to: activity,
                in: context,
                persist: { _ in throw RoutinePersistenceFailure.expected }
            )
        }
        #expect(!context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)

        context.insert(MinderOverlay(occurrenceKey: "other|saved|200", localNotes: ["Unrelated"]))
        try context.save()
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func minderApplyFailureRollsBackBeforeLaterSave() throws {
        let container = try ownedContainer()
        let context = container.mainContext
        let activity = MinderActivity(title: "Lesson", notes: ["Existing"], packingItems: ["Shoes"])
        let routine = PreparationRoutine(title: "Practice", packingItems: ["Water"], handoffNote: "Call parent")
        context.insert(activity)
        context.insert(routine)
        try context.save()
        let before = MinderActivityStore.snapshot(of: activity)

        #expect(throws: RoutinePersistenceFailure.expected) {
            try RoutineApplicationStore.apply(
                routine,
                to: activity,
                in: context,
                persist: { _ in throw RoutinePersistenceFailure.expected }
            )
        }
        #expect(!context.hasChanges)
        #expect(MinderActivityStore.snapshot(of: activity) == before)

        context.insert(MinderActivity(title: "Unrelated"))
        try context.save()
        #expect(MinderActivityStore.snapshot(of: activity) == before)
    }

    @Test @MainActor func routineUndoFailureRollsBackImportedAndMinderTargets() throws {
        let imported = try importedContainer()
        let importedContext = imported.mainContext
        let occurrence = occurrence(key: "cal|undo-failure|100")
        let importedRoutine = PreparationRoutine(title: "Practice", packingItems: ["Water"])
        importedContext.insert(importedRoutine)
        try importedContext.save()
        let importedReceipt = try RoutineApplicationStore.apply(importedRoutine, to: occurrence, in: importedContext)
        let importedCurrent = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: occurrence.id, in: importedContext))
        )

        #expect(throws: RoutinePersistenceFailure.expected) {
            try RoutineApplicationStore.undo(
                importedReceipt,
                minderActivities: [],
                in: importedContext,
                persist: { _ in throw RoutinePersistenceFailure.expected }
            )
        }
        #expect(!importedContext.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: occurrence.id, in: importedContext))
        ) == importedCurrent)

        let owned = try ownedContainer()
        let ownedContext = owned.mainContext
        let activity = MinderActivity(title: "Lesson", packingItems: ["Shoes"])
        let ownedRoutine = PreparationRoutine(title: "Practice", packingItems: ["Water"])
        ownedContext.insert(activity)
        ownedContext.insert(ownedRoutine)
        try ownedContext.save()
        let ownedReceipt = try RoutineApplicationStore.apply(ownedRoutine, to: activity, in: ownedContext)
        let ownedCurrent = MinderActivityStore.snapshot(of: activity)

        #expect(throws: RoutinePersistenceFailure.expected) {
            try RoutineApplicationStore.undo(
                ownedReceipt,
                minderActivities: [activity],
                in: ownedContext,
                persist: { _ in throw RoutinePersistenceFailure.expected }
            )
        }
        #expect(!ownedContext.hasChanges)
        #expect(MinderActivityStore.snapshot(of: activity) == ownedCurrent)
    }

    @MainActor private func routineContainer() throws -> ModelContainer { let schema = Schema([PreparationRoutine.self]); return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]) }
    @MainActor private func importedContainer() throws -> ModelContainer { let schema = Schema([PreparationRoutine.self, MinderOverlay.self]); return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]) }
    @MainActor private func ownedContainer() throws -> ModelContainer { let schema = Schema([PreparationRoutine.self, MinderActivity.self]); return try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]) }
    private func occurrence(key: String) -> ActivityOccurrence { let parts = key.split(separator: "|").map(String.init); return ActivityOccurrence(id: ActivityIdentity(calendarIdentifier: parts[0], sourceEventIdentifier: parts[1], occurrenceStart: Date(timeIntervalSince1970: TimeInterval(parts[2])!)), childName: "Maya", emoji: "⚽️", color: .lavender, title: "Practice", start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 200), locationName: "Field", locationAddress: nil, packingItems: [], notes: [], sourceCalendarTitle: "Family", isAllDay: false) }
}

private enum RoutinePersistenceFailure: Error {
    case expected
}
