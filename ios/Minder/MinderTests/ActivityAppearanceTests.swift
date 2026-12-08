import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct ActivityAppearanceTests {
    private enum ForcedSaveFailure: Error { case failed }
    @Test func identityIsSeriesScopedAcrossRecurringOccurrences() {
        let first = activity(sourceEventIdentifier: "recurring-school-run", start: Date(timeIntervalSince1970: 1_800_000_000))
        let later = activity(sourceEventIdentifier: "recurring-school-run", start: Date(timeIntervalSince1970: 1_800_086_400))

        #expect(first.id.occurrenceKey != later.id.occurrenceKey)
        #expect(ActivityAppearanceIdentity(activity: first) == ActivityAppearanceIdentity(activity: later))
        #expect(ActivityAppearanceIdentity(activity: first).stableKey == ActivityAppearanceIdentity(activity: later).stableKey)
    }

    @Test func differentSourceIdentifiersRemainIsolated() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let first = activity(sourceEventIdentifier: "event-a")
        let second = activity(sourceEventIdentifier: "event-b")

        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sky.rawValue, for: first, in: context)

        #expect(try ActivityAppearanceStore.appearance(for: first, in: context) != nil)
        #expect(try ActivityAppearanceStore.appearance(for: second, in: context) == nil)
    }

    @Test func emojiValidationAcceptsOneEmojiAndRejectsPlainOrMultipleText() {
        #expect(ActivityAppearanceValidator.isValidEmoji("🧢"))
        #expect(!ActivityAppearanceValidator.isValidEmoji(""))
        #expect(!ActivityAppearanceValidator.isValidEmoji("car"))
        #expect(!ActivityAppearanceValidator.isValidEmoji("1"))
        #expect(!ActivityAppearanceValidator.isValidEmoji("🧢🚗"))
    }

    @Test func legacyColorsDecodeExactlyAndCustomHexNormalizes() throws {
        for legacy in ["berry", "sunflower", "sky", "lavender"] {
            let decoded = try JSONDecoder().decode(ActivityColor.self, from: Data("\"\(legacy)\"".utf8))
            #expect(decoded.rawValue == legacy)
        }

        #expect(ActivityColor(rawValue: "#a1b2c3")?.rawValue == "#A1B2C3")
        #expect(ActivityColor(rawValue: "#A1B2C3")?.hex == "#A1B2C3")
        #expect(ActivityColor(rawValue: "A1B2C3") == nil)
        #expect(ActivityColor(rawValue: "#A1B2C") == nil)
        #expect(ActivityColor(rawValue: "#A1B2CZ") == nil)
    }

    @Test func timingAccentMeetsContrastOnLightAndDarkCardSurfacesWithoutChangingStoredColor() throws {
        let white = try #require(ActivityColor(rawValue: "#FFFFFF"))
        let black = try #require(ActivityColor(rawValue: "#000000"))
        let colors = ActivityColor.allCases + [white, black]
        let surfaces: [ActivityColor.RGB] = [.lightCardSurface, .darkCardSurface]

        for color in colors {
            for surface in surfaces {
                let accent = color.accessibleAccent(on: surface)
                #expect(accent.contrastRatio(against: surface) >= 4.499)
            }
        }

        #expect(white.rawValue == "#FFFFFF")
        #expect(black.rawValue == "#000000")
        #expect(white.accessibleAccent(on: .lightCardSurface) != white.rgb)
        #expect(black.accessibleAccent(on: .darkCardSurface) != black.rgb)
        #expect(white.accessibleAccent(on: .darkCardSurface) == white.rgb)
        #expect(black.accessibleAccent(on: .lightCardSurface) == black.rgb)
    }

    @Test func saveRejectsInvalidEmojiAndColor() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = activity()

        #expect(throws: ActivityAppearanceValidationError.invalidEmoji) {
            try ActivityAppearanceStore.save(emoji: "label", colorRaw: ActivityColor.berry.rawValue, for: target, in: context)
        }
        #expect(throws: ActivityAppearanceValidationError.invalidColor) {
            try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: "unknown", for: target, in: context)
        }
    }

    @Test func applyingAppearancePreservesEveryNonAppearanceField() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let original = activity()
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sky.rawValue, for: original, in: context)

        let applied = try ActivityAppearanceStore.applyAppearance(to: original, in: context)

        #expect(applied.id == original.id)
        #expect(applied.emoji == "🧢")
        #expect(applied.color == .sky)
        #expect(applied.childName == original.childName)
        #expect(applied.title == original.title)
        #expect(applied.start == original.start)
        #expect(applied.end == original.end)
        #expect(applied.locationName == original.locationName)
        #expect(applied.locationAddress == original.locationAddress)
        #expect(applied.packingItems == original.packingItems)
        #expect(applied.notes == original.notes)
        #expect(applied.sourceCalendarTitle == original.sourceCalendarTitle)
        #expect(applied.isAllDay == original.isAllDay)
        #expect(applied.sourceStatus == original.sourceStatus)
        #expect(applied.exactDestination == original.exactDestination)
    }

    @Test func savingAgainReplacesAndRemovalRestoresSourceAppearance() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = activity()

        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.berry.rawValue, for: target, in: context)
        try ActivityAppearanceStore.save(emoji: "🚗", colorRaw: ActivityColor.sunflower.rawValue, for: target, in: context)

        let descriptor = FetchDescriptor<ActivityAppearance>()
        #expect(try context.fetchCount(descriptor) == 1)
        let replacement = try ActivityAppearanceStore.applyAppearance(to: target, in: context)
        #expect(replacement.emoji == "🚗")
        #expect(replacement.color == .sunflower)

        let removed = try ActivityAppearanceStore.remove(for: target, in: context)
        #expect(removed?.emoji == "🚗")
        #expect(try ActivityAppearanceStore.appearance(for: target, in: context) == nil)
        #expect(try ActivityAppearanceStore.applyAppearance(to: target, in: context) == target)
    }

    @Test func appearanceUndoRestoresPreviousSeriesAppearance() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = activity()
        let identity = ActivityAppearanceIdentity(activity: target)
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.berry.rawValue, for: identity, in: context)
        let original = try #require(try ActivityAppearanceStore.appearance(for: identity, in: context))
        let snapshot = ActivityAppearanceStore.snapshot(of: original)

        let previous = try #require(
            try ActivityAppearanceStore.saveWithUndo(
                emoji: "🚗",
                colorRaw: ActivityColor.sky.rawValue,
                for: identity,
                in: context
            )
        )
        #expect(previous == snapshot)
        try ActivityAppearanceStore.restore(previous, in: context)

        let restored = try #require(try ActivityAppearanceStore.appearance(for: identity, in: context))
        #expect(ActivityAppearanceStore.snapshot(of: restored) == snapshot)
    }

    @Test func receiptCapturesExactImportedAppearanceStatesAndRefusesStaleUndo() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let identity = ActivityAppearanceIdentity(activity: activity())

        let first = try ActivityAppearanceStore.saveWithReceipt(
            emoji: "🧢",
            colorRaw: ActivityColor.sky.rawValue,
            for: identity,
            in: context
        )
        #expect(first.previous == nil)
        #expect(first.current?.emoji == "🧢")
        #expect(try ActivityAppearanceStore.matchesCurrentState(first, in: context))

        _ = try ActivityAppearanceStore.saveWithReceipt(
            emoji: "🚗",
            colorRaw: ActivityColor.berry.rawValue,
            for: identity,
            in: context
        )
        #expect(!(try ActivityAppearanceStore.matchesCurrentState(first, in: context)))
        #expect(try !ActivityAppearanceStore.undo(first, in: context))
        #expect(try ActivityAppearanceStore.appearance(for: identity, in: context)?.emoji == "🚗")
    }

    @Test func failedImportedAppearanceSaveRollsBackBeforeLaterPersistence() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = ActivityAppearanceIdentity(activity: activity(sourceEventIdentifier: "target"))
        let unrelated = ActivityAppearanceIdentity(activity: activity(sourceEventIdentifier: "unrelated"))
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sky.rawValue, for: target, in: context)

        #expect(throws: ForcedSaveFailure.failed) {
            try ActivityAppearanceStore.saveWithReceipt(
                emoji: "🚗",
                colorRaw: ActivityColor.berry.rawValue,
                for: target,
                in: context,
                saving: { throw ForcedSaveFailure.failed }
            )
        }

        try ActivityAppearanceStore.save(emoji: "🎵", colorRaw: ActivityColor.sunflower.rawValue, for: unrelated, in: context)
        let reopened = ModelContext(container)
        #expect(try ActivityAppearanceStore.appearance(for: target, in: reopened)?.emoji == "🧢")
        #expect(try ActivityAppearanceStore.appearance(for: unrelated, in: reopened)?.emoji == "🎵")
    }

    @Test func failedImportedAppearanceRemoveAndRestoreDoNotLeakIntoLaterSave() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = ActivityAppearanceIdentity(activity: activity(sourceEventIdentifier: "target"))
        let unrelated = ActivityAppearanceIdentity(activity: activity(sourceEventIdentifier: "unrelated"))
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sky.rawValue, for: target, in: context)
        let original = ActivityAppearanceStore.snapshot(
            of: try #require(try ActivityAppearanceStore.appearance(for: target, in: context))
        )

        #expect(throws: ForcedSaveFailure.failed) {
            try ActivityAppearanceStore.remove(for: target, in: context, saving: { throw ForcedSaveFailure.failed })
        }
        #expect(try ActivityAppearanceStore.appearance(for: target, in: context)?.emoji == "🧢")

        try ActivityAppearanceStore.save(emoji: "🚗", colorRaw: ActivityColor.berry.rawValue, for: target, in: context)
        #expect(throws: ForcedSaveFailure.failed) {
            try ActivityAppearanceStore.restore(original, in: context, saving: { throw ForcedSaveFailure.failed })
        }

        try ActivityAppearanceStore.save(emoji: "🎵", colorRaw: ActivityColor.sunflower.rawValue, for: unrelated, in: context)
        let reopened = ModelContext(container)
        #expect(try ActivityAppearanceStore.appearance(for: target, in: reopened)?.emoji == "🚗")
        #expect(try ActivityAppearanceStore.appearance(for: unrelated, in: reopened)?.emoji == "🎵")
    }

    @Test func customColorPersistsAcrossNewContextsAndUndoForRecurringSeries() throws {
        let container = try inMemoryContainer()
        let first = activity(sourceEventIdentifier: "recurring-custom", start: Date(timeIntervalSince1970: 1_800_000_000))
        let later = activity(sourceEventIdentifier: "recurring-custom", start: Date(timeIntervalSince1970: 1_800_086_400))
        let custom = try #require(ActivityColor(rawValue: "#a1b2c3"))

        let firstContext = ModelContext(container)
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: custom.rawValue, for: first, in: firstContext)

        let reopenedContext = ModelContext(container)
        let saved = try #require(try ActivityAppearanceStore.appearance(for: later, in: reopenedContext))
        #expect(saved.colorRaw == "#A1B2C3")
        #expect(try ActivityAppearanceStore.applyAppearance(to: later, in: reopenedContext).color == custom)

        let previous = try #require(
            try ActivityAppearanceStore.saveWithUndo(
                emoji: "🚗",
                colorRaw: ActivityColor.berry.rawValue,
                for: ActivityAppearanceIdentity(activity: first),
                in: reopenedContext
            )
        )
        try ActivityAppearanceStore.restore(previous, in: reopenedContext)
        let restored = try #require(try ActivityAppearanceStore.appearance(for: first, in: reopenedContext))
        #expect(restored.colorRaw == "#A1B2C3")
    }

    @Test func appearanceRemovalSnapshotRestoreRestoresTheSeriesAppearance() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let target = activity()
        let identity = ActivityAppearanceIdentity(activity: target)
        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sunflower.rawValue, for: identity, in: context)

        let removed = try #require(try ActivityAppearanceStore.remove(for: identity, in: context))
        #expect(try ActivityAppearanceStore.appearance(for: identity, in: context) == nil)
        try ActivityAppearanceStore.restore(removed, in: context)

        let restored = try #require(try ActivityAppearanceStore.appearance(for: identity, in: context))
        #expect(ActivityAppearanceStore.snapshot(of: restored) == removed)
    }

    @Test func usingDefaultsRemovesOnlyTheExactImportedSourceAppearance() throws {
        let schema = Schema([ActivityAppearance.self, MinderOverlay.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let target = activity(sourceEventIdentifier: "target-source")
        let sameTitle = activity(sourceEventIdentifier: "same-title-other-source")
        let unrelated = activity(
            calendarIdentifier: "other-calendar",
            sourceEventIdentifier: "target-source"
        )

        try ActivityAppearanceStore.save(emoji: "🧢", colorRaw: ActivityColor.sky.rawValue, for: target, in: context)
        try ActivityAppearanceStore.save(emoji: "🚗", colorRaw: ActivityColor.berry.rawValue, for: sameTitle, in: context)
        try ActivityAppearanceStore.save(emoji: "🎵", colorRaw: ActivityColor.sunflower.rawValue, for: unrelated, in: context)
        _ = try MinderOverlayStore.saveLocalDetails(
            ImportedMinderDetailsDraft(
                arrivalInstructions: "Use the north entrance.",
                people: ["Avery"],
                localNotes: ["Bring the signed form."],
                reminders: ["Leave ten minutes early."],
                tasks: ["Check in at the desk."]
            ),
            for: target,
            in: context
        )
        _ = try MinderOverlayStore.setPackedItems(["Bag"], for: target, in: context)
        _ = try MinderOverlayStore.setCompletion(true, for: target, in: context)
        let overlayBefore = try #require(try MinderOverlayStore.overlay(for: target.id, in: context))
        let overlaySnapshotBefore = MinderOverlayStore.snapshot(of: overlayBefore)

        let removed = try #require(
            try ActivityAppearanceStore.remove(
                for: ActivityAppearanceIdentity(activity: target),
                in: context
            )
        )
        #expect(removed.emoji == "🧢")

        let reopenedContext = ModelContext(container)
        #expect(try ActivityAppearanceStore.appearance(for: target, in: reopenedContext) == nil)
        #expect(try ActivityAppearanceStore.applyAppearance(to: target, in: reopenedContext) == target)
        #expect(try ActivityAppearanceStore.appearance(for: sameTitle, in: reopenedContext)?.emoji == "🚗")
        #expect(try ActivityAppearanceStore.appearance(for: unrelated, in: reopenedContext)?.emoji == "🎵")
        let overlayAfter = try #require(try MinderOverlayStore.overlay(for: target.id, in: reopenedContext))
        #expect(MinderOverlayStore.snapshot(of: overlayAfter) == overlaySnapshotBefore)
    }

    private func inMemoryContainer() throws -> ModelContainer {
        let schema = Schema([ActivityAppearance.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func activity(
        calendarIdentifier: String = "caregiver-calendar",
        sourceEventIdentifier: String = "school-run",
        start: Date = Date(timeIntervalSince1970: 1_800_000_000)
    ) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: calendarIdentifier,
                sourceEventIdentifier: sourceEventIdentifier,
                occurrenceStart: start
            ),
            childName: "Avery",
            emoji: "📅",
            color: .lavender,
            title: "School pickup",
            start: start,
            end: start.addingTimeInterval(900),
            locationName: "North School",
            locationAddress: "100 Main Street",
            packingItems: ["Bag"],
            notes: ["Side entrance"],
            sourceCalendarTitle: "Caregiver",
            isAllDay: false,
            sourceStatus: .active,
            exactDestination: ExactDestination(
                name: "North School",
                displayAddress: "100 Main Street",
                latitude: 41.76,
                longitude: -88.32
            )
        )
    }
}
