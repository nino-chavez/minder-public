import Foundation
import SwiftData
import Testing
@testable import Minder

struct MinderActivityTests {
    private enum ForcedAppearanceSaveFailure: Error { case failed }
    private enum ForcedActivitySaveFailure: Error { case failed }

    @Test func reviewFactPartitionKeepsPresentFactsPrimaryAndNamesAbsentOptionalFields() {
        let partition = ReviewFactPartition(
            presentFacts: [
                .init(id: "notes", label: "Notes", value: "Bring passport")
            ],
            optionalLabels: ["People", "Notes", "Things to bring", "Reminders", "Tasks"]
        )

        #expect(partition.presentFacts.map(\.label) == ["Notes"])
        #expect(partition.absentOptionalLabels == ["People", "Things to bring", "Reminders", "Tasks"])
        #expect(partition.absentSummaryTitle == "Optional details not added (4)")
    }

    @Test func reviewFactPartitionOmitsAbsentSummaryWhenEveryOptionalFactIsPresent() {
        let partition = ReviewFactPartition(
            presentFacts: [
                .init(id: "people", label: "People", value: "Nino"),
                .init(id: "notes", label: "Notes", value: "Bring passport")
            ],
            optionalLabels: ["People", "Notes"]
        )

        #expect(!partition.hasAbsentOptionalFacts)
        #expect(partition.absentOptionalLabels.isEmpty)
    }

