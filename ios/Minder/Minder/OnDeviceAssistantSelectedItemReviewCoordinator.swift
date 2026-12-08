import Foundation

/// One explicit, local attempt to turn a selected exact record into a review
/// value. It has no UI, storage, retry, or save authority.
enum OnDeviceAssistantSelectedItemReviewCoordinator {
    enum Result {
        case reviewReady(AssistantExactTargetEntryReview)
        case unavailable(AssistantExactTargetUnavailableReason)
        /// The caller did not supply affirmative consent for this exact local boundary.
        case consentUnavailable
        /// The one local attempt did not produce a reviewable proposal.
        case manualFallback(OnDeviceAssistantManualFallbackReason)
    }

    static func prepareReview(
        for record: AssistantExactTargetRecord,
        requestID: UUID,
        task: AssistantBoundedTask = .analyzeSelectedItem,
        includedFields: [AssistantProposalFieldName],
        manifest: OnDeviceAssistantTaskManifest,
        consentReceipt: AssistantLocalConsentReceipt,
        generator: any OnDeviceAssistantSelectedItemGenerating,
        resolveCurrentRecord: () -> AssistantExactTargetRecord?
    ) async -> Result {
        let selectedInput: OnDeviceAssistantSelectedItemInput
        switch AssistantExactTargetAdapter.makeOnDeviceSelectedItemInput(
            record: record,
            requestID: requestID,
            task: task,
            includedFieldNames: includedFields,
            manifest: manifest
        ) {
        case let .failure(reason): return .unavailable(reason)
        case let .success(input): selectedInput = input
        }

        guard consentReceipt.matches(selectedInput.localPreview) else {
            return .consentUnavailable
        }
        switch AssistantExactTargetAdapter.validate(selectedInput.exactPreview, against: resolveCurrentRecord()) {
        case let .unavailable(reason): return .unavailable(reason)
        case .ready: break
        }

        switch await OnDeviceAssistantSelectedItemAdapter.analyze(
            input: selectedInput,
            generator: generator
        ) {
        case let .manualFallback(reason):
            return .manualFallback(reason)
        case let .proposal(proposal):
            switch AssistantExactTargetAdapter.validate(
                proposal.exactPreview,
                against: resolveCurrentRecord()
            ) {
            case let .unavailable(reason): return .unavailable(reason)
            case .ready: break
            }
            let presentation = AssistantProposalReviewPresentation(
                preview: selectedInput.localPreview,
                receipt: consentReceipt,
                proposal: proposal.fixtureProposal
            )
            guard presentation.availability == .ready else { return .manualFallback(.invalidOutput) }
            return .reviewReady(.init(
                exactPreview: proposal.exactPreview,
                localPreview: selectedInput.localPreview,
                receipt: consentReceipt,
                proposal: proposal.fixtureProposal,
                reviewPresentation: presentation
            ))
        }
    }

}

private extension AssistantLocalConsentReceipt {
    func matches(_ preview: AssistantLocalRequestPreview) -> Bool {
        guard case let .consented(target, boundary, _) = self else { return false }
        return target == preview.target
            && boundary.requestID == preview.requestID
            && boundary.contractVersion == preview.contractVersion
            && boundary.task == preview.task
            && boundary.includedFieldNames == preview.includedFieldNames
            && boundary.manifestIdentifier == preview.manifestIdentifier
            && boundary.manifestVersion == preview.manifestVersion
            && boundary.manifestSchemaFingerprint == preview.manifestSchemaFingerprint
            && boundary.contentFingerprint == preview.contentFingerprint
            && boundary.selectedTextDigest == preview.selectedTextDigest
            && boundary.includedContentLength == preview.includedContentLength
    }
}
