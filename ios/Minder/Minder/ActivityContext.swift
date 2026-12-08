import Foundation
import SwiftData

/// A person-approved local context for an activity. Context is deliberately
/// independent from source and attention: one activity can belong to more than
/// one context without changing either its Calendar authority or Today role.
enum ActivityContext: String, CaseIterable, Codable, Hashable, Identifiable {
    case work
    case travel
    case family
    case personal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .work: "Work"
        case .travel: "Travel"
        case .family: "Family"
        case .personal: "Personal"
        }
    }

    var systemImage: String {
        switch self {
        case .work: "briefcase"
        case .travel: "airplane"
        case .family: "person.2"
        case .personal: "person"
        }
    }
}

/// A stable local key for any Today item. It contains no source content and
/// preserves the exact occurrence/record identity already used by Minder.
enum ActivityContextIdentity {
    static func key(for item: TodayCardItem) -> String {
        switch item {
        case .calendar(let activity): "calendar:\(activity.id.occurrenceKey)"
        case .minder(let activity): "minder:\(activity.id.uuidString)"
        case .trip(let projection): "trip:\(projection.segment.id.uuidString)"
        case .importedTask(let task): "task:\(task.stableID)"
        }
    }
}

@Model
final class ActivityContextMetadata {
    @Attribute(.unique) var activityKey: String
    var approvedContextRaw: [String]
    var updatedAt: Date

    init(activityKey: String, approvedContextRaw: [String] = [], updatedAt: Date = .now) {
        self.activityKey = activityKey
        self.approvedContextRaw = approvedContextRaw
        self.updatedAt = updatedAt
    }

    var approvedContexts: Set<ActivityContext> {
        get { Set(approvedContextRaw.compactMap(ActivityContext.init(rawValue:))) }
        set { approvedContextRaw = newValue.map(\.rawValue).sorted() }
    }
}

struct ActivityContextSnapshot: Equatable {
    let activityKey: String
    let approvedContexts: Set<ActivityContext>
    let updatedAt: Date
}

struct ActivityContextChange: Equatable, Identifiable {
    let activityKey: String
    let title: String
    let contexts: Set<ActivityContext>

    var id: String { activityKey }
}

/// The exact local category change that Minder saved. Undo must only apply this
/// receipt while the saved state is still exactly the state it created.
struct ActivityContextMutationReceipt: Equatable {
    let changes: [ActivityContextChange]
    let previous: [ActivityContextSnapshot?]
    let current: [ActivityContextSnapshot?]
}

enum ActivityContextStoreError: Error, Equatable {
    case receiptLengthMismatch
    case duplicateActivityKey(String)
    case receiptIdentityMismatch(String)
    case staleUndo(activityKey: String)
}

@MainActor
enum ActivityContextStore {
    typealias PersistOperation = @MainActor (ModelContext) throws -> Void

