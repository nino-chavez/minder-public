import SwiftData

enum MinderPersistentSchema {
    /// The one list of persisted model types. `MinderDataResetStore` erases
    /// every type in this list, so adding a model here also adds it to Reset
    /// Minder data without a second edit. The reset used to keep its own copy
    /// of this list and missed the two models added after it was written
    /// (`TravelItineraryPersistenceRecord` on 2026-08-30 and
    /// `ReviewedCalendarOrigin` on 2026-08-31). A model that must survive a
    /// reset needs an explicit, documented exclusion in the reset store; none
    /// exists today.
    static var models: [any PersistentModel.Type] {
        [
            MinderOverlay.self,
            LeaveAlertReceipt.self,
            ActivityAppearance.self,
            MinderActivity.self,
            AssistantReviewedCommandApplication.self,
            AssistantReviewAuditRecord.self,
            PreparationRoutine.self,
            Trip.self,
            TripSegment.self,
            TravelItineraryPersistenceRecord.self,
            TripTravelSourceReference.self,
            TravelUpdateDecisionRecord.self,
            ActivityContextMetadata.self,
            ReviewedCalendarDestination.self,
            ReviewedCalendarOrigin.self,
        ]
    }

    static var current: Schema { Schema(models) }
}

enum MinderModelContainer {
    static var currentSchema: Schema { MinderPersistentSchema.current }

    /// SwiftData performs the additive migration automatically. This factory
    /// deliberately propagates open failures; it never deletes or recreates a
    /// store as a recovery path.
    static func makePersistent(configuration: ModelConfiguration? = nil) throws -> ModelContainer {
        let schema = currentSchema
        let resolvedConfiguration = configuration
            ?? ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        return try ModelContainer(for: schema, configurations: [resolvedConfiguration])
    }
}
