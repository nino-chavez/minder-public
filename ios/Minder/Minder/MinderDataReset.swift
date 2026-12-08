import Foundation
import SwiftData

/// Owns the SwiftData half of a local reset. External notifications, App Group
/// queues, and preferences are deliberately outside this transaction because
/// they cannot be rolled back with SwiftData.
@MainActor
enum MinderDataResetStore {
    enum Result: Equatable {
        case complete
        case pendingSharedItemsRemain
    }

    /// Runs external queue removal only after SwiftData has committed. A queue
    /// failure is reported as a partial, durable reset rather than pretending
    /// the original data remained intact.
    static func reset(
        in context: ModelContext,
        persist: @MainActor (ModelContext) throws -> Void = { try $0.save() },
        clearPendingSharedItems: () throws -> Void
    ) throws -> Result {
        try erasePersistedMinderData(in: context, persist: persist)
        do {
            try clearPendingSharedItems()
            return .complete
        } catch {
            return .pendingSharedItemsRemain
        }
    }

    /// Erases every row of every type in `MinderPersistentSchema.models`. The
    /// target list is the persistent schema's own, so a model added to the
    /// schema cannot be left out of the reset; `MinderDataResetTests` seeds one
    /// row of each type and proves none survives.
    static func erasePersistedMinderData(
        in context: ModelContext,
        persist: @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        do {
            // Read every reset target before deleting anything. A fetch failure
            // therefore cannot create a partial local reset.
            var rows: [any PersistentModel] = []
            for model in MinderPersistentSchema.models {
                rows.append(contentsOf: try fetchAll(model, in: context))
            }

            for row in rows { delete(row, in: context) }

            try persist(context)
        } catch {
            // A failed reset must never leave pending deletes for a later save.
            context.rollback()
            throw error
        }
    }

    private static func fetchAll<Model: PersistentModel>(
        _: Model.Type,
        in context: ModelContext
    ) throws -> [any PersistentModel] {
        try context.fetch(FetchDescriptor<Model>())
    }

    private static func delete<Model: PersistentModel>(_ row: Model, in context: ModelContext) {
        context.delete(row)
    }
}
