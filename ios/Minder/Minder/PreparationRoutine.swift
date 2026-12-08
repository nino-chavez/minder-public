import Foundation
import SwiftData

@Model
final class PreparationRoutine {
    @Attribute(.unique) var id: UUID
    var title: String
    var activityKind: String?
    var packingItems: [String]
    var handoffNote: String?
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), title: String, activityKind: String? = nil, packingItems: [String] = [], handoffNote: String? = nil, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.activityKind = activityKind
        self.packingItems = packingItems
        self.handoffNote = handoffNote
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct PreparationRoutineDraft: Equatable {
    var title = ""
    var activityKind = ""
    var packingItems: [String] = []
    var handoffNote = ""

    init(routine: PreparationRoutine? = nil) {
        title = routine?.title ?? ""
        activityKind = routine?.activityKind ?? ""
        packingItems = routine?.packingItems ?? []
        handoffNote = routine?.handoffNote ?? ""
    }
}

enum PreparationRoutineError: Error, Equatable { case missingTitle, emptyRoutine }

struct PreparationRoutineSnapshot: Equatable {
    let id: UUID; let title: String; let activityKind: String?; let packingItems: [String]; let handoffNote: String?; let createdAt: Date; let updatedAt: Date
}

@MainActor
enum PreparationRoutineStore {
    static func validate(_ draft: PreparationRoutineDraft) throws {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PreparationRoutineError.missingTitle }
        guard !normalized(draft.packingItems).isEmpty || !draft.handoffNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw PreparationRoutineError.emptyRoutine }
    }

    @discardableResult
    static func save(_ draft: PreparationRoutineDraft, to routine: PreparationRoutine?, in context: ModelContext, now: Date = .now) throws -> PreparationRoutine {
        try validate(draft)
        let saved = routine ?? PreparationRoutine(title: draft.title)
        if saved.modelContext == nil { context.insert(saved) }
        saved.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.activityKind = optionalText(draft.activityKind)
        saved.packingItems = normalized(draft.packingItems)
        saved.handoffNote = optionalText(draft.handoffNote)
        saved.updatedAt = now
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return saved
    }

    static func snapshot(of routine: PreparationRoutine) -> PreparationRoutineSnapshot { .init(id: routine.id, title: routine.title, activityKind: routine.activityKind, packingItems: routine.packingItems, handoffNote: routine.handoffNote, createdAt: routine.createdAt, updatedAt: routine.updatedAt) }
    static func delete(_ routine: PreparationRoutine, in context: ModelContext) throws -> PreparationRoutineSnapshot {
        let snapshot = snapshot(of: routine)
        context.delete(routine)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
        return snapshot
    }

    static func restore(_ snapshot: PreparationRoutineSnapshot, in context: ModelContext) throws {
        context.insert(PreparationRoutine(id: snapshot.id, title: snapshot.title, activityKind: snapshot.activityKind, packingItems: snapshot.packingItems, handoffNote: snapshot.handoffNote, createdAt: snapshot.createdAt, updatedAt: snapshot.updatedAt))
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    static func move(_ routine: PreparationRoutine, itemAt index: Int, direction: Int, in context: ModelContext) throws {
        let destination = index + direction
        guard routine.packingItems.indices.contains(index), routine.packingItems.indices.contains(destination) else { return }
        routine.packingItems.swapAt(index, destination)
        routine.updatedAt = .now
        try context.save()
    }

    static func normalized(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    static func optionalText(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

enum RoutineApplicationSnapshot: Equatable {
    case imported(
        activity: ActivityOccurrence,
        previous: MinderOverlaySnapshot?,
        current: MinderOverlaySnapshot
    )
    case minder(
        activityID: UUID,
        previous: MinderActivitySnapshot,
        current: MinderActivitySnapshot
    )
}

enum RoutineApplicationError: Error, Equatable {
    case targetNoLongerAvailable
    case changedAfterUndoOffered
}

@MainActor
enum RoutineApplicationStore {
    typealias PersistOperation = (ModelContext) throws -> Void

    @discardableResult
    static func apply(
        _ routine: PreparationRoutine,
        to activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> RoutineApplicationSnapshot {
        let existing = try MinderOverlayStore.overlay(for: activity.id, in: context)
        let previous = existing.map(MinderOverlayStore.snapshot(of:))
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)
        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
                fill(activity, overlay)
            }
            overlay.localPackingItems = appendMissing(routine.packingItems, to: overlay.localPackingItems)
            if let note = routine.handoffNote, !overlay.localNotes.contains(note) {
                overlay.localNotes.append(note)
            }
            overlay.updatedAt = now
            try persist(context)
            return .imported(
                activity: activity,
                previous: previous,
                current: MinderOverlayStore.snapshot(of: overlay)
            )
        } catch {
            if let previous {
                apply(previous, to: overlay)
            }
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func apply(
        _ routine: PreparationRoutine,
        to activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> RoutineApplicationSnapshot {
        let previous = MinderActivityStore.snapshot(of: activity)
        do {
            activity.packingItems = appendMissing(routine.packingItems, to: activity.packingItems)
            if let note = routine.handoffNote, !activity.notes.contains(note) {
                activity.notes.append(note)
            }
            activity.updatedAt = now
            try persist(context)
            return .minder(
                activityID: activity.id,
                previous: previous,
                current: MinderActivityStore.snapshot(of: activity)
            )
        } catch {
            apply(previous, to: activity)
            context.rollback()
            throw error
        }
    }

    static func undo(
        _ snapshot: RoutineApplicationSnapshot,
        minderActivities: [MinderActivity],
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws {
        switch snapshot {
        case .imported(let activity, let previous, let expectedCurrent):
            guard
                let overlay = try MinderOverlayStore.overlay(for: activity.id, in: context),
                MinderOverlayStore.snapshot(of: overlay) == expectedCurrent
            else {
                throw RoutineApplicationError.changedAfterUndoOffered
            }
            if let previous {
                try MinderOverlayStore.restore(previous, in: context, persist: persist)
            } else {
                _ = try MinderOverlayStore.removeSnapshot(
                    occurrenceKey: activity.id.occurrenceKey,
                    in: context,
                    persist: persist
                )
            }
        case .minder(let activityID, let previous, let expectedCurrent):
            guard let activity = minderActivities.first(where: { $0.id == activityID }) else {
                throw RoutineApplicationError.targetNoLongerAvailable
            }
            guard MinderActivityStore.snapshot(of: activity) == expectedCurrent else {
                throw RoutineApplicationError.changedAfterUndoOffered
            }
            do {
                // Restore in place to retain the exact SwiftData object identity.
                apply(previous, to: activity)
                try persist(context)
            } catch {
                apply(expectedCurrent, to: activity)
                context.rollback()
                throw error
            }
        }
    }

    static func additions(from routine: PreparationRoutine, existingItems: [String], existingNotes: [String]) -> (packing: [String], note: String?) {
        let packing = routine.packingItems.filter { !existingItems.contains($0) }
        let note = routine.handoffNote.flatMap { existingNotes.contains($0) ? nil : $0 }
        return (packing, note)
    }

    private static func appendMissing(_ additions: [String], to existing: [String]) -> [String] { existing + additions.filter { !existing.contains($0) } }

    private static func apply(_ snapshot: MinderOverlaySnapshot, to overlay: MinderOverlay) {
        overlay.occurrenceKey = snapshot.occurrenceKey
        overlay.detailText = snapshot.detailText
        overlay.localPeople = snapshot.localPeople
        overlay.localNotes = snapshot.localNotes
        overlay.localReminders = snapshot.localReminders
        overlay.localTasks = snapshot.localTasks
        overlay.localPackingItems = snapshot.localPackingItems
        overlay.packedItems = snapshot.packedItems
        overlay.isComplete = snapshot.isComplete
        overlay.updatedAt = snapshot.updatedAt
        overlay.calendarIdentifier = snapshot.calendarIdentifier
        overlay.sourceEventIdentifier = snapshot.sourceEventIdentifier
        overlay.occurrenceStart = snapshot.occurrenceStart
        overlay.sourceTitle = snapshot.sourceTitle
        overlay.sourceCalendarTitle = snapshot.sourceCalendarTitle
        overlay.reviewState = snapshot.reviewState
        overlay.reviewReason = snapshot.reviewReason
        overlay.attentionOverride = snapshot.attentionOverride
    }

    private static func apply(_ snapshot: MinderActivitySnapshot, to activity: MinderActivity) {
        let draft = snapshot.draft
        activity.title = draft.title
        activity.scheduleKind = draft.scheduleKind
        activity.start = draft.start
        activity.end = draft.end
        activity.timeZoneIdentifier = snapshot.timeZoneIdentifier
        activity.locationName = draft.locationName
        activity.people = draft.people
        activity.notes = draft.notes
        activity.packingItems = draft.packingItems
        activity.packedItemNames = snapshot.packedItemNames
        activity.reminders = draft.reminders
        activity.tasks = draft.tasks
        activity.emoji = draft.emoji
        activity.color = draft.color
        activity.isComplete = snapshot.isComplete
        activity.attention = snapshot.attention
        activity.createdAt = snapshot.createdAt
        activity.updatedAt = snapshot.updatedAt
    }

    private static func fill(_ activity: ActivityOccurrence, _ overlay: MinderOverlay) {
        overlay.calendarIdentifier = activity.id.calendarIdentifier; overlay.sourceEventIdentifier = activity.id.sourceEventIdentifier
        overlay.occurrenceStart = activity.id.occurrenceStart; overlay.sourceTitle = activity.title; overlay.sourceCalendarTitle = activity.sourceCalendarTitle
        overlay.reviewState = .linked; overlay.reviewReason = nil
    }
}
