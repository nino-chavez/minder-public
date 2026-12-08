import Foundation

/// Values that are safe to carry from the reviewed local form into a Minder draft.
/// Dates and booleans deliberately have no case: their display text is not input.
enum AssistantReviewedValue: Equatable {
    case text(String)
    case strings([String])
}

/// The one typed, reviewed instruction that can create a local Minder activity.
struct AssistantReviewedCommand: Equatable {
    let contractVersion: String
    let requestID: UUID
    let proposalID: UUID
    let target: AssistantExactTargetIdentity
    let task: AssistantBoundedTask
    let includedFieldNames: [AssistantProposalFieldName]
    let values: [AssistantProposalFieldName: AssistantReviewedValue]
    let reviewedAt: Date

    init(
        preview: AssistantLocalRequestPreview,
        receipt: AssistantLocalConsentReceipt,
        proposal: AssistantFixtureProposal,
        editedFields: [AssistantProposalReviewPresentation.EditableField],
        reviewedAt: Date = .now
    ) throws {
        try AssistantFixtureProposalValidator.validate(proposal, against: receipt)
        guard preview.target == proposal.target,
              preview.requestID == proposal.requestID,
              preview.contractVersion == proposal.contractVersion,
              preview.task == proposal.task else {
            throw AssistantReviewedCommandError.preflightMismatch
        }

        let knownFields: [AssistantProposalFieldName: AssistantFixtureCandidateValue] = Dictionary(uniqueKeysWithValues: proposal.fields.compactMap { field -> (AssistantProposalFieldName, AssistantFixtureCandidateValue)? in
            guard field.uncertainty == .known, let candidate = field.candidateValue else { return nil }
            return (field.name, candidate)
        })
        var reviewedValues: [AssistantProposalFieldName: AssistantReviewedValue] = [:]
        for field in editedFields {
            guard let candidate = knownFields[field.name] else {
                throw AssistantReviewedCommandError.fieldIsNotReviewable(field.name)
            }
            switch candidate {
            case .text:
                reviewedValues[field.name] = .text(field.value)
            case .strings:
                reviewedValues[field.name] = .strings(
                    field.value
                        .split(whereSeparator: \.isNewline)
                        .map(String.init)
                        .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                )
            case .date, .boolean:
                throw AssistantReviewedCommandError.unsupportedEditableType(field.name)
            }
        }

        // A reviewed proposal may create a separate Minder-local activity for
        // any exact source target. It never writes that selected source.
        guard case let .text(title)? = reviewedValues[.title],
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AssistantReviewedCommandError.missingTitle
        }

        contractVersion = preview.contractVersion
        requestID = preview.requestID
        proposalID = proposal.proposalID
        target = preview.target
        task = preview.task
        includedFieldNames = preview.includedFieldNames
        values = reviewedValues
        self.reviewedAt = reviewedAt
    }

    func activityDraft() throws -> MinderActivityDraft {
        guard case let .text(title)? = values[.title] else {
            throw AssistantReviewedCommandError.missingTitle
        }
        var draft = MinderActivityDraft.new()
        draft.scheduleKind = .unscheduled
        draft.start = nil
        draft.end = nil
        draft.title = title
        if case let .text(location)? = values[.location] {
            draft.locationName = location
        }
        if case let .strings(people)? = values[.people] {
            draft.people = people
        }
        if case let .strings(notes)? = values[.notes] {
            draft.notes = notes
        }
        if case let .strings(packing)? = values[.packing] {
            draft.packingItems = packing
        }
        if case let .strings(reminders)? = values[.reminders] {
            draft.reminders = reminders
        }
        if case let .strings(tasks)? = values[.tasks] {
            draft.tasks = tasks
        }
        try MinderActivityStore.validate(draft)
        return draft
    }

    var appliedFieldNames: [AssistantProposalFieldName] {
        values.compactMap { name, value in
            switch value {
            case let .text(value) where !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty:
                name
            case let .strings(values) where !values.isEmpty:
                name
            default:
                nil
            }
        }
        .sorted { $0.rawValue < $1.rawValue }
    }
}

enum AssistantReviewedCommandError: Error, Equatable {
    case preflightMismatch
    case fieldIsNotReviewable(AssistantProposalFieldName)
    case unsupportedEditableType(AssistantProposalFieldName)
    case unsupportedTarget(AssistantExactTargetIdentity)
    case missingTitle
}
