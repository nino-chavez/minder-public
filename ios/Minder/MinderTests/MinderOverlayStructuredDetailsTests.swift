import Foundation
import SwiftData
import Testing
@testable import Minder

struct MinderOverlayStructuredDetailsTests {
    private let date = Date(timeIntervalSince1970: 1_725_000_000)

    @MainActor
    @Test func importedAttentionDefaultsToCalendarRoleUntilExplicitlyOverridden() throws {
        let container = try inMemoryContainer()
        let myDay = importedActivity()
        var reference = importedActivity(start: date.addingTimeInterval(86_400))
        reference.sourceAttentionRole = .reference

        #expect(MinderOverlayStore.attention(for: myDay, overlay: nil) == .priority)
        #expect(MinderOverlayStore.attention(for: reference, overlay: nil) == .informational)

        _ = try MinderOverlayStore.setAttention(.hiddenToday, for: reference, in: container.mainContext)
        let saved = try #require(try MinderOverlayStore.overlay(for: reference.id, in: container.mainContext))

        #expect(MinderOverlayStore.attention(for: reference, overlay: saved) == .hiddenToday)
        #expect(!ActivityAttention.hiddenToday.isVisibleInToday)
        #expect(!ActivityAttention.informational.canLeadToday)
    }

    @MainActor
    @Test func importedAttentionIsExactOccurrenceLocalAndUndoRestoresTheCompleteOverlay() throws {
        let container = try inMemoryContainer()
        let first = importedActivity()
        let next = importedActivity(start: date.addingTimeInterval(86_400))
        _ = try MinderOverlayStore.saveLocalDetails(.init(localNotes: ["Keep this note"]), for: first, in: container.mainContext)
        let beforeChange = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: first.id, in: container.mainContext)))

        let previous = try MinderOverlayStore.setAttention(.informational, for: first, in: container.mainContext)
        try MinderOverlayStore.restore(try #require(previous), in: container.mainContext)

        let restored = try #require(try MinderOverlayStore.overlay(for: first.id, in: container.mainContext))
        #expect(MinderOverlayStore.snapshot(of: restored) == beforeChange)
        #expect(MinderOverlayStore.attention(for: first, overlay: restored) == .priority)
        #expect(MinderOverlayStore.attention(for: next, overlay: try MinderOverlayStore.overlay(for: next.id, in: container.mainContext)) == .priority)
    }

    @MainActor
    @Test func importedAttentionCanReturnToTheCurrentCalendarRoleDefault() throws {
        let container = try inMemoryContainer()
        var activity = importedActivity()
        activity.sourceAttentionRole = .reference

        _ = try MinderOverlayStore.setAttention(.priority, for: activity, in: container.mainContext)
        let previous = try MinderOverlayStore.setAttention(nil, for: activity, in: container.mainContext)
        let saved = try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext))

        #expect(previous?.attentionOverride == .priority)
        #expect(saved.attentionOverride == nil)
        #expect(MinderOverlayStore.attention(for: activity, overlay: saved) == .informational)
    }

    @MainActor
    @Test func atomicSaveStoresAllReviewedLocalDetails() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()
        let draft = ImportedMinderDetailsDraft(
            arrivalInstructions: "  Use the west entrance.  ",
            people: [" Jordan ", "", "Sam"],
            localNotes: [" Bring the form. "],
            reminders: [" Leave at 3:15 "],
            tasks: [" Text the caregiver "]
        )

        let previous = try MinderOverlayStore.saveLocalDetails(draft, for: activity, in: container.mainContext)
        let saved = try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext))

        #expect(previous == nil)
        #expect(saved.detailText == "Use the west entrance.")
        #expect(saved.localPeople == ["Jordan", "Sam"])
        #expect(saved.localNotes == ["Bring the form."])
        #expect(saved.localReminders == ["Leave at 3:15"])
        #expect(saved.localTasks == ["Text the caregiver"])
        #expect(saved.calendarIdentifier == activity.id.calendarIdentifier)
        #expect(saved.sourceEventIdentifier == activity.id.sourceEventIdentifier)
        #expect(saved.occurrenceStart == activity.id.occurrenceStart)
    }

    @MainActor
    @Test func firstSaveUndoRemovesOnlyNewOverlay() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()

        let previous = try MinderOverlayStore.saveLocalDetails(
            .init(arrivalInstructions: "Use the west entrance."),
            for: activity,
            in: container.mainContext
        )
        #expect(previous == nil)

        let removed = try MinderOverlayStore.removeSnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            in: container.mainContext
        )
        #expect(removed?.detailText == "Use the west entrance.")
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext) == nil)
    }

    @MainActor
    @Test func updateAndUndoRestoreCompleteStructuredSnapshot() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()
        try MinderOverlayStore.setPackedItems(["Water"], for: activity, in: container.mainContext)
        try MinderOverlayStore.setCompletion(true, for: activity, in: container.mainContext)
        try MinderOverlayStore.keepAsNote(
            occurrenceKey: activity.id.occurrenceKey,
            reason: .missingOccurrence,
            in: container.mainContext
        )
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(
                arrivalInstructions: "Use west entrance.",
                people: ["Jordan"],
                localNotes: ["Bring form"],
                reminders: ["Leave at 3:15"],
                tasks: ["Text caregiver"]
            ),
            for: activity,
            in: container.mainContext
        )
        let original = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext)))

        let previous = try MinderOverlayStore.saveLocalDetails(
            .init(arrivalInstructions: "Use east entrance.", people: ["Sam"]),
            for: activity,
            in: container.mainContext
        )
        try MinderOverlayStore.restore(try #require(previous), in: container.mainContext)

        let restored = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext)))
        #expect(restored == original)
        #expect(restored.packedItems == ["Water"])
        #expect(restored.isComplete)
        #expect(restored.reviewState == .keptAsNote)
        #expect(restored.reviewReason == .missingOccurrence)
    }

    @MainActor
    @Test func removeLocalDetailsPreservesOtherOccurrenceState() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()
        try MinderOverlayStore.setPackedItems(["Water"], for: activity, in: container.mainContext)
        try MinderOverlayStore.setCompletion(true, for: activity, in: container.mainContext)
        try MinderOverlayStore.keepAsNote(
            occurrenceKey: activity.id.occurrenceKey,
            reason: .missingOccurrence,
            in: container.mainContext
        )
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(arrivalInstructions: "West entrance", people: ["Jordan"], localNotes: ["Form"], reminders: ["3:15"], tasks: ["Text"]),
            for: activity,
            in: container.mainContext
        )

        let previous = try MinderOverlayStore.removeLocalDetails(for: activity, in: container.mainContext)
        let saved = try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext))

        #expect(previous?.detailText == "West entrance")
        #expect(saved.detailText.isEmpty)
        #expect(saved.localPeople.isEmpty)
        #expect(saved.localNotes.isEmpty)
        #expect(saved.localReminders.isEmpty)
        #expect(saved.localTasks.isEmpty)
        #expect(saved.packedItems == ["Water"])
        #expect(saved.isComplete)
        #expect(saved.reviewState == .keptAsNote)
        #expect(saved.reviewReason == .missingOccurrence)
        #expect(saved.calendarIdentifier == activity.id.calendarIdentifier)
    }

    @MainActor
    @Test func sameSeriesOccurrencesKeepStructuredDetailsIsolated() throws {
        let container = try inMemoryContainer()
        let first = importedActivity()
        let next = importedActivity(start: date.addingTimeInterval(86_400))

        try MinderOverlayStore.saveLocalDetails(.init(people: ["Jordan"]), for: first, in: container.mainContext)
        try MinderOverlayStore.saveLocalDetails(.init(people: ["Sam"]), for: next, in: container.mainContext)

        #expect(try MinderOverlayStore.overlay(for: first.id, in: container.mainContext)?.localPeople == ["Jordan"])
        #expect(try MinderOverlayStore.overlay(for: next.id, in: container.mainContext)?.localPeople == ["Sam"])
        #expect(first.id.occurrenceKey != next.id.occurrenceKey)
    }

    @MainActor
    @Test func unmatchedPathsAndSnapshotRestoreRetainStructuredDetails() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(arrivalInstructions: "West entrance", people: ["Jordan"], localNotes: ["Form"], reminders: ["3:15"], tasks: ["Text"]),
            for: activity,
            in: container.mainContext
        )

        let beforeKeep = try MinderOverlayStore.keepAsNote(
            occurrenceKey: activity.id.occurrenceKey,
            reason: .missingOccurrence,
            in: container.mainContext
        )
        let removed = try MinderOverlayStore.removeSnapshot(occurrenceKey: activity.id.occurrenceKey, in: container.mainContext)
        try MinderOverlayStore.restore(try #require(removed), in: container.mainContext)
        let restored = try #require(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext))

        #expect(beforeKeep?.localPeople == ["Jordan"])
        #expect(restored.localPeople == ["Jordan"])
        #expect(restored.localNotes == ["Form"])
        #expect(restored.localReminders == ["3:15"])
        #expect(restored.localTasks == ["Text"])
        #expect(restored.reviewState == .keptAsNote)
    }

    @Test func legacyDetailOnlyOverlayDefaultsStructuredArraysToEmpty() {
        let overlay = MinderOverlay(occurrenceKey: "legacy", detailText: "Existing detail")
        overlay.localPeopleStorage = nil
        overlay.localNotesStorage = nil
        overlay.localRemindersStorage = nil
        overlay.localTasksStorage = nil

        #expect(overlay.localPeople.isEmpty)
        #expect(overlay.localNotes.isEmpty)
        #expect(overlay.localReminders.isEmpty)
        #expect(overlay.localTasks.isEmpty)
    }

    @MainActor
    @Test func fileBackedContainerReopensStructuredValuesAndAttentionOverride() throws {
        let directory = URL.temporaryDirectory.appending(path: "MinderOverlayStructuredDetails-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "MinderOverlay.store")
        let schema = Schema([MinderOverlay.self])
        let activity = importedActivity()

        do {
            let configuration = ModelConfiguration(schema: schema, url: storeURL)
            let container = try ModelContainer(for: schema, configurations: [configuration])
            _ = try MinderOverlayStore.saveLocalDetails(
                .init(arrivalInstructions: "West entrance", people: ["Jordan"], localNotes: ["Form"], reminders: ["3:15"], tasks: ["Text"]),
                for: activity,
                in: container.mainContext
            )
            _ = try MinderOverlayStore.setAttention(.hiddenToday, for: activity, in: container.mainContext)
        }

        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        let reopened = try ModelContainer(for: schema, configurations: [configuration])
        let overlay = try #require(try MinderOverlayStore.overlay(for: activity.id, in: reopened.mainContext))
        let snapshot = MinderOverlayStore.snapshot(of: overlay)

        #expect(snapshot.occurrenceKey == activity.id.occurrenceKey)
        #expect(snapshot.detailText == "West entrance")
        #expect(snapshot.localPeople == ["Jordan"])
        #expect(snapshot.localNotes == ["Form"])
        #expect(snapshot.localReminders == ["3:15"])
        #expect(snapshot.localTasks == ["Text"])
        #expect(snapshot.calendarIdentifier == activity.id.calendarIdentifier)
        #expect(snapshot.sourceEventIdentifier == activity.id.sourceEventIdentifier)
        #expect(snapshot.occurrenceStart == activity.id.occurrenceStart)
        #expect(snapshot.attentionOverride == .hiddenToday)
        #expect(MinderOverlayStore.attention(for: activity, overlay: overlay) == .hiddenToday)
    }

    @MainActor
    @Test func emptyDraftIsRejectedBeforeCreatingAnOverlay() throws {
        let container = try inMemoryContainer()
        let activity = importedActivity()

        #expect(throws: MinderOverlayStore.Error.emptyLocalDetails) {
            try MinderOverlayStore.saveLocalDetails(.init(), for: activity, in: container.mainContext)
        }
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: container.mainContext) == nil)
    }

    @MainActor
    private func inMemoryContainer() throws -> ModelContainer {
        let schema = Schema([MinderOverlay.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func importedActivity(start: Date? = nil) -> ActivityOccurrence {
        let occurrenceStart = start ?? date
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "family-calendar",
                sourceEventIdentifier: "recurring-school-pickup",
                occurrenceStart: occurrenceStart
            ),
            childName: "Jordan",
            emoji: "🎒",
            color: .sunflower,
            title: "School pickup",
            start: occurrenceStart,
            end: occurrenceStart.addingTimeInterval(1_800),
            locationName: "North School",
            locationAddress: nil,
            packingItems: ["Water"],
            notes: ["Calendar source note"],
            sourceCalendarTitle: "Caregiver"
        )
    }
}
