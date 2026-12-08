import Foundation
import SwiftData

enum MinderActivityScheduleKind: String, Codable, CaseIterable {
    case unscheduled
    case timed
    case allDay
    /// A task belongs in the separate Today task list. It deliberately has no
    /// date or time and never participates in the activity timeline.
    case task

    var requiresSchedule: Bool {
        switch self {
        case .timed, .allDay:
            true
        case .unscheduled, .task:
            false
        }
    }
}

@Model
final class MinderActivity {
    static let defaultEmoji = "✨"
    static let defaultColor: ActivityColor = .lavender

    @Attribute(.unique) var id: UUID
    var title: String
    var scheduleKindRaw: String
    var start: Date?
    var end: Date?
    var timeZoneIdentifier: String?
    var locationName: String
    var people: [String]
    var notes: [String]
    var packingItems: [String]
    /// Names of this activity's packing rows that are complete. The names are owned
    /// by the activity, so the state remains scoped to its stable UUID in SwiftData.
    var packedItemNames: [String] = []
    var reminders: [String]
    var tasks: [String]
    var emoji: String
    var colorRaw: String
    var isComplete: Bool = false
    /// Nil remains the migration-safe legacy value and resolves to priority.
    var attentionRaw: String?
    var createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        title: String,
        scheduleKind: MinderActivityScheduleKind = .unscheduled,
        start: Date? = nil,
        end: Date? = nil,
        timeZoneIdentifier: String? = nil,
        locationName: String = "",
        people: [String] = [],
        notes: [String] = [],
        packingItems: [String] = [],
        packedItemNames: [String] = [],
        reminders: [String] = [],
        tasks: [String] = [],
        emoji: String = MinderActivity.defaultEmoji,
        colorRaw: String = MinderActivity.defaultColor.rawValue,
        isComplete: Bool = false,
        attentionRaw: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.scheduleKindRaw = scheduleKind.rawValue
        self.start = start
        self.end = end
        self.timeZoneIdentifier = timeZoneIdentifier
        self.locationName = locationName
        self.people = people
        self.notes = notes
        self.packingItems = packingItems
        self.packedItemNames = packedItemNames
        self.reminders = reminders
        self.tasks = tasks
        self.emoji = emoji
        self.colorRaw = colorRaw
        self.isComplete = isComplete
        self.attentionRaw = attentionRaw
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var scheduleKind: MinderActivityScheduleKind {
        get { MinderActivityScheduleKind(rawValue: scheduleKindRaw) ?? .unscheduled }
        set { scheduleKindRaw = newValue.rawValue }
    }

    var color: ActivityColor {
        get { ActivityColor(rawValue: colorRaw) ?? .lavender }
        set { colorRaw = newValue.rawValue }
    }

    var attention: ActivityAttention {
        get { ActivityAttention(rawValue: attentionRaw ?? "") ?? .priority }
        set { attentionRaw = newValue.rawValue }
    }

    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        guard scheduleKind.requiresSchedule, let start else { return false }
        return calendar.isDate(start, inSameDayAs: day)
    }
}

struct MinderActivityDraft: Equatable {
    var title: String
    var scheduleKind: MinderActivityScheduleKind
    var start: Date?
    var end: Date?
    var locationName: String
    var people: [String]
    var notes: [String]
    var packingItems: [String]
    var reminders: [String]
    var tasks: [String]
    var emoji: String
    var color: ActivityColor

    static func new(on day: Date = .now, calendar: Calendar = .current) -> MinderActivityDraft {
        let startOfDay = calendar.startOfDay(for: day)
        let proposedStart = calendar.date(bySettingHour: 9, minute: 0, second: 0, of: startOfDay)
            ?? startOfDay
        return MinderActivityDraft(
            title: "",
            scheduleKind: .timed,
            start: proposedStart,
            end: proposedStart.addingTimeInterval(3_600),
            locationName: "",
            people: [],
            notes: [],
            packingItems: [],
            reminders: [],
            tasks: [],
            emoji: MinderActivity.defaultEmoji,
            color: MinderActivity.defaultColor
        )
    }