    static func metadata(for key: String, in context: ModelContext) throws -> ActivityContextMetadata? {
        var descriptor = FetchDescriptor<ActivityContextMetadata>(predicate: #Predicate { $0.activityKey == key })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    static func contexts(for key: String, in context: ModelContext) -> Set<ActivityContext> {
        (try? metadata(for: key, in: context)?.approvedContexts) ?? []
    }

    static func snapshot(of metadata: ActivityContextMetadata) -> ActivityContextSnapshot {
        .init(
            activityKey: metadata.activityKey,
            approvedContexts: metadata.approvedContexts,
            updatedAt: metadata.updatedAt
        )
    }

    /// Applies only approved review choices. An empty set removes the local
    /// metadata record rather than creating an uncategorized shadow record.
    @discardableResult
    static func apply(
        _ changes: [ActivityContextChange],
        in context: ModelContext,
        now: Date = .now
    ) throws -> [ActivityContextSnapshot?] {
        try applyWithReceipt(changes, in: context, now: now).previous
    }

    /// Saves a receipt containing both the state that existed before review and
    /// the exact state created by this review.
    static func applyWithReceipt(
        _ changes: [ActivityContextChange],
        in context: ModelContext,
        now: Date = .now,
        persist: PersistOperation = { try $0.save() }
    ) throws -> ActivityContextMutationReceipt {
        try validateChanges(changes)
        let previous = try snapshots(for: changes, in: context)

        do {
            try applySnapshots(changes.map(\.activityKey), snapshots: changes.map { change in
                change.contexts.isEmpty ? nil : .init(
                    activityKey: change.activityKey,
                    approvedContexts: change.contexts,
                    updatedAt: now
                )
            }, in: context)
            let current = try snapshots(for: changes, in: context)
            let receipt = ActivityContextMutationReceipt(changes: changes, previous: previous, current: current)
            try validate(receipt)
            try persist(context)
            return receipt
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Restores legacy snapshots without a freshness check. New UI should use
    /// `undo(_:in:persist:)` so a stale Undo cannot overwrite newer choices.
    static func restore(
        _ snapshots: [ActivityContextSnapshot?],
        for changes: [ActivityContextChange],
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws {
        try validate(changes: changes, snapshots: snapshots)
        do {
            try applySnapshots(changes.map(\.activityKey), snapshots: snapshots, in: context)
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Restores a receipt only if every affected record still equals the state
    /// this receipt created. This makes Undo reversible without erasing a later
    /// review action.
    static func undo(
        _ receipt: ActivityContextMutationReceipt,
        in context: ModelContext,
        persist: PersistOperation = { try $0.save() }
    ) throws {
        try validate(receipt)
        let live = try snapshots(for: receipt.changes, in: context)
        for (index, liveSnapshot) in live.enumerated() where liveSnapshot != receipt.current[index] {
            throw ActivityContextStoreError.staleUndo(activityKey: receipt.changes[index].activityKey)
        }

        do {
            try applySnapshots(receipt.changes.map(\.activityKey), snapshots: receipt.previous, in: context)
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func snapshots(
        for changes: [ActivityContextChange],
        in context: ModelContext
    ) throws -> [ActivityContextSnapshot?] {
        try changes.map { try metadata(for: $0.activityKey, in: context).map(snapshot(of:)) }
    }

    private static func applySnapshots(
        _ activityKeys: [String],
        snapshots: [ActivityContextSnapshot?],
        in context: ModelContext
    ) throws {
        guard activityKeys.count == snapshots.count else {
            throw ActivityContextStoreError.receiptLengthMismatch
        }

        for (index, activityKey) in activityKeys.enumerated() {
            let existing = try metadata(for: activityKey, in: context)
            guard let snapshot = snapshots[index] else {
                if let existing { context.delete(existing) }
                continue
            }
            let metadata = existing ?? ActivityContextMetadata(activityKey: snapshot.activityKey)
            if metadata.modelContext == nil { context.insert(metadata) }
            metadata.approvedContexts = snapshot.approvedContexts
            metadata.updatedAt = snapshot.updatedAt
        }
    }

    private static func validateChanges(_ changes: [ActivityContextChange]) throws {
        var seen = Set<String>()
        for change in changes where !seen.insert(change.activityKey).inserted {
            throw ActivityContextStoreError.duplicateActivityKey(change.activityKey)
        }
    }

    private static func validate(changes: [ActivityContextChange], snapshots: [ActivityContextSnapshot?]) throws {
        guard changes.count == snapshots.count else {
            throw ActivityContextStoreError.receiptLengthMismatch
        }
        try validateChanges(changes)
        for (change, snapshot) in zip(changes, snapshots) {
            if let snapshot, snapshot.activityKey != change.activityKey {
                throw ActivityContextStoreError.receiptIdentityMismatch(change.activityKey)
            }
        }
    }

    private static func validate(_ receipt: ActivityContextMutationReceipt) throws {
        try validate(changes: receipt.changes, snapshots: receipt.previous)
        try validate(changes: receipt.changes, snapshots: receipt.current)
    }
}

struct ReviewSweepCandidate: Identifiable {
    let item: TodayCardItem
    let contexts: Set<ActivityContext>
    let suggestedContexts: Set<ActivityContext>
    let suggestionReason: String?

    var id: String { ActivityContextIdentity.key(for: item) }
    var title: String { item.title }

    static func candidates(
        from items: [TodayCardItem],
        contextsByKey: [String: Set<ActivityContext>]
    ) -> [Self] {
        var seen = Set<String>()
        return items.compactMap { item in
            let key = ActivityContextIdentity.key(for: item)
            guard seen.insert(key).inserted else { return nil }
            let contexts = contextsByKey[key] ?? []
            let travel = travelSuggestion(for: item)
            guard contexts.isEmpty || travel != nil else { return nil }
            return .init(
                item: item,
                contexts: contexts,
                suggestedContexts: travel.map { _ in [.travel] } ?? [],
                suggestionReason: travel
            )
        }
    }

    private static func travelSuggestion(for item: TodayCardItem) -> String? {
        switch item {
        case .trip:
            return "This is a reviewed Trip segment saved in Minder."
        case .calendar, .minder:
            guard TodayTravelDuplicateResolver.isDetectedTravel(item) else { return nil }
            return "Minder recognized a flight number in this activity."
        case .importedTask:
            return nil
        }
    }
}

enum TodayContextFilter {
    static func matches(
        _ item: TodayCardItem,
        in resolution: TodayTravelDuplicateResolution,
        selectedSource: String?,
        selectedContext: ActivityContext?,
        contextsByKey: [String: Set<ActivityContext>]
    ) -> Bool {
        let members = resolution.members(for: item)
        let sourceMatches = selectedSource.map { source in
            members.contains { $0.sourceFilterLabel == source }
        } ?? true
        let contextMatches = selectedContext.map { context in
            members.contains { member in
                contextsByKey[ActivityContextIdentity.key(for: member), default: []].contains(context)
            }
        } ?? true
        return sourceMatches && contextMatches
    }
}