    @Test func reviewSaveEffectKeepsThePendingLocalEffectExplicit() {
        #expect(
            ReviewSaveEffect.message(scheduleKind: .task, isEditingExistingActivity: false)
                == "Choosing Save task will save this task in Minder. Calendar stays unchanged."
        )
        #expect(
            ReviewSaveEffect.message(scheduleKind: .timed, isEditingExistingActivity: false)
                == "Choosing Save activity will save this activity in Minder. Calendar stays unchanged."
        )
        #expect(
            ReviewSaveEffect.message(scheduleKind: .task, isEditingExistingActivity: true)
                == "Choosing Save changes will update this task in Minder. Calendar stays unchanged."
        )
        #expect(
            ReviewSaveEffect.message(scheduleKind: .timed, isEditingExistingActivity: true)
                == "Choosing Save changes will update this activity in Minder. Calendar stays unchanged."
        )
    }

    @MainActor
    @Test func minderOwnedAttentionDefaultsPersistsAndSurvivesSnapshotRestore() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Book airport parking")
        context.insert(activity)
        try context.save()

        #expect(activity.attention == .priority)

        let previous = try MinderActivityStore.setAttention(.hiddenToday, for: activity, in: context)
        let snapshot = MinderActivityStore.snapshot(of: activity)
        _ = try MinderActivityStore.remove(activity, in: context)
        let restored = try MinderActivityStore.restore(snapshot, in: context)

        #expect(previous == .priority)
        #expect(restored.attention == .hiddenToday)
        #expect(!restored.attention.isVisibleInToday)
        #expect(!restored.attention.canLeadToday)
    }

    @MainActor
    @Test func minderOwnedInformationalAttentionIsLocalAndUndoable() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Read travel policy")
        context.insert(activity)
        try context.save()

        let previous = try MinderActivityStore.setAttention(.informational, for: activity, in: context)
        _ = try MinderActivityStore.setAttention(previous, for: activity, in: context)

        #expect(activity.attention == .priority)
    }

    @MainActor
    @Test func minderOwnedAttentionReopensFromPersistentStorage() throws {
        let directory = URL.temporaryDirectory.appending(path: "MinderActivityAttention-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "MinderActivity.store")
        let schema = Schema([MinderActivity.self])
        let id = UUID()

        do {
            let container = try ModelContainer(
                for: schema,
                configurations: [ModelConfiguration(schema: schema, url: storeURL)]
            )
            let activity = scheduledActivity(id: id, title: "Check flight status")
            container.mainContext.insert(activity)
            try container.mainContext.save()
            _ = try MinderActivityStore.setAttention(.informational, for: activity, in: container.mainContext)
        }

        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, url: storeURL)]
        )
        let descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == id })
        let reopened = try #require(try container.mainContext.fetch(descriptor).first)

        #expect(reopened.attention == .informational)
    }

    @MainActor
    @Test func untimedKindsClearDormantAttentionAndSchedulingThemStartsVisible() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Call the dentist")
        context.insert(activity)
        try context.save()
        _ = try MinderActivityStore.setAttention(.hiddenToday, for: activity, in: context)

        var taskDraft = MinderActivityDraft(activity: activity)
        taskDraft.scheduleKind = .task
        taskDraft.start = nil
        taskDraft.end = nil
        _ = try MinderActivityStore.apply(taskDraft, to: activity, in: context)

        #expect(activity.scheduleKind == .task)
        #expect(activity.attention == .priority)

        var scheduledDraft = MinderActivityDraft(activity: activity)
        scheduledDraft.scheduleKind = .timed
        scheduledDraft.start = Date(timeIntervalSince1970: 1_800_000_000)
        scheduledDraft.end = Date(timeIntervalSince1970: 1_800_003_600)
        _ = try MinderActivityStore.apply(scheduledDraft, to: activity, in: context)

        #expect(activity.scheduleKind == .timed)
        #expect(activity.attention == .priority)
    }

    @Test func todayPresentationInputFiltersByExactDayAndSelectedPersonBeforeGrouping() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        let selectedDay = calendar.startOfDay(for: reference)
        let current = importedActivity(
            id: "harper-current",
            title: "Study group",
            start: reference.addingTimeInterval(-900),
            childName: "Harper"
        )
        let otherPerson = importedActivity(
            id: "maya-current",
            title: "Maya practice",
            start: reference.addingTimeInterval(-600),
            childName: "Maya"
        )
        let anotherDay = importedActivity(
            id: "harper-tomorrow",
            title: "Tomorrow appointment",
            start: reference.addingTimeInterval(86_400),
            childName: "Harper"
        )
        let ownedID = UUID()
        let ownedNext = MinderActivity(
            id: ownedID,
            title: "Dinner",
            scheduleKind: .timed,
            start: reference.addingTimeInterval(3_600),
            end: reference.addingTimeInterval(5_400),
            people: ["Harper"]
        )
        let ownedOtherPerson = MinderActivity(
            title: "Maya pickup",
            scheduleKind: .timed,
            start: reference.addingTimeInterval(4_500),
            end: reference.addingTimeInterval(6_300),
            people: ["Maya"]
        )
        let unscheduled = MinderActivity(
            title: "Call the dentist",
            scheduleKind: .unscheduled,
            people: ["Harper"]
        )

        let timeline = TodayPresentationInput(
            importedActivities: [anotherDay, otherPerson, current],
            minderActivities: [unscheduled, ownedOtherPerson, ownedNext],
            selectedDay: selectedDay,
            selectedPerson: "Harper",
            referenceDate: reference,
            calendar: calendar
        ).timeline

        #expect(timeline.activeItems.map(\.id) == [
            "calendar:\(current.id.occurrenceKey)",
            "minder:\(ownedID.uuidString)",
        ])
        #expect(timeline.current?.id == "calendar:\(current.id.occurrenceKey)")
        #expect(timeline.concurrent.isEmpty)
        #expect(timeline.upNext?.id == "minder:\(ownedID.uuidString)")
        #expect(timeline.allDay.isEmpty)
        #expect(timeline.earlier.isEmpty)
        #expect(timeline.later.isEmpty)
    }

    @Test func mixedTodayTimelineUsesBothSourcesWithoutRepeatingTheCurrentOrNextActivity() throws {
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        let day = Calendar.current.startOfDay(for: reference)
        let current = MinderActivity(
            id: UUID(uuidString: "449778E3-64B0-4FD2-B507-DB48C70117F8")!,
            title: "Study block",
            scheduleKind: .timed,
            start: reference.addingTimeInterval(-1_800),
            end: reference.addingTimeInterval(1_800),
            people: ["Harper"]
        )
        let next = importedActivity(
            id: "calendar-next",
            title: "Pickup",
            start: reference.addingTimeInterval(2_700)
        )
        let later = MinderActivity(
            id: UUID(uuidString: "A28A39B9-CE53-4C2B-8170-5DFCD64174E8")!,
            title: "Dinner",
            scheduleKind: .timed,
            start: reference.addingTimeInterval(7_200),
            end: reference.addingTimeInterval(10_800)
        )

        let timeline = TodayTimeline(
            items: [.minder(later), .calendar(next), .minder(current)],
            day: day,
            referenceDate: reference
        )

        #expect(timeline.current?.id == "minder:\(current.id.uuidString)")
        #expect(timeline.upNext?.id == "calendar:\(next.id.occurrenceKey)")
        #expect(timeline.later.map(\.id) == ["minder:\(later.id.uuidString)"])
        #expect(timeline.earlier.isEmpty)
        #expect(timeline.current?.provenanceLabel == "In Minder · My day · editable")
        #expect(timeline.upNext?.provenanceLabel == "From Test calendar · Shapes my day · read-only")
    }

    @Test func referenceCalendarsStayVisibleWithoutDisplacingRightNowOrUpNext() {
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        let day = Calendar.current.startOfDay(for: reference)
        let current = importedActivity(
            id: "current-work",
            title: "Work meeting",
            start: reference.addingTimeInterval(-600)
        )
        let next = importedActivity(
            id: "next-personal",
            title: "Dentist",
            start: reference.addingTimeInterval(3_600)
        )
        let referenceCurrent = importedActivity(
            id: "reference-current",
            title: "Family calendar block",
            start: reference.addingTimeInterval(-900),
            role: .reference
        )
        let referenceSooner = importedActivity(
            id: "reference-sooner",
            title: "Spouse appointment",
            start: reference.addingTimeInterval(1_200),
            role: .reference
        )

        let timeline = TodayTimeline(
            items: [
                .calendar(referenceSooner),
                .calendar(next),
                .calendar(referenceCurrent),
                .calendar(current),
            ],
            day: day,
            referenceDate: reference
        )

        #expect(timeline.current?.title == "Work meeting")
        #expect(timeline.upNext?.title == "Dentist")
        #expect(timeline.concurrent.isEmpty)
        #expect(timeline.reference.map(\.title) == ["Family calendar block", "Spouse appointment"])
        #expect(timeline.hasDrivingItems)
        #expect(timeline.hasReferenceItems)
    }

    @Test func todayTimelineKeepsAllDaySeparateAndOmitsCanceledCalendarOccurrences() {
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        let day = Calendar.current.startOfDay(for: reference)
        var canceled = importedActivity(
            id: "canceled",
            title: "Canceled appointment",
            start: reference.addingTimeInterval(3_600)
        )
        canceled.sourceStatus = .canceled
        var allDay = importedActivity(
            id: "all-day",
            title: "School closed",
            start: day
        )
        allDay.isAllDay = true

        let timeline = TodayTimeline(
            items: [.calendar(canceled), .calendar(allDay)],
            day: day,
            referenceDate: reference
        )

        #expect(timeline.activeItems.map(\.title) == ["School closed"])
        #expect(timeline.allDay.map(\.title) == ["School closed"])
        #expect(timeline.current?.id == nil)
        #expect(timeline.upNext?.id == nil)
        #expect(timeline.later.isEmpty)
    }

    @Test func endedAppointmentMovesToEarlierInsteadOfRemainingUpNext() {
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        let day = Calendar.current.startOfDay(for: reference)
        let ended = importedActivity(
            id: "ended-appointment",
            title: "Eye doctor appointment",
            start: reference.addingTimeInterval(-7_200)
        )
        let upcoming = importedActivity(
            id: "upcoming-appointment",
            title: "Pickup",
            start: reference.addingTimeInterval(3_600)
        )

        let timeline = TodayTimeline(
            items: [.calendar(ended), .calendar(upcoming)],
            day: day,
            referenceDate: reference
        )

        #expect(timeline.current == nil)
        #expect(timeline.upNext?.id == "calendar:\(upcoming.id.occurrenceKey)")
        #expect(timeline.earlier.map(\.id) == ["calendar:\(ended.id.occurrenceKey)"])
    }

    @MainActor
    @Test func titleOnlyActivityCanBeSavedAsUnscheduled() throws {
        let context = try testContext()
        var draft = MinderActivityDraft.new()
        draft.title = "Call the dentist"
        draft.scheduleKind = .unscheduled

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)

        #expect(saved.title == "Call the dentist")
        #expect(saved.scheduleKind == .unscheduled)
        #expect(saved.start == nil)
        #expect(saved.end == nil)
    }

    @MainActor
    @Test func taskIsUntimedAndNeverEntersTheActivityTimeline() throws {
        let context = try testContext()
        let reference = Date(timeIntervalSince1970: 1_800_000_000)
        var draft = MinderActivityDraft.new(on: reference)
        draft.title = "Return library books"
        draft.scheduleKind = .task

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)
        let timeline = TodayPresentationInput(
            importedActivities: [],
            minderActivities: [saved],
            selectedDay: Calendar.current.startOfDay(for: reference),
            selectedPerson: "All",
            referenceDate: reference
        ).timeline

        #expect(saved.scheduleKind == .task)
        #expect(saved.start == nil)
        #expect(saved.end == nil)
        #expect(!saved.occurs(on: reference))
        #expect(timeline.activeItems.isEmpty)
    }

    @MainActor
    @Test func taskRetainsItsUntimedKindWhenDuplicatedAndRestored() throws {
        let context = try testContext()
        var draft = MinderActivityDraft.new()
        draft.title = "Call the dentist"
        draft.scheduleKind = .task

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)
        let snapshot = MinderActivityStore.snapshot(of: saved)
        let duplicate = try MinderActivityStore.duplicate(saved, in: context)
        _ = try MinderActivityStore.remove(saved, in: context)
        let restored = try MinderActivityStore.restore(snapshot, in: context)

        #expect(duplicate.scheduleKind == .task)
        #expect(duplicate.start == nil)
        #expect(restored.scheduleKind == .task)
        #expect(restored.end == nil)
    }

    @MainActor
    @Test func unscheduledActivitiesAreGloballyVisibleAndRetainIdentityThroughSnapshotRestoreAndDuplicate() throws {
        let context = try testContext()
        let day = Date(timeIntervalSince1970: 1_787_252_400)
        var draft = MinderActivityDraft.new(on: day)
        draft.title = "Call the dentist"
        draft.scheduleKind = .unscheduled

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)
        #expect(!saved.occurs(on: day))
        #expect(!saved.occurs(on: day.addingTimeInterval(86_400)))

        let snapshot = MinderActivityStore.snapshot(of: saved)
        let duplicate = try MinderActivityStore.duplicate(saved, in: context)
        #expect(duplicate.id != saved.id)
        #expect(duplicate.scheduleKind == .unscheduled)
        #expect(duplicate.start == nil)

        _ = try MinderActivityStore.remove(saved, in: context)
        let restored = try MinderActivityStore.restore(snapshot, in: context)
        #expect(restored.id == snapshot.id)
        #expect(restored.scheduleKind == .unscheduled)
        #expect(restored.start == nil)
        #expect(restored.end == nil)
    }

    @MainActor
    @Test func scheduledActivityKeepsItsOwnIdentityAndSelectedDay() throws {
        let context = try testContext()
        let day = Date(timeIntervalSince1970: 1_787_252_400)
        var draft = MinderActivityDraft.new(on: day)
        draft.title = "Class"

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)

        #expect(saved.occurs(on: day))
        #expect(saved.id != UUID())
        #expect(saved.scheduleKind == .timed)
    }

    @MainActor
    @Test func reviewedShareRetryUsesStableEnvelopeIdentity() throws {
        let context = try testContext()
        let sharedID = UUID(uuidString: "CA9C0827-9B3E-4AEF-BFF4-B67EBF9F1AC2")!
        var draft = MinderActivityDraft.new()
        draft.title = "Massage"
        draft.scheduleKind = .unscheduled

        let first = try MinderActivityStore.apply(draft, to: nil, in: context, newActivityID: sharedID)
        let retry = try MinderActivityStore.apply(draft, to: nil, in: context, newActivityID: sharedID)
        let matches = try context.fetch(FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == sharedID }))

        #expect(first.id == sharedID)
        #expect(retry.id == sharedID)
        #expect(matches.count == 1)
    }

    @MainActor
    @Test func duplicateAndRestoreUseIndependentStableIDs() throws {
        let context = try testContext()
        var draft = MinderActivityDraft.new()
        draft.title = "Workout"
        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)

        let duplicate = try MinderActivityStore.duplicate(saved, in: context)
        #expect(duplicate.id != saved.id)
        #expect(duplicate.title == saved.title)
        #expect(!duplicate.isComplete)

        let previousCompletion = try MinderActivityStore.setCompletion(true, for: saved, in: context)
        #expect(!previousCompletion)
        #expect(saved.isComplete)
        let snapshot = try MinderActivityStore.remove(saved, in: context)
        let restored = try MinderActivityStore.restore(snapshot, in: context)
        #expect(restored.id == snapshot.id)
        #expect(restored.title == "Workout")
        #expect(restored.isComplete)
    }

    @MainActor
    @Test func customColorSurvivesEditSnapshotRestoreAndDuplicate() throws {
        let context = try testContext()
        let custom = try #require(ActivityColor(rawValue: "#a1b2c3"))
        var draft = MinderActivityDraft.new()
        draft.title = "Art class"
        draft.color = custom

        let saved = try MinderActivityStore.apply(draft, to: nil, in: context)
        #expect(saved.colorRaw == "#A1B2C3")

        let duplicate = try MinderActivityStore.duplicate(saved, in: context)
        #expect(duplicate.color == custom)

        let snapshot = MinderActivityStore.snapshot(of: saved)
        var edited = MinderActivityDraft(activity: saved)
        edited.color = .berry
        _ = try MinderActivityStore.apply(edited, to: saved, in: context)
        #expect(saved.color == .berry)

        let editedSnapshot = MinderActivityStore.snapshot(of: saved)
        let removed = try MinderActivityStore.remove(saved, in: context)
        #expect(removed == editedSnapshot)
        let restored = try MinderActivityStore.restore(snapshot, in: context)
        #expect(restored.color == custom)
        #expect(restored.colorRaw == "#A1B2C3")
    }

    @MainActor
    @Test func usingDefaultAppearancePreservesEveryOtherMinderActivityFieldAndCanBeUndone() throws {
        let schema = Schema([MinderActivity.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let id = UUID(uuidString: "571EB77D-8F0A-42EF-9D3B-4C9D73A1649A")!
        let createdAt = Date(timeIntervalSince1970: 1_787_252_400)
        let updatedAt = createdAt.addingTimeInterval(60)
        let start = createdAt.addingTimeInterval(3_600)
        let activity = MinderActivity(
            id: id,
            title: "Swim practice",
            scheduleKind: .timed,
            start: start,
            end: start.addingTimeInterval(5_400),
            timeZoneIdentifier: "America/Chicago",
            locationName: "Community pool",
            people: ["Harper", "Avery"],
            notes: ["Use lane three"],
            packingItems: ["Goggles", "Towel"],
            packedItemNames: ["Goggles"],
            reminders: ["Leave at 4:15"],
            tasks: ["Check in"],
            emoji: "🏊",
            colorRaw: ActivityColor.sky.rawValue,
            isComplete: true,
            createdAt: createdAt,
            updatedAt: updatedAt
        )
        let sibling = MinderActivity(title: "Unrelated", emoji: "🎵", colorRaw: ActivityColor.berry.rawValue)
        context.insert(activity)
        context.insert(sibling)
        try context.save()
        let siblingBefore = MinderActivityStore.snapshot(of: sibling)

        let previous = try MinderActivityStore.useDefaultAppearance(
            for: activity,
            in: context,
            now: updatedAt.addingTimeInterval(60)
        )

        let reopenedContext = ModelContext(container)
        let descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == id })
        let reset = try #require(try reopenedContext.fetch(descriptor).first)
        #expect(reset.emoji == MinderActivity.defaultEmoji)
        #expect(reset.color == MinderActivity.defaultColor)
        #expect(reset.id == id)
        #expect(reset.title == "Swim practice")
        #expect(reset.scheduleKind == .timed)
        #expect(reset.start == start)
        #expect(reset.end == start.addingTimeInterval(5_400))
        #expect(reset.timeZoneIdentifier == "America/Chicago")
        #expect(reset.locationName == "Community pool")
        #expect(reset.people == ["Harper", "Avery"])
        #expect(reset.notes == ["Use lane three"])
        #expect(reset.packingItems == ["Goggles", "Towel"])
        #expect(reset.packedItemNames == ["Goggles"])
        #expect(reset.reminders == ["Leave at 4:15"])
        #expect(reset.tasks == ["Check in"])
        #expect(reset.isComplete)
        #expect(reset.createdAt == createdAt)
        #expect(MinderActivityStore.snapshot(of: sibling) == siblingBefore)

        #expect(throws: MinderActivityStore.Error.appearanceIdentityMismatch) {
            try MinderActivityStore.restoreAppearance(previous, to: sibling, in: reopenedContext)
        }
        #expect(MinderActivityStore.snapshot(of: sibling) == siblingBefore)

        try MinderActivityStore.restoreAppearance(previous, to: reset, in: reopenedContext)
        let undoContext = ModelContext(container)
        let restored = try #require(try undoContext.fetch(descriptor).first)
        #expect(restored.emoji == "🏊")
        #expect(restored.color == .sky)
        #expect(restored.updatedAt == updatedAt)
        #expect(restored.id == id)
        #expect(restored.isComplete)
        #expect(restored.packedItemNames == ["Goggles"])
    }

    @MainActor
    @Test func defaultAppearanceReceiptCapturesExactStateAndRefusesStaleUndo() throws {
        let context = try testContext()
        let activity = MinderActivity(title: "Swim", emoji: "🏊", colorRaw: ActivityColor.sky.rawValue)
        context.insert(activity)
        try context.save()

        let receipt = try MinderActivityStore.useDefaultAppearanceWithReceipt(
            for: activity,
            in: context,
            now: Date(timeIntervalSince1970: 1_800_000_100)
        )
        #expect(receipt.previous.emoji == "🏊")
        #expect(receipt.current.emoji == MinderActivity.defaultEmoji)
        #expect(MinderActivityStore.matchesCurrentAppearance(receipt, for: activity))

        _ = try MinderActivityStore.useDefaultAppearance(
            for: activity,
            in: context,
            now: Date(timeIntervalSince1970: 1_800_000_200)
        )
        #expect(!MinderActivityStore.matchesCurrentAppearance(receipt, for: activity))
        #expect(try !MinderActivityStore.undoAppearance(receipt, for: activity, in: context))
        #expect(activity.emoji == MinderActivity.defaultEmoji)
    }

    @MainActor
    @Test func failedMinderAppearanceDefaultAndRestoreRollBackBeforeLaterSave() throws {
        let context = try testContext()
        let activity = MinderActivity(title: "Swim", emoji: "🏊", colorRaw: ActivityColor.sky.rawValue)
        let sibling = MinderActivity(title: "Music", emoji: "🎵", colorRaw: ActivityColor.berry.rawValue)
        context.insert(activity)
        context.insert(sibling)
        try context.save()
        let original = MinderActivityStore.appearanceSnapshot(of: activity)

        #expect(throws: ForcedAppearanceSaveFailure.failed) {
            try MinderActivityStore.useDefaultAppearance(
                for: activity,
                in: context,
                saving: { throw ForcedAppearanceSaveFailure.failed }
            )
        }
        #expect(activity.emoji == "🏊")

        _ = try MinderActivityStore.useDefaultAppearance(for: activity, in: context)
        #expect(throws: ForcedAppearanceSaveFailure.failed) {
            try MinderActivityStore.restoreAppearance(
                original,
                to: activity,
                in: context,
                saving: { throw ForcedAppearanceSaveFailure.failed }
            )
        }

        _ = try MinderActivityStore.setCompletion(true, for: sibling, in: context)
        #expect(activity.emoji == MinderActivity.defaultEmoji)
        #expect(sibling.isComplete)
    }

    @MainActor
    @Test func failedExistingActivityApplyRestoresExactStateBeforeAnUnrelatedSave() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Original")
        let sibling = MinderActivity(title: "Sibling")
        context.insert(activity)
        context.insert(sibling)
        try context.save()
        let original = MinderActivityStore.snapshot(of: activity)
        var edited = MinderActivityDraft(activity: activity)
        edited.title = "Edited"
        edited.locationName = "New place"

        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.apply(
                edited,
                to: activity,
                in: context,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        #expect(MinderActivityStore.snapshot(of: activity) == original)

        _ = try MinderActivityStore.setCompletion(true, for: sibling, in: context)
        #expect(MinderActivityStore.snapshot(of: activity) == original)
        #expect(sibling.isComplete)
    }

    @MainActor
    @Test func failedNewActivityApplyDoesNotLeakIntoLaterSave() throws {
        let context = try testContext()
        let stableID = UUID()
        var draft = MinderActivityDraft.new()
        draft.title = "Do not leak"
        draft.scheduleKind = .unscheduled

        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.apply(
                draft,
                to: nil,
                in: context,
                newActivityID: stableID,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        let sibling = MinderActivity(title: "Sibling")
        context.insert(sibling)
        try context.save()
        let descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == stableID })
        #expect(try context.fetch(descriptor).isEmpty)
    }

    @MainActor
    @Test func failedRemoveRestoresExactStateBeforeAnUnrelatedSave() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Keep me")
        let sibling = MinderActivity(title: "Sibling")
        context.insert(activity)
        context.insert(sibling)
        try context.save()
        let original = MinderActivityStore.snapshot(of: activity)

        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.remove(
                activity,
                in: context,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        _ = try MinderActivityStore.setCompletion(true, for: sibling, in: context)
        let activityID = activity.id
        let descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == activityID })
        let restored = try #require(try context.fetch(descriptor).first)
        #expect(MinderActivityStore.snapshot(of: restored) == original)
        #expect(sibling.isComplete)
    }

    @MainActor
    @Test func failedFieldMutationsRestoreExactStateBeforeLaterSaves() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Appointment")
        let sibling = MinderActivity(title: "Sibling")
        context.insert(activity)
        context.insert(sibling)
        try context.save()
        let original = MinderActivityStore.snapshot(of: activity)

        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.setCompletion(
                true, for: activity, in: context,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        #expect(MinderActivityStore.snapshot(of: activity) == original)
        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.setAttention(
                .hiddenToday, for: activity, in: context,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        #expect(MinderActivityStore.snapshot(of: activity) == original)
        #expect(throws: ForcedActivitySaveFailure.failed) {
            try MinderActivityStore.setPackedItemNames(
                ["Passport"], for: activity, in: context,
                persistence: { throw ForcedActivitySaveFailure.failed }
            )
        }
        #expect(MinderActivityStore.snapshot(of: activity) == original)

        _ = try MinderActivityStore.setCompletion(true, for: sibling, in: context)
        #expect(MinderActivityStore.snapshot(of: activity) == original)
        #expect(sibling.isComplete)
    }

    @MainActor
    @Test func fullStateReceiptsRefuseStaleUndoAfterActivityChangesToTask() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Call dentist")
        context.insert(activity)
        try context.save()

        let receipt = try MinderActivityStore.setAttentionWithReceipt(
            .hiddenToday,
            for: activity,
            in: context,
            now: Date(timeIntervalSince1970: 1_800_000_100)
        )
        #expect(receipt.previous.draft.scheduleKind == .timed)
        #expect(receipt.current.attention == .hiddenToday)
        #expect(MinderActivityStore.matchesCurrent(receipt, for: activity))

        var task = MinderActivityDraft(activity: activity)
        task.scheduleKind = .task
        task.start = nil
        task.end = nil
        _ = try MinderActivityStore.apply(task, to: activity, in: context)

        #expect(!MinderActivityStore.matchesCurrent(receipt, for: activity))
        #expect(try !MinderActivityStore.undo(receipt, for: activity, in: context))
        #expect(activity.scheduleKind == .task)
        #expect(activity.attention == .priority)
    }

    @MainActor
    @Test func fullStateReceiptTargetsOneActivityAndRestoresOnlyExactCurrentState() throws {
        let context = try testContext()
        let activity = MinderActivity(title: "Swim", packingItems: ["Towel"])
        let sibling = MinderActivity(title: "Gym")
        context.insert(activity)
        context.insert(sibling)
        try context.save()

        let receipt = try MinderActivityStore.setPackedItemNamesWithReceipt(
            ["Towel"], for: activity, in: context
        )
        #expect(receipt.previous.packedItemNames.isEmpty)
        #expect(receipt.current.packedItemNames == ["Towel"])
        #expect(receipt.previous.id == activity.id)
        #expect(throws: MinderActivityStore.Error.activityIdentityMismatch) {
            try MinderActivityStore.undo(receipt, for: sibling, in: context)
        }
        #expect(try MinderActivityStore.undo(receipt, for: activity, in: context))
        #expect(activity.packedItemNames.isEmpty)
        #expect(sibling.packedItemNames.isEmpty)
    }

    @MainActor
    @Test func completionReceiptCapturesWholeStateAndSupportsGuardedUndo() throws {
        let context = try testContext()
        let activity = scheduledActivity(title: "Finish report")
        activity.notes = ["Send before lunch"]
        context.insert(activity)
        try context.save()

        let receipt = try MinderActivityStore.setCompletionWithReceipt(
            true,
            for: activity,
            in: context,
            now: Date(timeIntervalSince1970: 1_800_000_100)
        )

        #expect(!receipt.previous.isComplete)
        #expect(receipt.current.isComplete)
        #expect(receipt.previous.draft.notes == ["Send before lunch"])
        #expect(receipt.current.draft.notes == ["Send before lunch"])
        #expect(try MinderActivityStore.undo(receipt, for: activity, in: context))
        #expect(!activity.isComplete)
    }

    @MainActor
    @Test func invalidTimeRangeIsRejectedBeforePersistence() throws {
        let context = try testContext()
        var draft = MinderActivityDraft.new()
        draft.title = "Appointment"
        draft.end = draft.start

        #expect(throws: MinderActivityValidationError.invalidRange) {
            try MinderActivityStore.apply(draft, to: nil, in: context)
        }
    }

    @MainActor
    @Test func minderPackingToggleStatePersistsOnItsOwnActivityAndCanBeRestored() throws {
        let context = try testContext()
        let first = MinderActivity(title: "Swim", packingItems: ["Towel", "Goggles"])
        let second = MinderActivity(title: "Gym", packingItems: ["Towel"])
        context.insert(first)
        context.insert(second)
        try context.save()

        let previous = try MinderActivityStore.setPackedItemNames(["Towel"], for: first, in: context)
        #expect(previous.isEmpty)
        #expect(first.packedItemNames == ["Towel"])
        #expect(second.packedItemNames.isEmpty)

        let priorToUndo = try MinderActivityStore.setPackedItemNames(previous, for: first, in: context)
        #expect(priorToUndo == ["Towel"])
        #expect(first.packedItemNames.isEmpty)
        #expect(second.packedItemNames.isEmpty)
    }

    @MainActor
    @Test func editingPackingRowsPrunesRemovedPackedStateAndKeepsUnchangedRows() throws {
        let context = try testContext()
        let activity = MinderActivity(
            title: "Swim",
            packingItems: ["Towel", "Goggles"],
            packedItemNames: ["Towel", "Goggles"]
        )
        context.insert(activity)
        try context.save()

        var draft = MinderActivityDraft(activity: activity)
        draft.packingItems = ["Towel", "Swimsuit"]
        _ = try MinderActivityStore.apply(draft, to: activity, in: context)

        #expect(activity.packingItems == ["Towel", "Swimsuit"])
        #expect(activity.packedItemNames == ["Towel"])
    }

    @MainActor
    @Test func importedPackingStateIsScopedToTheExactOccurrenceAndUndoRemovesNewOverlay() throws {
        let schema = Schema([MinderOverlay.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let first = importedActivity(id: "same-source", title: "Pickup", start: start)
        let second = importedActivity(id: "same-source", title: "Pickup", start: start.addingTimeInterval(86_400))

        let previous = try MinderOverlayStore.togglePackedItem("Backpack", for: first, in: context)
        #expect(previous == nil)
        #expect(try MinderOverlayStore.overlay(for: first.id, in: context)?.packedItems == ["Backpack"])
        #expect(try MinderOverlayStore.overlay(for: second.id, in: context) == nil)

        try MinderOverlayStore.removeSnapshot(occurrenceKey: first.id.occurrenceKey, in: context)
        #expect(try MinderOverlayStore.overlay(for: first.id, in: context) == nil)
    }

    @MainActor
    private func testContext() throws -> ModelContext {
        let schema = Schema([MinderActivity.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        return ModelContext(container)
    }

    private func importedActivity(
        id: String,
        title: String,
        start: Date,
        childName: String = "Unassigned",
        role: CalendarAttentionRole = .myDay
    ) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "test-calendar",
                sourceEventIdentifier: id,
                occurrenceStart: start
            ),
            childName: childName,
            emoji: "📅",
            color: .lavender,
            title: title,
            start: start,
            end: start.addingTimeInterval(1_800),
            locationName: "Test place",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Test calendar",
            sourceAttentionRole: role
        )
    }

    private func scheduledActivity(id: UUID = UUID(), title: String) -> MinderActivity {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return MinderActivity(
            id: id,
            title: title,
            scheduleKind: .timed,
            start: start,
            end: start.addingTimeInterval(3_600)
        )
    }
}