    init(activity: MinderActivity) {
        title = activity.title
        scheduleKind = activity.scheduleKind
        start = activity.start
        end = activity.end
        locationName = activity.locationName
        people = activity.people
        notes = activity.notes
        packingItems = activity.packingItems
        reminders = activity.reminders
        tasks = activity.tasks
        emoji = activity.emoji
        color = activity.color
    }

    private init(
        title: String,
        scheduleKind: MinderActivityScheduleKind,
        start: Date?,
        end: Date?,
        locationName: String,
        people: [String],
        notes: [String],
        packingItems: [String],
        reminders: [String],
        tasks: [String],
        emoji: String,
        color: ActivityColor
    ) {
        self.title = title
        self.scheduleKind = scheduleKind
        self.start = start
        self.end = end
        self.locationName = locationName
        self.people = people
        self.notes = notes
        self.packingItems = packingItems
        self.reminders = reminders
        self.tasks = tasks
        self.emoji = emoji
        self.color = color
    }
}

struct MinderActivitySnapshot: Equatable, Identifiable {
    let id: UUID
    let draft: MinderActivityDraft
    let packedItemNames: [String]
    let timeZoneIdentifier: String?
    let isComplete: Bool
    let attention: ActivityAttention
    let createdAt: Date
    let updatedAt: Date
}

/// The complete state before and after a mutation of one Minder-owned activity.
/// A field-specific Undo must compare this whole receipt so it cannot bring back
/// stale scheduling, completion, or attention after a later edit.
struct MinderActivityChangeReceipt: Equatable {
    let previous: MinderActivitySnapshot
    let current: MinderActivitySnapshot
}

struct MinderActivityAppearanceSnapshot: Equatable {
    let activityID: UUID
    let emoji: String
    let color: ActivityColor
    let updatedAt: Date
}

/// The exact before-and-after appearance for one Minder-owned activity change.
/// It lets Undo refuse rather than overwrite a newer appearance choice.
struct MinderActivityAppearanceChangeReceipt: Equatable {
    let previous: MinderActivityAppearanceSnapshot
    let current: MinderActivityAppearanceSnapshot
}

enum MinderActivityValidationError: Error, Equatable {
    case missingTitle
    case missingSchedule
    case invalidRange
}

@MainActor
enum MinderActivityStore {
    enum Error: Swift.Error, Equatable {
        case appearanceIdentityMismatch
        case activityIdentityMismatch
    }

