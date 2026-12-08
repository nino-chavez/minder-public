import Foundation
import SwiftData
import SwiftUI
import UIKit

nonisolated struct ActivityIdentity: Hashable, Codable, Sendable {
    let calendarIdentifier: String
    let sourceEventIdentifier: String
    let occurrenceStart: Date

    var occurrenceKey: String {
        let seconds = Int64(occurrenceStart.timeIntervalSince1970.rounded())
        return "\(calendarIdentifier)|\(sourceEventIdentifier)|\(seconds)"
    }
}

struct ActivityOccurrence: Identifiable, Hashable {
    let id: ActivityIdentity
    let childName: String
    let emoji: String
    let color: ActivityColor
    let title: String
    let start: Date
    let end: Date
    let locationName: String?
    let locationAddress: String?
    let packingItems: [String]
    let notes: [String]
    var sourceCalendarTitle: String? = nil
    var sourceAttentionRole: CalendarAttentionRole = .myDay
    var isAllDay: Bool = false
    var sourceStatus: SourceOccurrenceStatus = .active
    var exactDestination: ExactDestination? = nil
    /// Calendar `EKEvent.url` when EventKit supplied one. Never inferred.
    var sourceURL: URL? = nil
    /// A meeting link found in the event's notes, kept only when its host is a
    /// known conferencing service (`CalendarLocationHandoffResolver.conferenceURL`).
    /// The notes themselves are not stored.
    var conferenceURL: URL? = nil
}

enum SourceOccurrenceStatus: String, Codable, Hashable {
    case active
    case canceled
}

/// The local attention treatment for one item in Minder. Imported Calendar
/// occurrences keep their Calendar facts; this only controls Minder surfaces.
enum ActivityAttention: String, Codable, CaseIterable, Hashable {
    case priority
    case informational
    case hiddenToday

    var title: String {
        switch self {
        case .priority: "Priority"
        case .informational: "Informational"
        case .hiddenToday: "Hidden today"
        }
    }

    var systemImage: String {
        switch self {
        case .priority: "star.fill"
        case .informational: "star"
        case .hiddenToday: "eye.slash"
        }
    }


    var canLeadToday: Bool { self == .priority }
    var isVisibleInToday: Bool { self != .hiddenToday }

    static func defaultForImportedCalendar(role: CalendarAttentionRole) -> Self {
        role == .myDay ? .priority : .informational
    }
}

enum OverlayReviewState: String, Codable, Hashable {
    case linked
    case needsReview
    case keptAsNote
}

enum OverlayReviewReason: String, Codable, Hashable {
    case missingOccurrence
    case unavailableCalendar
    case canceledOccurrence
}

/// A saved activity color. The four original named values remain stable storage
/// values; arbitrary colors use a canonical `#RRGGBB` raw value.
struct ActivityColor: RawRepresentable, Codable, Hashable, CaseIterable {
    struct RGB: Equatable {
        let red: Double
        let green: Double
        let blue: Double

        static let white = RGB(red: 1, green: 1, blue: 1)
        static let black = RGB(red: 0, green: 0, blue: 0)
        static let lightCardSurface = white
        static let darkCardSurface = RGB(red: 0.11, green: 0.11, blue: 0.12)

