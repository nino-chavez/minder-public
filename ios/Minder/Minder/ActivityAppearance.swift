import Foundation
import SwiftData

/// An app-owned appearance key. It intentionally identifies an EventKit activity
/// series, not one calendar occurrence, so a caregiver's choice follows every
/// occurrence with the same source event identity.
struct ActivityAppearanceIdentity: Hashable, Codable {
    let calendarIdentifier: String
    let sourceEventIdentifier: String

    var stableKey: String {
        "\(calendarIdentifier.count):\(calendarIdentifier)\(sourceEventIdentifier.count):\(sourceEventIdentifier)"
    }

    init(calendarIdentifier: String, sourceEventIdentifier: String) {
        self.calendarIdentifier = calendarIdentifier
        self.sourceEventIdentifier = sourceEventIdentifier
    }

    init(activity: ActivityOccurrence) {
        self.init(
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier
        )
    }
}

enum ActivityAppearanceValidationError: Error, Equatable {
    case invalidEmoji
    case invalidColor
}

enum ActivityAppearanceValidator {
    static func isValidEmoji(_ value: String) -> Bool {
        guard value.count == 1, let character = value.first else { return false }

        let scalars = character.unicodeScalars
        guard let firstScalar = scalars.first, firstScalar.properties.isEmoji else { return false }

        // Digits are marked emoji-capable by Unicode, but are plain text without
        // their keycap sequence or emoji presentation selector.
        return firstScalar.properties.isEmojiPresentation || scalars.count > 1
    }

    static func color(from rawValue: String) -> ActivityColor? {
        ActivityColor(rawValue: rawValue)
    }
}

@Model
final class ActivityAppearance {
    @Attribute(.unique) var stableKey: String
    var calendarIdentifier: String
    var sourceEventIdentifier: String
    var emoji: String
    var colorRaw: String
    var updatedAt: Date

    init(
        identity: ActivityAppearanceIdentity,
        emoji: String,
        colorRaw: String,
        updatedAt: Date = .now
    ) {
        self.stableKey = identity.stableKey
        self.calendarIdentifier = identity.calendarIdentifier
        self.sourceEventIdentifier = identity.sourceEventIdentifier
        self.emoji = emoji
        self.colorRaw = colorRaw
        self.updatedAt = updatedAt
    }
}

struct ActivityAppearanceSnapshot: Equatable, Identifiable {
    let stableKey: String
    let calendarIdentifier: String
    let sourceEventIdentifier: String
    let emoji: String
    let color: ActivityColor
    let updatedAt: Date

    var id: String { stableKey }
}

/// The exact before-and-after values for one imported appearance change.
/// Undo may proceed only while the stored value still equals `current`.
struct ActivityAppearanceChangeReceipt: Equatable {
    let identity: ActivityAppearanceIdentity
    let previous: ActivityAppearanceSnapshot?
    let current: ActivityAppearanceSnapshot?
}

@MainActor
enum ActivityAppearanceStore {
    static func appearance(
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext
    ) throws -> ActivityAppearance? {
        let stableKey = identity.stableKey
        return try context.fetch(FetchDescriptor<ActivityAppearance>())
            .first { $0.stableKey == stableKey }
    }

    static func appearance(
        for activity: ActivityOccurrence,
        in context: ModelContext
    ) throws -> ActivityAppearance? {
        try appearance(for: ActivityAppearanceIdentity(activity: activity), in: context)
    }

