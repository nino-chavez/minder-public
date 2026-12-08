import Foundation

/// Binds local fixture review to the record the person selected at preflight.
/// A current record is used only to invalidate that snapshot, never as a
/// replacement target under the existing consent decision.
enum AssistantExactTargetReviewOrchestrator {
    static func makeReview(
        for originalRecord: AssistantExactTargetRecord,
        task: AssistantBoundedTask,
        includedFields: [AssistantProposalFieldName],
        resolveCurrentRecord: () -> AssistantExactTargetRecord?
    ) -> AssistantExactTargetEntryReviewResult {
        switch AssistantExactTargetAdapter.preflight(
            record: originalRecord,
            task: task,
            includedFieldNames: includedFields
        ) {
        case let .unavailable(reason):
            return .unavailable(reason)
        case let .ready(originalPreview):
            switch AssistantExactTargetAdapter.validate(
                originalPreview,
                against: resolveCurrentRecord()
            ) {
            case let .unavailable(reason):
                return .unavailable(reason)
            case .ready:
                return AssistantExactTargetEntryPresentation.makeReview(from: originalPreview)
            }
        }
    }
}