    static func validate(_ draft: MinderActivityDraft) throws {
        guard !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw MinderActivityValidationError.missingTitle
        }
        if draft.scheduleKind.requiresSchedule {
            guard let start = draft.start, let end = draft.end else {
                throw MinderActivityValidationError.missingSchedule
            }
            guard end > start else { throw MinderActivityValidationError.invalidRange }
        }
    }

    static func snapshot(of activity: MinderActivity) -> MinderActivitySnapshot {
        MinderActivitySnapshot(
            id: activity.id,
            draft: MinderActivityDraft(activity: activity),
            packedItemNames: activity.packedItemNames,
            timeZoneIdentifier: activity.timeZoneIdentifier,
            isComplete: activity.isComplete,
            attention: activity.attention,
            createdAt: activity.createdAt,
            updatedAt: activity.updatedAt
        )
    }

    @discardableResult
    static func apply(
        _ draft: MinderActivityDraft,
        to activity: MinderActivity?,
        in context: ModelContext,
        newActivityID: UUID? = nil,
        now: Date = .now,
        saving: Bool = true,
        persistence: (() throws -> Void)? = nil
    ) throws -> MinderActivity {
        try validate(draft)
        let saved: MinderActivity
        let existedBeforeMutation: Bool
        if let activity {
            saved = activity
            existedBeforeMutation = true
        } else if let newActivityID {
            var descriptor = FetchDescriptor<MinderActivity>(predicate: #Predicate { $0.id == newActivityID })
            descriptor.fetchLimit = 1
            if let existing = try context.fetch(descriptor).first {
                saved = existing
                existedBeforeMutation = true
            } else {
                saved = MinderActivity(id: newActivityID, title: draft.title)
                existedBeforeMutation = false
            }
        } else {
            saved = MinderActivity(title: draft.title)
            existedBeforeMutation = false
        }
        let previous = existedBeforeMutation ? snapshot(of: saved) : nil
        if saved.modelContext == nil { context.insert(saved) }
        do {
            apply(draft, to: saved, now: now)
            if saving {
                try (persistence ?? { try context.save() })()
            }
            return saved
        } catch {
            if let previous {
                apply(previous, to: saved)
            } else {
                context.delete(saved)
            }
            context.rollback()
            throw error
        }
    }

    static func remove(
        _ activity: MinderActivity,
        in context: ModelContext,
        persistence: (() throws -> Void)? = nil
    ) throws -> MinderActivitySnapshot {
        let snapshot = snapshot(of: activity)
        context.delete(activity)
        do {
            try (persistence ?? { try context.save() })()
            return snapshot
        } catch {
            context.rollback()
            // SwiftData rollback restores persisted models, but reapply the exact
            // snapshot so the live object is correct even with an injected save
            // failure before SwiftData had a chance to reconcile it.
            if activity.modelContext == nil { context.insert(activity) }
            apply(snapshot, to: activity)
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func setCompletion(
        _ isComplete: Bool,
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> Bool {
        try setCompletionWithReceipt(
            isComplete,
            for: activity,
            in: context,
            now: now,
            persistence: persistence
        ).previous.isComplete
    }

    static func setCompletionWithReceipt(
        _ isComplete: Bool,
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> MinderActivityChangeReceipt {
        try mutate(activity, in: context, persistence: persistence) {
            activity.isComplete = isComplete
            activity.updatedAt = now
        }
    }

    /// Changes only the attention treatment for one Minder-owned activity. The
    /// returned value can be restored with `setAttention` for an immediate Undo.
    @discardableResult
    static func setAttention(
        _ attention: ActivityAttention,
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> ActivityAttention {
        try setAttentionWithReceipt(
            attention,
            for: activity,
            in: context,
            now: now,
            persistence: persistence
        ).previous.attention
    }

    static func setAttentionWithReceipt(
        _ attention: ActivityAttention,
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> MinderActivityChangeReceipt {
        try mutate(activity, in: context, persistence: persistence) {
            activity.attention = attention
            activity.updatedAt = now
        }
    }

    /// Replaces the complete packed state for this one Minder-owned activity and
    /// returns the state needed to undo it.
    @discardableResult
    static func setPackedItemNames(
        _ packedItemNames: [String],
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> [String] {
        try setPackedItemNamesWithReceipt(
            packedItemNames,
            for: activity,
            in: context,
            now: now,
            persistence: persistence
        ).previous.packedItemNames
    }

    static func setPackedItemNamesWithReceipt(
        _ packedItemNames: [String],
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        persistence: (() throws -> Void)? = nil
    ) throws -> MinderActivityChangeReceipt {
        try mutate(activity, in: context, persistence: persistence) {
            activity.packedItemNames = Array(Set(packedItemNames)).sorted()
            activity.updatedAt = now
        }
    }

    static func matchesCurrent(
        _ receipt: MinderActivityChangeReceipt,
        for activity: MinderActivity
    ) -> Bool {
        receipt.current.id == activity.id && snapshot(of: activity) == receipt.current
    }

    /// Restores a complete prior state only if the activity still exactly equals
    /// the state made by the original mutation. A stale Undo is a safe no-op.
    @discardableResult
    static func undo(
        _ receipt: MinderActivityChangeReceipt,
        for activity: MinderActivity,
        in context: ModelContext,
        persistence: (() throws -> Void)? = nil
    ) throws -> Bool {
        guard receipt.previous.id == activity.id else { throw Error.activityIdentityMismatch }
        guard matchesCurrent(receipt, for: activity) else { return false }
        let current = snapshot(of: activity)
        apply(receipt.previous, to: activity)
        do {
            try (persistence ?? { try context.save() })()
            return true
        } catch {
            apply(current, to: activity)
            context.rollback()
            throw error
        }
    }

    /// Restores the app-owned activity's appearance defaults without changing any
    /// schedule, detail, packing, completion, or identity field.
    @discardableResult
    static func useDefaultAppearance(
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        saving: (() throws -> Void)? = nil
    ) throws -> MinderActivityAppearanceSnapshot {
        let previous = appearanceSnapshot(of: activity)
        activity.emoji = MinderActivity.defaultEmoji
        activity.color = MinderActivity.defaultColor
        activity.updatedAt = now
        do {
            try (saving ?? { try context.save() })()
            return previous
        } catch {
            applyAppearance(previous, to: activity)
            context.rollback()
            throw error
        }
    }

    /// Applies Minder's default appearance and returns exact state for a guarded
    /// Undo. The legacy `useDefaultAppearance` stays available to existing code.
    @discardableResult
    static func useDefaultAppearanceWithReceipt(
        for activity: MinderActivity,
        in context: ModelContext,
        now: Date = .now,
        saving: (() throws -> Void)? = nil
    ) throws -> MinderActivityAppearanceChangeReceipt {
        let previous = try useDefaultAppearance(for: activity, in: context, now: now, saving: saving)
        return MinderActivityAppearanceChangeReceipt(
            previous: previous,
            current: appearanceSnapshot(of: activity)
        )
    }

    static func appearanceSnapshot(of activity: MinderActivity) -> MinderActivityAppearanceSnapshot {
        MinderActivityAppearanceSnapshot(
            activityID: activity.id,
            emoji: activity.emoji,
            color: activity.color,
            updatedAt: activity.updatedAt
        )
    }

    /// Restores only the appearance fields captured before a default reset.
    static func restoreAppearance(
        _ snapshot: MinderActivityAppearanceSnapshot,
        to activity: MinderActivity,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws {
        guard snapshot.activityID == activity.id else { throw Error.appearanceIdentityMismatch }
        let current = appearanceSnapshot(of: activity)
        activity.emoji = snapshot.emoji
        activity.color = snapshot.color
        activity.updatedAt = snapshot.updatedAt
        do {
            try (saving ?? { try context.save() })()
        } catch {
            applyAppearance(current, to: activity)
            context.rollback()
            throw error
        }
    }

    static func matchesCurrentAppearance(
        _ receipt: MinderActivityAppearanceChangeReceipt,
        for activity: MinderActivity
    ) -> Bool {
        appearanceSnapshot(of: activity) == receipt.current
    }

    /// Restores the previous appearance only while the activity still contains
    /// the state created by this receipt. A stale Undo is deliberately a no-op.
    @discardableResult
    static func undoAppearance(
        _ receipt: MinderActivityAppearanceChangeReceipt,
        for activity: MinderActivity,
        in context: ModelContext
    ) throws -> Bool {
        guard receipt.previous.activityID == activity.id else { throw Error.appearanceIdentityMismatch }
        guard matchesCurrentAppearance(receipt, for: activity) else { return false }
        try restoreAppearance(receipt.previous, to: activity, in: context)
        return true
    }

    private static func applyAppearance(
        _ snapshot: MinderActivityAppearanceSnapshot,
        to activity: MinderActivity
    ) {
        activity.emoji = snapshot.emoji
        activity.color = snapshot.color
        activity.updatedAt = snapshot.updatedAt
    }

    /// Applies editor input without persistence. Keeping this separate lets the
    /// public mutation wrapper restore the whole live object after any failure.
    private static func apply(
        _ draft: MinderActivityDraft,
        to activity: MinderActivity,
        now: Date
    ) {
        let previouslySupportedAttention = activity.scheduleKind.requiresSchedule
        activity.title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        activity.scheduleKind = draft.scheduleKind
        if !draft.scheduleKind.requiresSchedule || !previouslySupportedAttention {
            // Tasks and unscheduled activities always stay visible in their own
            // lists. Clear a legacy Hidden today choice when an item stops being
            // a scheduled activity, and do not carry that choice back in later.
            activity.attention = .priority
        }
        activity.start = draft.scheduleKind.requiresSchedule ? draft.start : nil
        activity.end = draft.scheduleKind.requiresSchedule ? draft.end : nil
        activity.timeZoneIdentifier = draft.scheduleKind.requiresSchedule ? TimeZone.current.identifier : nil
        activity.locationName = draft.locationName
        activity.people = draft.people
        activity.notes = draft.notes
        activity.packingItems = draft.packingItems
        activity.packedItemNames = activity.packedItemNames.filter(draft.packingItems.contains)
        activity.reminders = draft.reminders
        activity.tasks = draft.tasks
        activity.emoji = draft.emoji
        activity.color = draft.color
        activity.updatedAt = now
    }

    /// Restores every persisted field on an existing model without altering its
    /// identity or model-context membership.
    private static func apply(_ snapshot: MinderActivitySnapshot, to activity: MinderActivity) {
        activity.title = snapshot.draft.title
        activity.scheduleKind = snapshot.draft.scheduleKind
        activity.start = snapshot.draft.start
        activity.end = snapshot.draft.end
        activity.timeZoneIdentifier = snapshot.timeZoneIdentifier
        activity.locationName = snapshot.draft.locationName
        activity.people = snapshot.draft.people
        activity.notes = snapshot.draft.notes
        activity.packingItems = snapshot.draft.packingItems
        activity.packedItemNames = snapshot.packedItemNames
        activity.reminders = snapshot.draft.reminders
        activity.tasks = snapshot.draft.tasks
        activity.emoji = snapshot.draft.emoji
        activity.color = snapshot.draft.color
        activity.isComplete = snapshot.isComplete
        activity.attention = snapshot.attention
        activity.createdAt = snapshot.createdAt
        activity.updatedAt = snapshot.updatedAt
    }

    @discardableResult
    private static func mutate(
        _ activity: MinderActivity,
        in context: ModelContext,
        persistence: (() throws -> Void)?,
        mutation: () -> Void
    ) throws -> MinderActivityChangeReceipt {
        let previous = snapshot(of: activity)
        mutation()
        let current = snapshot(of: activity)
        do {
            try (persistence ?? { try context.save() })()
            return MinderActivityChangeReceipt(previous: previous, current: current)
        } catch {
            apply(previous, to: activity)
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func restore(_ snapshot: MinderActivitySnapshot, in context: ModelContext) throws -> MinderActivity {
        let restored = MinderActivity(
            id: snapshot.id,
            title: snapshot.draft.title,
            scheduleKind: snapshot.draft.scheduleKind,
            start: snapshot.draft.start,
            end: snapshot.draft.end,
            timeZoneIdentifier: snapshot.timeZoneIdentifier,
            locationName: snapshot.draft.locationName,
            people: snapshot.draft.people,
            notes: snapshot.draft.notes,
            packingItems: snapshot.draft.packingItems,
            packedItemNames: snapshot.packedItemNames,
            reminders: snapshot.draft.reminders,
            tasks: snapshot.draft.tasks,
            emoji: snapshot.draft.emoji,
            colorRaw: snapshot.draft.color.rawValue,
            isComplete: snapshot.isComplete,
            attentionRaw: snapshot.attention.rawValue,
            createdAt: snapshot.createdAt,
            updatedAt: snapshot.updatedAt
        )
        context.insert(restored)
        do {
            try context.save()
            return restored
        } catch {
            context.delete(restored)
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func duplicate(_ activity: MinderActivity, in context: ModelContext) throws -> MinderActivity {
        let draft = MinderActivityDraft(activity: activity)
        return try apply(draft, to: nil, in: context)
    }
}