    @discardableResult
    static func save(
        emoji: String,
        colorRaw: String,
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws -> ActivityAppearance {
        guard ActivityAppearanceValidator.isValidEmoji(emoji) else {
            throw ActivityAppearanceValidationError.invalidEmoji
        }
        guard let color = ActivityAppearanceValidator.color(from: colorRaw) else {
            throw ActivityAppearanceValidationError.invalidColor
        }

        let existing = try appearance(for: identity, in: context)
        let previous = existing.map(snapshot(of:))
        let appearance = existing
            ?? ActivityAppearance(identity: identity, emoji: emoji, colorRaw: colorRaw)
        if appearance.modelContext == nil {
            context.insert(appearance)
        }

        appearance.emoji = emoji
        // Canonicalize custom colors while leaving the original named raw values
        // (`berry`, `sunflower`, `sky`, and `lavender`) untouched.
        appearance.colorRaw = color.rawValue
        appearance.updatedAt = .now
        do {
            try (saving ?? { try context.save() })()
            return appearance
        } catch {
            // A failed persistence must not survive in this context and later be
            // written by an unrelated change.
            if let previous {
                apply(previous, to: appearance)
            }
            context.rollback()
            throw error
        }
    }

    /// Saves the series-scoped imported appearance and returns the preceding value for Undo.
    /// A `nil` snapshot means the save created the first appearance override for this series;
    /// Undo should remove it with `remove(for:in:)`.
    @discardableResult
    static func saveWithUndo(
        emoji: String,
        colorRaw: String,
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext
    ) throws -> ActivityAppearanceSnapshot? {
        let previous = try appearance(for: identity, in: context).map(snapshot(of:))
        _ = try save(emoji: emoji, colorRaw: colorRaw, for: identity, in: context)
        return previous
    }

    /// Saves an imported appearance and returns the precise state needed for a
    /// guarded Undo. The legacy `saveWithUndo` remains for existing callers.
    @discardableResult
    static func saveWithReceipt(
        emoji: String,
        colorRaw: String,
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws -> ActivityAppearanceChangeReceipt {
        let previous = try appearance(for: identity, in: context).map(snapshot(of:))
        let saved = try save(
            emoji: emoji,
            colorRaw: colorRaw,
            for: identity,
            in: context,
            saving: saving
        )
        return ActivityAppearanceChangeReceipt(
            identity: identity,
            previous: previous,
            current: snapshot(of: saved)
        )
    }

    @discardableResult
    static func save(
        emoji: String,
        colorRaw: String,
        for activity: ActivityOccurrence,
        in context: ModelContext
    ) throws -> ActivityAppearance {
        try save(
            emoji: emoji,
            colorRaw: colorRaw,
            for: ActivityAppearanceIdentity(activity: activity),
            in: context
        )
    }

    @discardableResult
    static func remove(
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws -> ActivityAppearanceSnapshot? {
        guard let appearance = try appearance(for: identity, in: context) else { return nil }
        let snapshot = snapshot(of: appearance)
        context.delete(appearance)
        do {
            try (saving ?? { try context.save() })()
            return snapshot
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Removes an imported appearance and records that no override is now the
    /// current value, so Undo cannot clobber a newer change.
    @discardableResult
    static func removeWithReceipt(
        for identity: ActivityAppearanceIdentity,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws -> ActivityAppearanceChangeReceipt? {
        guard let previous = try remove(for: identity, in: context, saving: saving) else { return nil }
        return ActivityAppearanceChangeReceipt(identity: identity, previous: previous, current: nil)
    }

    @discardableResult
    static func remove(
        for activity: ActivityOccurrence,
        in context: ModelContext
    ) throws -> ActivityAppearanceSnapshot? {
        try remove(for: ActivityAppearanceIdentity(activity: activity), in: context)
    }

    static func snapshot(of appearance: ActivityAppearance) -> ActivityAppearanceSnapshot {
        ActivityAppearanceSnapshot(
            stableKey: appearance.stableKey,
            calendarIdentifier: appearance.calendarIdentifier,
            sourceEventIdentifier: appearance.sourceEventIdentifier,
            emoji: appearance.emoji,
            color: ActivityAppearanceValidator.color(from: appearance.colorRaw) ?? .lavender,
            updatedAt: appearance.updatedAt
        )
    }

    /// Restores a previously saved series-scoped appearance snapshot for Undo.
    @discardableResult
    static func restore(
        _ snapshot: ActivityAppearanceSnapshot,
        in context: ModelContext,
        saving: (() throws -> Void)? = nil
    ) throws -> ActivityAppearance {
        let identity = ActivityAppearanceIdentity(
            calendarIdentifier: snapshot.calendarIdentifier,
            sourceEventIdentifier: snapshot.sourceEventIdentifier
        )
        let existing = try appearance(for: identity, in: context)
        let current = existing.map(snapshot(of:))
        let appearance = existing
            ?? ActivityAppearance(
                identity: identity,
                emoji: snapshot.emoji,
                colorRaw: snapshot.color.rawValue,
                updatedAt: snapshot.updatedAt
            )
        if appearance.modelContext == nil {
            context.insert(appearance)
        }

        appearance.emoji = snapshot.emoji
        appearance.colorRaw = snapshot.color.rawValue
        appearance.updatedAt = snapshot.updatedAt
        do {
            try (saving ?? { try context.save() })()
            return appearance
        } catch {
            if let current {
                apply(current, to: appearance)
            }
            context.rollback()
            throw error
        }
    }

    static func matchesCurrentState(
        _ receipt: ActivityAppearanceChangeReceipt,
        in context: ModelContext
    ) throws -> Bool {
        try appearance(for: receipt.identity, in: context).map(snapshot(of:)) == receipt.current
    }

    /// Restores the earlier state only if no later appearance change has won.
    /// Returns `false` without mutation when the receipt is stale.
    @discardableResult
    static func undo(
        _ receipt: ActivityAppearanceChangeReceipt,
        in context: ModelContext
    ) throws -> Bool {
        guard try matchesCurrentState(receipt, in: context) else { return false }
        if let previous = receipt.previous {
            _ = try restore(previous, in: context)
        } else {
            _ = try remove(for: receipt.identity, in: context)
        }
        return true
    }

    private static func apply(
        _ snapshot: ActivityAppearanceSnapshot,
        to appearance: ActivityAppearance
    ) {
        appearance.emoji = snapshot.emoji
        appearance.colorRaw = snapshot.color.rawValue
        appearance.updatedAt = snapshot.updatedAt
    }

    static func apply(
        _ snapshot: ActivityAppearanceSnapshot?,
        to activity: ActivityOccurrence
    ) -> ActivityOccurrence {
        guard let snapshot else { return activity }
        return ActivityOccurrence(
            id: activity.id,
            childName: activity.childName,
            emoji: snapshot.emoji,
            color: snapshot.color,
            title: activity.title,
            start: activity.start,
            end: activity.end,
            locationName: activity.locationName,
            locationAddress: activity.locationAddress,
            packingItems: activity.packingItems,
            notes: activity.notes,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            isAllDay: activity.isAllDay,
            sourceStatus: activity.sourceStatus,
            exactDestination: activity.exactDestination
        )
    }

    static func applyAppearance(
        to activity: ActivityOccurrence,
        in context: ModelContext
    ) throws -> ActivityOccurrence {
        let stored = try appearance(for: activity, in: context).map(snapshot(of:))
        return apply(stored, to: activity)
    }
}
