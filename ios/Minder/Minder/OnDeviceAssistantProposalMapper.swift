import Foundation

/// Pure mapping from a small transport draft into Minder's normal proposal validator.
enum OnDeviceAssistantProposalMapper {
    static func makeValidatedProposal(
        values: OnDeviceAssistantGeneratedValues,
        input: OnDeviceAssistantLocalInput
    ) throws -> AssistantFixtureProposal {
        let fields = proposedFields(values: values, input: input)
        guard !fields.isEmpty else {
            throw OnDeviceAssistantProposalMappingError.noReviewableValues
        }

        let proposal = AssistantFixtureProposal(
            proposalID: UUID(),
            contractVersion: input.preview.contractVersion,
            requestID: input.preview.requestID,
            target: input.preview.target,
            task: input.preview.task,
            fields: fields,
            overallState: .readyForReview,
            provenance: .onDeviceFoundationModel(inputFingerprint: input.preview.contentFingerprint)
        )
        try AssistantFixtureProposalValidator.validateStructural(proposal, against: input.preview)
        return proposal
    }

    private static func proposedFields(
        values: OnDeviceAssistantGeneratedValues,
        input: OnDeviceAssistantLocalInput
    ) -> [AssistantFixtureProposedField] {
        let evidence = [AssistantEvidenceReference.selectedTextRange(location: 0, length: input.preview.includedContentLength)]
        var fields: [AssistantFixtureProposedField] = []

        if let title = normalized(values.title) {
            fields.append(.init(name: .title, candidateValue: .text(title), evidence: evidence, uncertainty: .known, reason: "Extracted from the selected text in this local request."))
        }
        if let location = normalized(values.location) {
            fields.append(.init(name: .location, candidateValue: .text(location), evidence: evidence, uncertainty: .known, reason: "Extracted from the selected text in this local request."))
        }
        let notes = values.notes.compactMap(normalized)
        if !notes.isEmpty {
            fields.append(.init(name: .notes, candidateValue: .strings(notes), evidence: evidence, uncertainty: .known, reason: "Extracted from the selected text in this local request."))
        }
        return fields
    }

    private nonisolated static func normalized(_ value: String?) -> String? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return normalized.isEmpty ? nil : normalized
    }
}