        var relativeLuminance: Double {
            func linearized(_ component: Double) -> Double {
                component <= 0.04045
                    ? component / 12.92
                    : pow((component + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linearized(red)
                + 0.7152 * linearized(green)
                + 0.0722 * linearized(blue)
        }

        func contrastRatio(against other: RGB) -> Double {
            let lighter = max(relativeLuminance, other.relativeLuminance)
            let darker = min(relativeLuminance, other.relativeLuminance)
            return (lighter + 0.05) / (darker + 0.05)
        }

        func blended(toward target: RGB, amount: Double) -> RGB {
            RGB(
                red: red + (target.red - red) * amount,
                green: green + (target.green - green) * amount,
                blue: blue + (target.blue - blue) * amount
            )
        }
    }

    let rawValue: String

    static let berry = ActivityColor(legacyRawValue: "berry")
    static let sunflower = ActivityColor(legacyRawValue: "sunflower")
    static let sky = ActivityColor(legacyRawValue: "sky")
    static let lavender = ActivityColor(legacyRawValue: "lavender")
    static let coral = ActivityColor(legacyRawValue: "coral")
    static let tangerine = ActivityColor(legacyRawValue: "tangerine")
    static let mint = ActivityColor(legacyRawValue: "mint")
    static let ocean = ActivityColor(legacyRawValue: "ocean")
    static let indigo = ActivityColor(legacyRawValue: "indigo")
    static let plum = ActivityColor(legacyRawValue: "plum")
    static let slate = ActivityColor(legacyRawValue: "slate")
    static let forest = ActivityColor(legacyRawValue: "forest")

    static let allCases: [ActivityColor] = [
        .berry, .sunflower, .sky, .lavender,
        .coral, .tangerine, .mint, .ocean,
        .indigo, .plum, .slate, .forest
    ]

    private init(legacyRawValue: String) {
        self.rawValue = legacyRawValue
    }

    init?(rawValue: String) {
        if let preset = Self.allCases.first(where: { $0.rawValue == rawValue }) {
            self = preset
            return
        }
        guard let normalizedHex = Self.normalizedHex(rawValue) else { return nil }
        self.rawValue = Self.preset(matchingHex: normalizedHex)?.rawValue ?? normalizedHex
    }

    init?(color: Color) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard UIColor(color).getRed(&red, green: &green, blue: &blue, alpha: &alpha) else { return nil }
        let hex = String(
            format: "#%02X%02X%02X",
            Int((red * 255).rounded()),
            Int((green * 255).rounded()),
            Int((blue * 255).rounded())
        )
        self.init(rawValue: hex)
    }

    static func normalizedHex(_ value: String) -> String? {
        guard value.count == 7, value.first == "#" else { return nil }
        let digits = value.dropFirst()
        guard digits.allSatisfy({ $0.isHexDigit }) else { return nil }
        return "#\(digits.uppercased())"
    }

    var hex: String {
        Self.preset(for: rawValue)?.hex ?? rawValue
    }

    var label: String {
        Self.preset(for: rawValue)?.label ?? "Custom \(rawValue)"
    }

    var isCustom: Bool {
        Self.preset(for: rawValue) == nil
    }

    var color: Color {
        Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    /// The activity's stored/display color is kept exact. Text on a card uses
    /// this derived accent instead, so very light selections remain readable.
    var timingTextColor: Color {
        let accent = accessibleAccent(on: .lightCardSurface)
        return Color(red: accent.red, green: accent.green, blue: accent.blue)
    }

    var rgb: RGB {
        let value = hex.dropFirst()
        return RGB(
            red: Double(Int(value.prefix(2), radix: 16) ?? 0) / 255,
            green: Double(Int(value.dropFirst(2).prefix(2), radix: 16) ?? 0) / 255,
            blue: Double(Int(value.suffix(2), radix: 16) ?? 0) / 255
        )
    }

    /// Returns a same-hue accent with at least WCAG AA normal-text contrast on
    /// the supplied card surface. This supports both light and dark surfaces
    /// without altering the saved custom color or its swatch.
    func accessibleAccent(on cardSurface: RGB, minimumContrast: Double = 4.5) -> RGB {
        let source = rgb
        guard source.contrastRatio(against: cardSurface) < minimumContrast else { return source }

        let target = cardSurface.relativeLuminance > 0.5 ? RGB.black : RGB.white
        var lower = 0.0
        var upper = 1.0
        for _ in 0..<24 {
            let midpoint = (lower + upper) / 2
            let candidate = source.blended(toward: target, amount: midpoint)
            if candidate.contrastRatio(against: cardSurface) >= minimumContrast {
                upper = midpoint
            } else {
                lower = midpoint
            }
        }
        return source.blended(toward: target, amount: upper)
    }

    init(from decoder: Decoder) throws {
        let rawValue = try decoder.singleValueContainer().decode(String.self)
        guard let color = Self(rawValue: rawValue) else {
            throw DecodingError.dataCorruptedError(
                in: try decoder.singleValueContainer(),
                debugDescription: "Activity color must be a named preset or #RRGGBB value."
            )
        }
        self = color
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }

    private static func preset(for rawValue: String) -> (hex: String, label: String)? {
        switch rawValue {
        case berry.rawValue: ("#D15296", "Berry")
        case sunflower.rawValue: ("#CAA121", "Butter")
        case sky.rawValue: ("#3691B8", "Sky")
        case lavender.rawValue: ("#757AC7", "Lavender")
        case coral.rawValue: ("#EA6A5A", "Coral")
        case tangerine.rawValue: ("#E9902A", "Tangerine")
        case mint.rawValue: ("#37A685", "Mint")
        case ocean.rawValue: ("#16768D", "Ocean")
        case indigo.rawValue: ("#4C5EBC", "Indigo")
        case plum.rawValue: ("#8D559E", "Plum")
        case slate.rawValue: ("#536273", "Slate")
        case forest.rawValue: ("#487A4A", "Forest")
        default: nil
        }
    }

    private static func preset(matchingHex hex: String) -> ActivityColor? {
        allCases.first { $0.hex == hex }
    }
}

@Model
final class MinderOverlay {
    @Attribute(.unique) var occurrenceKey: String
    /// Local arrival instructions; Calendar source notes remain on `ActivityOccurrence`.
    var detailText: String
    // Optional storage keeps this additive for an existing SwiftData store. Public accessors
    // intentionally remain nonoptional so callers and snapshots never carry persistence gaps.
    var localPeopleStorage: [String]?
    var localNotesStorage: [String]?
    var localRemindersStorage: [String]?
    var localTasksStorage: [String]?
    var localPackingItemsStorage: [String]?
    var packedItems: [String]
    var isComplete: Bool
    var updatedAt: Date
    var calendarIdentifier: String?
    var sourceEventIdentifier: String?
    var occurrenceStart: Date?
    var sourceTitle: String?
    var sourceCalendarTitle: String?
    var reviewStateRaw: String?
    var reviewReasonRaw: String?
    /// Nil intentionally means use the current Calendar-role default. This keeps
    /// existing overlays adaptive when a calendar is reclassified.
    var attentionOverrideRaw: String?

    init(
        occurrenceKey: String,
        detailText: String = "",
        localPeople: [String] = [],
        localNotes: [String] = [],
        localReminders: [String] = [],
        localTasks: [String] = [],
        localPackingItems: [String] = [],
        packedItems: [String] = [],
        isComplete: Bool = false,
        updatedAt: Date = .now,
        calendarIdentifier: String? = nil,
        sourceEventIdentifier: String? = nil,
        occurrenceStart: Date? = nil,
        sourceTitle: String? = nil,
        sourceCalendarTitle: String? = nil,
        reviewStateRaw: String? = nil,
        reviewReasonRaw: String? = nil,
        attentionOverrideRaw: String? = nil
    ) {
        self.occurrenceKey = occurrenceKey
        self.detailText = detailText
        self.localPeopleStorage = localPeople
        self.localNotesStorage = localNotes
        self.localRemindersStorage = localReminders
        self.localTasksStorage = localTasks
        self.localPackingItemsStorage = localPackingItems
        self.packedItems = packedItems
        self.isComplete = isComplete
        self.updatedAt = updatedAt
        self.calendarIdentifier = calendarIdentifier
        self.sourceEventIdentifier = sourceEventIdentifier
        self.occurrenceStart = occurrenceStart
        self.sourceTitle = sourceTitle
        self.sourceCalendarTitle = sourceCalendarTitle
        self.reviewStateRaw = reviewStateRaw
        self.reviewReasonRaw = reviewReasonRaw
        self.attentionOverrideRaw = attentionOverrideRaw
    }

    var localPeople: [String] {
        get { localPeopleStorage ?? [] }
        set { localPeopleStorage = newValue }
    }

    var localNotes: [String] {
        get { localNotesStorage ?? [] }
        set { localNotesStorage = newValue }
    }

    var localReminders: [String] {
        get { localRemindersStorage ?? [] }
        set { localRemindersStorage = newValue }
    }

    var localTasks: [String] {
        get { localTasksStorage ?? [] }
        set { localTasksStorage = newValue }
    }

    var localPackingItems: [String] {
        get { localPackingItemsStorage ?? [] }
        set { localPackingItemsStorage = newValue }
    }

    var reviewState: OverlayReviewState {
        get { OverlayReviewState(rawValue: reviewStateRaw ?? "") ?? .linked }
        set { reviewStateRaw = newValue.rawValue }
    }

    var reviewReason: OverlayReviewReason? {
        get { reviewReasonRaw.flatMap(OverlayReviewReason.init(rawValue:)) }
        set { reviewReasonRaw = newValue?.rawValue }
    }

    var attentionOverride: ActivityAttention? {
        get { attentionOverrideRaw.flatMap(ActivityAttention.init(rawValue:)) }
        set { attentionOverrideRaw = newValue?.rawValue }
    }
}

struct MinderOverlaySnapshot: Equatable, Identifiable {
    let occurrenceKey: String
    let detailText: String
    let localPeople: [String]
    let localNotes: [String]
    let localReminders: [String]
    let localTasks: [String]
    let localPackingItems: [String]
    let packedItems: [String]
    let isComplete: Bool
    let updatedAt: Date
    let calendarIdentifier: String?
    let sourceEventIdentifier: String?
    let occurrenceStart: Date?
    let sourceTitle: String?
    let sourceCalendarTitle: String?
    let reviewState: OverlayReviewState
    let reviewReason: OverlayReviewReason?
    let attentionOverride: ActivityAttention?

    var id: String { occurrenceKey }

    init(
        occurrenceKey: String,
        detailText: String,
        localPeople: [String] = [],
        localNotes: [String] = [],
        localReminders: [String] = [],
        localTasks: [String] = [],
        localPackingItems: [String] = [],
        packedItems: [String],
        isComplete: Bool,
        updatedAt: Date,
        calendarIdentifier: String?,
        sourceEventIdentifier: String?,
        occurrenceStart: Date?,
        sourceTitle: String?,
        sourceCalendarTitle: String?,
        reviewState: OverlayReviewState,
        reviewReason: OverlayReviewReason?,
        attentionOverride: ActivityAttention? = nil
    ) {
        self.occurrenceKey = occurrenceKey
        self.detailText = detailText
        self.localPeople = localPeople
        self.localNotes = localNotes
        self.localReminders = localReminders
        self.localTasks = localTasks
        self.localPackingItems = localPackingItems
        self.packedItems = packedItems
        self.isComplete = isComplete
        self.updatedAt = updatedAt
        self.calendarIdentifier = calendarIdentifier
        self.sourceEventIdentifier = sourceEventIdentifier
        self.occurrenceStart = occurrenceStart
        self.sourceTitle = sourceTitle
        self.sourceCalendarTitle = sourceCalendarTitle
        self.reviewState = reviewState
        self.reviewReason = reviewReason
        self.attentionOverride = attentionOverride
    }
}

/// The editable Minder-owned details for one imported calendar occurrence. This is deliberately
/// separate from Calendar facts so the import stays read/refresh-only.
struct ImportedMinderDetailsDraft: Equatable {
    var arrivalInstructions: String
    var people: [String]
    var localNotes: [String]
    var reminders: [String]
    var tasks: [String]

    init(
        arrivalInstructions: String = "",
        people: [String] = [],
        localNotes: [String] = [],
        reminders: [String] = [],
        tasks: [String] = []
    ) {
        self.arrivalInstructions = arrivalInstructions
        self.people = people
        self.localNotes = localNotes
        self.reminders = reminders
        self.tasks = tasks
    }

    var normalized: ImportedMinderDetailsDraft {
        ImportedMinderDetailsDraft(
            arrivalInstructions: arrivalInstructions.trimmingCharacters(in: .whitespacesAndNewlines),
            people: normalizedStrings(people),
            localNotes: normalizedStrings(localNotes),
            reminders: normalizedStrings(reminders),
            tasks: normalizedStrings(tasks)
        )
    }

    var isEmpty: Bool {
        let value = normalized
        return value.arrivalInstructions.isEmpty
            && value.people.isEmpty
            && value.localNotes.isEmpty
            && value.reminders.isEmpty
            && value.tasks.isEmpty
    }

    private func normalizedStrings(_ values: [String]) -> [String] {
        values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }
}

struct OverlayReviewCandidate: Equatable, Identifiable {
    let snapshot: MinderOverlaySnapshot
    let reason: OverlayReviewReason
    /// A single active Calendar occurrence that is safe to show for an explicit
    /// review-and-attach decision. This is presentation only; it never moves an
    /// overlay during refresh or rendering.
    let possibleMatch: ActivityOccurrence?
    /// The exact local state already attached to the possible Calendar match
    /// when this review was opened. An action-time attach verifies it before
    /// retaining an attention-only destination overlay.
    let possibleMatchOverlay: MinderOverlaySnapshot?

    var id: String { snapshot.occurrenceKey }

    var hasUniquePossibleMatch: Bool { possibleMatch != nil }

    var accessibilityKey: String {
        let source = snapshot.sourceEventIdentifier ?? "saved-detail"
        let seconds = Int64((snapshot.occurrenceStart ?? .distantPast).timeIntervalSince1970.rounded())
        return "\(source)-\(seconds)"
    }
}

enum OverlayReviewClassifier {
    /// `ActivityIdentity.occurrenceKey` records its start at one-second precision.
    /// One second is therefore the narrowest non-zero allowance for a Calendar
    /// source that represents the same scheduled time on an adjacent second. A
    /// larger window could turn a real reschedule into an apparent match.
    static let possibleMatchTimeTolerance: TimeInterval = 1

    static func candidates(
        overlays: [MinderOverlaySnapshot],
        occurrences: [ActivityOccurrence],
        selectedCalendarIDs: Set<String>,
        unavailableCalendarIDs: Set<String>,
        queriedInterval: DateInterval?
    ) -> [OverlayReviewCandidate] {
        let occurrencesByKey = Dictionary(
            occurrences.map { ($0.id.occurrenceKey, $0) },
            uniquingKeysWith: { first, _ in first }
        )
        let overlaysByKey = Dictionary(
            overlays.map { ($0.occurrenceKey, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        return overlays.compactMap { overlay in
            guard overlay.reviewState != .keptAsNote,
                  let calendarID = overlay.calendarIdentifier,
                  let occurrenceStart = overlay.occurrenceStart else { return nil }

            if unavailableCalendarIDs.contains(calendarID) {
                return OverlayReviewCandidate(
                    snapshot: overlay,
                    reason: .unavailableCalendar,
                    possibleMatch: nil,
                    possibleMatchOverlay: nil
                )
            }

            guard selectedCalendarIDs.contains(calendarID) else { return nil }

            if let occurrence = occurrencesByKey[overlay.occurrenceKey] {
                guard occurrence.sourceStatus == .canceled else { return nil }
                return OverlayReviewCandidate(
                    snapshot: overlay,
                    reason: .canceledOccurrence,
                    possibleMatch: nil,
                    possibleMatchOverlay: nil
                )
            }

            guard let queriedInterval, queriedInterval.contains(occurrenceStart) else { return nil }
            let possibleMatch = uniquePossibleMatch(for: overlay, in: occurrences)
            return OverlayReviewCandidate(
                snapshot: overlay,
                reason: .missingOccurrence,
                possibleMatch: possibleMatch,
                possibleMatchOverlay: possibleMatch.flatMap { overlaysByKey[$0.id.occurrenceKey] }
            )
        }
        .sorted {
            ($0.snapshot.occurrenceStart ?? .distantPast) < ($1.snapshot.occurrenceStart ?? .distantPast)
        }
    }

    /// Finds the one review candidate a current Today occurrence may offer to
    /// attach. If two saved overlays point to the same occurrence, Today shows
    /// neither: the user must resolve the ambiguity in review instead of seeing a
    /// misleading one-to-one suggestion.
    static func uniqueReviewCandidate(
        forPossibleMatch occurrence: ActivityOccurrence,
        in candidates: [OverlayReviewCandidate]
    ) -> OverlayReviewCandidate? {
        let matches = candidates.filter { $0.possibleMatch?.id == occurrence.id }
        return matches.count == 1 ? matches.first : nil
    }

    /// Reuses the review classifier's exact matching rule at attach time. This
    /// avoids treating a stale sheet suggestion as authority after Calendar has
    /// changed.
    static func isUniquePossibleMatch(
        _ occurrence: ActivityOccurrence,
        for overlay: MinderOverlaySnapshot,
        in occurrences: [ActivityOccurrence]
    ) -> Bool {
        uniquePossibleMatch(for: overlay, in: occurrences) == occurrence
    }

    private static func uniquePossibleMatch(
        for overlay: MinderOverlaySnapshot,
        in occurrences: [ActivityOccurrence]
    ) -> ActivityOccurrence? {
        guard
            let calendarID = overlay.calendarIdentifier,
            let savedTitle = normalizedTitle(overlay.sourceTitle),
            let savedStart = overlay.occurrenceStart
        else { return nil }

        let matches = occurrences.filter { occurrence in
            occurrence.sourceStatus == .active
                && occurrence.id.occurrenceKey != overlay.occurrenceKey
                && occurrence.id.calendarIdentifier == calendarID
                && normalizedTitle(occurrence.title) == savedTitle
                && abs(occurrence.id.occurrenceStart.timeIntervalSince(savedStart)) <= possibleMatchTimeTolerance
        }
        return matches.count == 1 ? matches[0] : nil
    }

    private static func normalizedTitle(_ title: String?) -> String? {
        guard let title else { return nil }
        let normalized = title
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        return normalized.isEmpty ? nil : normalized
    }
}

struct MinderOverlayMutationReceipt: Equatable {
    /// The exact local state before the mutation. `nil` means the mutation
    /// created this occurrence's first overlay.
    let previous: MinderOverlaySnapshot?
    /// The exact local state saved by the mutation.
    let current: MinderOverlaySnapshot
}

/// The exact before/after state of a review mutation. Review removal has no
/// current snapshot because the overlay no longer exists after the save.
struct MinderOverlayReviewMutationReceipt: Equatable {
    let previous: MinderOverlaySnapshot
    let current: MinderOverlaySnapshot?
}

struct OverlayReattachment: Equatable {
    /// The exact local state before the user attached it to the reviewed item.
    let previousOverlay: MinderOverlaySnapshot
    /// The current occurrence may already have a local attention-only overlay,
    /// such as Hidden today. Keep that exact state so Undo can restore it.
    let previousDestination: MinderOverlaySnapshot?
    /// The exact local state written for the current Calendar occurrence.
    let attachedOverlay: MinderOverlaySnapshot
}

enum MinderOverlayStore {
    typealias PersistOperation = (ModelContext) throws -> Void

    enum Error: Swift.Error, Equatable {
        case emptyLocalDetails
        case attachmentRequiresUniquePossibleMatch
        case attachmentSourceMissing
        case attachmentSourceChanged
        case attachmentSourceOccurrenceNoLongerMissing
        case attachmentDestinationMissing
        case attachmentDestinationChanged
        case attachmentDestinationOverlayChanged
        case attachmentNoLongerUniquePossibleMatch
        case attachmentDestinationAlreadyHasOverlay
        case attachmentUndoNoLongerSafe
    }

    static func overlay(forOccurrenceKey key: String, in context: ModelContext) throws -> MinderOverlay? {
        let descriptor = FetchDescriptor<MinderOverlay>(
            predicate: #Predicate { $0.occurrenceKey == key }
        )
        return try context.fetch(descriptor).first
    }

    static func overlay(for identity: ActivityIdentity, in context: ModelContext) throws -> MinderOverlay? {
        try overlay(forOccurrenceKey: identity.occurrenceKey, in: context)
    }

    /// Resolves an imported occurrence's attention from its exact local override,
    /// or from the current Calendar role when it has never been overridden.
    static func attention(for activity: ActivityOccurrence, overlay: MinderOverlay?) -> ActivityAttention {
        overlay?.attentionOverride ?? ActivityAttention.defaultForImportedCalendar(role: activity.sourceAttentionRole)
    }

    /// Changes only Minder's local attention treatment for one exact imported
    /// occurrence. Calendar data is never written. Passing nil restores the
    /// Calendar-role default. The complete previous overlay snapshot supports Undo.
    @discardableResult
    static func setAttention(
        _ attention: ActivityAttention?,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        try setAttentionWithReceipt(
            attention,
            for: activity,
            in: context,
            now: now
        ).previous
    }

    /// Saves an imported occurrence's local attention treatment and returns the
    /// complete before/after overlays. The exact current snapshot lets callers
    /// refuse Undo after another local change has been saved.
    static func setAttentionWithReceipt(
        _ attention: ActivityAttention?,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt {
        let existing = try overlay(for: activity.id, in: context)
        let previous: MinderOverlaySnapshot?
        if let existing { previous = snapshot(of: existing) } else { previous = nil }
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
                applyActivityIdentity(of: activity, to: overlay)
                overlay.reviewState = .linked
                overlay.reviewReason = nil
            } else {
                fillMissingActivityIdentity(of: activity, in: overlay)
            }

            overlay.attentionOverride = attention
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            // Roll back both field updates and a first-overlay insertion. This
            // prevents an unrelated later save from leaking a failed change.
            context.rollback()
            throw error
        }
    }

    /// Saves the packed state for one imported calendar occurrence without changing its source event.
    /// The returned snapshot is the complete local state before this mutation. A `nil` snapshot
    /// means this packing change created the occurrence's first local overlay; Undo can remove it
    /// with `removeSnapshot(occurrenceKey:in:)`.
    @discardableResult
    static func setPackedItems(
        _ packedItems: [String],
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        try setPackedItemsWithReceipt(
            packedItems,
            for: activity,
            in: context,
            now: now
        ).previous
    }

    /// Saves packing and returns both sides of the mutation so guarded Undo
    /// does not need to refetch mutable state after the save.
    static func setPackedItemsWithReceipt(
        _ packedItems: [String],
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt {
        let existing = try overlay(for: activity.id, in: context)
        let previous: MinderOverlaySnapshot?
        if let existing { previous = snapshot(of: existing) } else { previous = nil }
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
                applyActivityIdentity(of: activity, to: overlay)
                overlay.reviewState = .linked
                overlay.reviewReason = nil
            } else {
                fillMissingActivityIdentity(of: activity, in: overlay)
            }

            overlay.packedItems = uniquePackingItems(packedItems)
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Toggles one packing row for exactly one dated imported occurrence.
    @discardableResult
    static func togglePackedItem(
        _ item: String,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        try togglePackedItemWithReceipt(
            item,
            for: activity,
            in: context,
            now: now
        ).previous
    }

    /// Toggles one packing row and returns the exact before/after snapshots
    /// from the same successful mutation.
    static func togglePackedItemWithReceipt(
        _ item: String,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt {
        let existingItems = try overlay(for: activity.id, in: context)?.packedItems ?? []
        let updatedItems: [String]
        if existingItems.contains(item) {
            updatedItems = existingItems.filter { $0 != item }
        } else {
            updatedItems = existingItems + [item]
        }
        return try setPackedItemsWithReceipt(
            updatedItems,
            for: activity,
            in: context,
            now: now,
            persist: persist
        )
    }

    @discardableResult
    static func save(
        detailText: String,
        for identity: ActivityIdentity,
        in context: ModelContext
    ) throws -> MinderOverlay {
        let overlay = try overlay(for: identity, in: context)
            ?? MinderOverlay(occurrenceKey: identity.occurrenceKey)

        if overlay.modelContext == nil {
            context.insert(overlay)
        }

        overlay.detailText = detailText
        overlay.updatedAt = .now
        try context.save()
        return overlay
    }

    @discardableResult
    static func save(
        detailText: String,
        for activity: ActivityOccurrence,
        in context: ModelContext
    ) throws -> MinderOverlay {
        let overlay = try overlay(for: activity.id, in: context)
            ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        if overlay.modelContext == nil {
            context.insert(overlay)
        }

        overlay.detailText = detailText
        overlay.calendarIdentifier = activity.id.calendarIdentifier
        overlay.sourceEventIdentifier = activity.id.sourceEventIdentifier
        overlay.occurrenceStart = activity.id.occurrenceStart
        overlay.sourceTitle = activity.title
        overlay.sourceCalendarTitle = activity.sourceCalendarTitle
        overlay.reviewState = .linked
        overlay.reviewReason = nil
        overlay.updatedAt = .now
        try context.save()
        return overlay
    }

    /// Saves detail for exactly one imported, dated occurrence. The returned snapshot is the
    /// complete local state before the detail change. `nil` means this created the occurrence's
    /// first local overlay; Undo should remove that overlay with `removeSnapshot`.
    @discardableResult
    static func setDetailText(
        _ detailText: String,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        let existing = try overlay(for: activity.id, in: context)
        let previous: MinderOverlaySnapshot?
        if let existing { previous = snapshot(of: existing) } else { previous = nil }
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        if overlay.modelContext == nil {
            context.insert(overlay)
            applyActivityIdentity(of: activity, to: overlay)
            overlay.reviewState = .linked
            overlay.reviewReason = nil
        } else {
            fillMissingActivityIdentity(of: activity, in: overlay)
        }

        overlay.detailText = detailText
        overlay.updatedAt = now
        try context.save()
        return previous
    }

    /// Clears only the imported detail for exactly one dated occurrence. Packing, completion,
    /// review state, and source identity remain in place. The returned snapshot can be restored
    /// directly for Undo.
    @discardableResult
    static func removeDetail(
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        guard let overlay = try overlay(for: activity.id, in: context) else { return nil }
        let previous = snapshot(of: overlay)
        fillMissingActivityIdentity(of: activity, in: overlay)
        overlay.detailText = ""
        overlay.updatedAt = now
        try context.save()
        return previous
    }

    /// Saves the complete, reviewed set of Minder-owned details for exactly one dated Calendar
    /// occurrence. Calendar facts are never changed. A `nil` snapshot means this is the first
    /// local overlay, so Undo may remove that newly-created overlay by occurrence key.
    @discardableResult
    static func saveLocalDetails(
        _ draft: ImportedMinderDetailsDraft,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        try saveLocalDetailsWithReceipt(
            draft,
            for: activity,
            in: context,
            now: now
        ).previous
    }

    /// Saves reviewed Minder-owned details and returns the exact overlay state
    /// before and after the successful mutation for guarded whole-overlay Undo.
    static func saveLocalDetailsWithReceipt(
        _ draft: ImportedMinderDetailsDraft,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt {
        let normalized = draft.normalized
        guard !normalized.isEmpty else { throw Error.emptyLocalDetails }
        let existing = try overlay(for: activity.id, in: context)
        let previous: MinderOverlaySnapshot?
        if let existing { previous = snapshot(of: existing) } else { previous = nil }
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
                applyActivityIdentity(of: activity, to: overlay)
                overlay.reviewState = .linked
                overlay.reviewReason = nil
            } else {
                fillMissingActivityIdentity(of: activity, in: overlay)
            }

            overlay.detailText = normalized.arrivalInstructions
            overlay.localPeople = normalized.people
            overlay.localNotes = normalized.localNotes
            overlay.localReminders = normalized.reminders
            overlay.localTasks = normalized.tasks
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Clears all written Minder detail fields while intentionally retaining the overlay. Packing,
    /// completion, review state, and source identity belong to separate local contracts and must
    /// survive this operation.
    @discardableResult
    static func removeLocalDetails(
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        guard let receipt = try removeLocalDetailsWithReceipt(
            for: activity,
            in: context,
            now: now
        ) else { return nil }
        return receipt.previous
    }

    /// Clears reviewed Minder-owned details and returns the exact overlay state
    /// before and after the successful mutation for guarded whole-overlay Undo.
    static func removeLocalDetailsWithReceipt(
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt? {
        guard let overlay = try overlay(for: activity.id, in: context) else { return nil }
        let previous = snapshot(of: overlay)
        do {
            fillMissingActivityIdentity(of: activity, in: overlay)
            overlay.detailText = ""
            overlay.localPeople = []
            overlay.localNotes = []
            overlay.localReminders = []
            overlay.localTasks = []
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func setCompletion(
        _ isComplete: Bool,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderOverlaySnapshot? {
        try setCompletionWithReceipt(
            isComplete,
            for: activity,
            in: context,
            now: now
        ).previous
    }

    /// Saves completion and returns both sides of the mutation so guarded Undo
    /// does not need to refetch mutable state after the save.
    static func setCompletionWithReceipt(
        _ isComplete: Bool,
        for activity: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayMutationReceipt {
        let existing = try overlay(for: activity.id, in: context)
        let previous: MinderOverlaySnapshot?
        if let existing { previous = snapshot(of: existing) } else { previous = nil }
        let overlay = existing ?? MinderOverlay(occurrenceKey: activity.id.occurrenceKey)

        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
            }

            overlay.isComplete = isComplete
            overlay.calendarIdentifier = activity.id.calendarIdentifier
            overlay.sourceEventIdentifier = activity.id.sourceEventIdentifier
            overlay.occurrenceStart = activity.id.occurrenceStart
            overlay.sourceTitle = activity.title
            overlay.sourceCalendarTitle = activity.sourceCalendarTitle
            overlay.reviewState = .linked
            overlay.reviewReason = nil
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func remove(for identity: ActivityIdentity, in context: ModelContext) throws -> String? {
        guard let overlay = try overlay(for: identity, in: context) else { return nil }
        let removedText = overlay.detailText
        context.delete(overlay)
        try context.save()
        return removedText
    }

    static func snapshot(of overlay: MinderOverlay) -> MinderOverlaySnapshot {
        MinderOverlaySnapshot(
            occurrenceKey: overlay.occurrenceKey,
            detailText: overlay.detailText,
            localPeople: overlay.localPeople,
            localNotes: overlay.localNotes,
            localReminders: overlay.localReminders,
            localTasks: overlay.localTasks,
            localPackingItems: overlay.localPackingItems,
            packedItems: overlay.packedItems,
            isComplete: overlay.isComplete,
            updatedAt: overlay.updatedAt,
            calendarIdentifier: overlay.calendarIdentifier,
            sourceEventIdentifier: overlay.sourceEventIdentifier,
            occurrenceStart: overlay.occurrenceStart,
            sourceTitle: overlay.sourceTitle,
            sourceCalendarTitle: overlay.sourceCalendarTitle,
            reviewState: overlay.reviewState,
            reviewReason: overlay.reviewReason,
            attentionOverride: overlay.attentionOverride
        )
    }

    @discardableResult
    static func keepAsNote(
        occurrenceKey: String,
        reason: OverlayReviewReason,
        in context: ModelContext
    ) throws -> MinderOverlaySnapshot? {
        try keepAsNoteWithReceipt(
            occurrenceKey: occurrenceKey,
            reason: reason,
            in: context
        )?.previous
    }

    /// Marks an unmatched saved overlay as a note and returns the exact state
    /// saved by the action. The mutation is rolled back if persistence fails.
    static func keepAsNoteWithReceipt(
        occurrenceKey: String,
        reason: OverlayReviewReason,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayReviewMutationReceipt? {
        guard let overlay = try overlay(forOccurrenceKey: occurrenceKey, in: context) else { return nil }
        let previous = snapshot(of: overlay)
        do {
            overlay.reviewState = .keptAsNote
            overlay.reviewReason = reason
            overlay.updatedAt = now
            try persist(context)
            return MinderOverlayReviewMutationReceipt(
                previous: previous,
                current: snapshot(of: overlay)
            )
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func removeSnapshot(
        occurrenceKey: String,
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlaySnapshot? {
        try removeSnapshotWithReceipt(
            occurrenceKey: occurrenceKey,
            in: context,
            persist: persist
        )?.previous
    }

    /// Removes an unmatched saved overlay and returns the exact deleted state.
    /// Its `current` snapshot is nil because no overlay remains after success.
    static func removeSnapshotWithReceipt(
        occurrenceKey: String,
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlayReviewMutationReceipt? {
        guard let overlay = try overlay(forOccurrenceKey: occurrenceKey, in: context) else { return nil }
        let removed = snapshot(of: overlay)
        do {
            context.delete(overlay)
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
        return MinderOverlayReviewMutationReceipt(previous: removed, current: nil)
    }

    /// Moves a saved overlay only after an explicit review action. The Calendar
    /// is never written. All validation finishes before either local overlay is
    /// changed, and the source deletion and destination insert are saved together.
    static func attachReviewedOverlay(
        _ candidate: OverlayReviewCandidate,
        to occurrence: ActivityOccurrence,
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> OverlayReattachment {
        guard
            candidate.reason == .missingOccurrence,
            candidate.possibleMatch?.id == occurrence.id,
            candidate.snapshot.occurrenceKey != occurrence.id.occurrenceKey
        else {
            throw Error.attachmentRequiresUniquePossibleMatch
        }

        guard let source = try overlay(forOccurrenceKey: candidate.snapshot.occurrenceKey, in: context) else {
            throw Error.attachmentSourceMissing
        }
        let previous = snapshot(of: source)
        let existingDestination = try overlay(for: occurrence.id, in: context)
        let previousDestination: MinderOverlaySnapshot?
        if let existingDestination { previousDestination = snapshot(of: existingDestination) } else { previousDestination = nil }
        if let previousDestination, destinationHasConflictingState(previousDestination) {
            throw Error.attachmentDestinationAlreadyHasOverlay
        }

        let attached = snapshot(
            for: occurrence,
            copying: previous,
            preserving: previousDestination,
            now: now
        )
        do {
            let destination = existingDestination ?? MinderOverlay(occurrenceKey: occurrence.id.occurrenceKey)
            apply(snapshot: attached, to: destination)

            if destination.modelContext == nil {
                context.insert(destination)
            }
            context.delete(source)
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
        return OverlayReattachment(
            previousOverlay: previous,
            previousDestination: previousDestination,
            attachedOverlay: attached
        )
    }

    /// Revalidates a review sheet's captured source, destination, and unique
    /// Calendar match against freshly resolved occurrences before moving a local
    /// overlay. Calendar data is never written. Every failed check exits before
    /// either local overlay changes.
    static func attachReviewedOverlay(
        _ candidate: OverlayReviewCandidate,
        to occurrence: ActivityOccurrence,
        currentOccurrences: [ActivityOccurrence],
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> OverlayReattachment {
        guard
            candidate.reason == .missingOccurrence,
            let reviewedDestination = candidate.possibleMatch,
            reviewedDestination == occurrence,
            candidate.snapshot.occurrenceKey != occurrence.id.occurrenceKey
        else {
            throw Error.attachmentRequiresUniquePossibleMatch
        }

        guard let source = try overlay(forOccurrenceKey: candidate.snapshot.occurrenceKey, in: context) else {
            throw Error.attachmentSourceMissing
        }
        guard snapshot(of: source) == candidate.snapshot else {
            throw Error.attachmentSourceChanged
        }

        guard !currentOccurrences.contains(where: { $0.id.occurrenceKey == candidate.snapshot.occurrenceKey }) else {
            throw Error.attachmentSourceOccurrenceNoLongerMissing
        }

        let currentDestinations = currentOccurrences.filter { $0.id == occurrence.id }
        guard currentDestinations.count == 1 else {
            throw Error.attachmentDestinationMissing
        }
        let currentDestination = currentDestinations[0]
        guard currentDestination == reviewedDestination else {
            throw Error.attachmentDestinationChanged
        }
        guard OverlayReviewClassifier.isUniquePossibleMatch(
            currentDestination,
            for: candidate.snapshot,
            in: currentOccurrences
        ) else {
            throw Error.attachmentNoLongerUniquePossibleMatch
        }

        let destinationOverlay = try overlay(for: currentDestination.id, in: context)
        let currentDestinationOverlay: MinderOverlaySnapshot?
        if let destinationOverlay { currentDestinationOverlay = snapshot(of: destinationOverlay) } else { currentDestinationOverlay = nil }
        guard currentDestinationOverlay == candidate.possibleMatchOverlay else {
            throw Error.attachmentDestinationOverlayChanged
        }

        return try attachReviewedOverlay(
            candidate,
            to: currentDestination,
            in: context,
            now: now,
            persist: persist
        )
    }

    /// Reverses an explicit reattachment only while the attached destination has
    /// not changed and no separate overlay has appeared at the old occurrence.
    /// This keeps Undo from overwriting newer local work.
    static func undoReattachment(
        _ reattachment: OverlayReattachment,
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws {
        guard
            let attached = try overlay(forOccurrenceKey: reattachment.attachedOverlay.occurrenceKey, in: context),
            snapshot(of: attached) == reattachment.attachedOverlay,
            try overlay(forOccurrenceKey: reattachment.previousOverlay.occurrenceKey, in: context) == nil
        else {
            throw Error.attachmentUndoNoLongerSafe
        }

        do {
            let previous = MinderOverlay(occurrenceKey: reattachment.previousOverlay.occurrenceKey)
            apply(snapshot: reattachment.previousOverlay, to: previous)
            context.insert(previous)
            if let previousDestination = reattachment.previousDestination {
                apply(snapshot: previousDestination, to: attached)
            } else {
                context.delete(attached)
            }
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    @discardableResult
    static func restore(
        _ snapshot: MinderOverlaySnapshot,
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws -> MinderOverlay {
        let overlay = try overlay(forOccurrenceKey: snapshot.occurrenceKey, in: context)
            ?? MinderOverlay(occurrenceKey: snapshot.occurrenceKey)

        do {
            if overlay.modelContext == nil {
                context.insert(overlay)
            }

            apply(snapshot: snapshot, to: overlay)
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
        return overlay
    }

    private static func snapshot(
        for activity: ActivityOccurrence,
        copying source: MinderOverlaySnapshot,
        preserving destination: MinderOverlaySnapshot?,
        now: Date
    ) -> MinderOverlaySnapshot {
        MinderOverlaySnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            detailText: source.detailText,
            localPeople: source.localPeople,
            localNotes: source.localNotes,
            localReminders: source.localReminders,
            localTasks: source.localTasks,
            localPackingItems: source.localPackingItems,
            packedItems: source.packedItems,
            isComplete: source.isComplete,
            updatedAt: now,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.id.occurrenceStart,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            reviewState: .linked,
            reviewReason: nil,
            attentionOverride: destination?.attentionOverride ?? source.attentionOverride
        )
    }

    /// An attention-only overlay is safe to keep while attaching reviewed
    /// written details. Any authored detail or packing state needs its own
    /// conflict review and is never overwritten here. A stale completion flag is
    /// not authored state: imported events carry no completion (ADR-0016), so it
    /// must not block an attachment the user can neither see nor clear.
    private static func destinationHasConflictingState(_ snapshot: MinderOverlaySnapshot) -> Bool {
        !snapshot.detailText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !snapshot.localPeople.isEmpty
            || !snapshot.localNotes.isEmpty
            || !snapshot.localReminders.isEmpty
            || !snapshot.localTasks.isEmpty
            || !snapshot.localPackingItems.isEmpty
            || !snapshot.packedItems.isEmpty
    }

    private static func apply(snapshot: MinderOverlaySnapshot, to overlay: MinderOverlay) {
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

    private static func uniquePackingItems(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private static func applyActivityIdentity(of activity: ActivityOccurrence, to overlay: MinderOverlay) {
        overlay.calendarIdentifier = activity.id.calendarIdentifier
        overlay.sourceEventIdentifier = activity.id.sourceEventIdentifier
        overlay.occurrenceStart = activity.id.occurrenceStart
        overlay.sourceTitle = activity.title
        overlay.sourceCalendarTitle = activity.sourceCalendarTitle
    }

    private static func fillMissingActivityIdentity(of activity: ActivityOccurrence, in overlay: MinderOverlay) {
        if overlay.calendarIdentifier == nil { overlay.calendarIdentifier = activity.id.calendarIdentifier }
        if overlay.sourceEventIdentifier == nil { overlay.sourceEventIdentifier = activity.id.sourceEventIdentifier }
        if overlay.occurrenceStart == nil { overlay.occurrenceStart = activity.id.occurrenceStart }
        if overlay.sourceTitle == nil { overlay.sourceTitle = activity.title }
        if overlay.sourceCalendarTitle == nil { overlay.sourceCalendarTitle = activity.sourceCalendarTitle }
    }
}
