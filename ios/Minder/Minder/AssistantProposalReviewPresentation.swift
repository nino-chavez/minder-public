import Foundation

/// Pure presentation state for the local assistant fixture review surface.
/// It validates the proposal before a SwiftUI view can offer editable values.
struct AssistantProposalReviewPresentation: Equatable {
    enum Availability: Equatable {
        case ready
        case unavailable(message: String)
    }

    struct EditableField: Identifiable, Equatable {
        let name: AssistantProposalFieldName
        var value: String
        let evidenceSummary: String

        var id: AssistantProposalFieldName { name }
    }

    struct UnresolvedField: Identifiable, Equatable {
        let name: AssistantProposalFieldName
        let uncertainty: AssistantFixtureUncertainty
        let reason: String
        let evidenceSummary: String

        var id: AssistantProposalFieldName { name }
    }

    let preview: AssistantLocalRequestPreview
    let targetDescription: String
    let availability: Availability
    let initialFields: [EditableField]
    let unresolvedFields: [UnresolvedField]

    init(preview: AssistantLocalRequestPreview, receipt: AssistantLocalConsentReceipt, proposal: AssistantFixtureProposal) {
        self.preview = preview
        targetDescription = preview.target.assistantReviewDescription

        guard case .consented = receipt else {
            availability = .unavailable(message: "This local suggestion was declined or cancelled, so there is nothing to review.")
            initialFields = []
            unresolvedFields = []
            return
        }
        guard Self.previewMatchesReceipt(preview, receipt: receipt) else {
            availability = .unavailable(message: "Minder could not confirm the local preflight boundary. It cannot be reviewed or saved.")
            initialFields = []
            unresolvedFields = []
            return
        }

        do {
            try AssistantFixtureProposalValidator.validate(proposal, against: receipt)
            let fields = proposal.fields.compactMap(Self.editableField(from:))
            let unresolved = proposal.fields.compactMap(Self.unresolvedField(from:))
            guard !fields.isEmpty else {
                availability = .unavailable(message: "This local suggestion does not include an editable value.")
                initialFields = []
                unresolvedFields = []
                return
            }
            availability = .ready
            initialFields = fields
            unresolvedFields = unresolved
        } catch let error as AssistantFixtureProposalValidationError {
            availability = .unavailable(message: Self.message(for: error))
            initialFields = []
            unresolvedFields = []
        } catch {
            availability = .unavailable(message: "Minder could not validate this local suggestion.")
            initialFields = []
            unresolvedFields = []
        }
    }

    private static func previewMatchesReceipt(_ preview: AssistantLocalRequestPreview, receipt: AssistantLocalConsentReceipt) -> Bool {
        guard case let .consented(target, boundary, _) = receipt else { return false }
        return preview.target == target
            && preview.requestID == boundary.requestID
            && preview.contractVersion == boundary.contractVersion
            && preview.task == boundary.task
            && preview.includedFieldNames == boundary.includedFieldNames
            && preview.manifestIdentifier == boundary.manifestIdentifier
            && preview.manifestVersion == boundary.manifestVersion
            && preview.manifestSchemaFingerprint == boundary.manifestSchemaFingerprint
            && preview.contentFingerprint == boundary.contentFingerprint
            && preview.selectedTextDigest == boundary.selectedTextDigest
            && preview.includedContentLength == boundary.includedContentLength
    }

    private nonisolated static func editableField(from field: AssistantFixtureProposedField) -> EditableField? {
        guard field.uncertainty == .known, let candidateValue = field.candidateValue else { return nil }
        return EditableField(
            name: field.name,
            value: displayValue(for: candidateValue),
            evidenceSummary: evidenceSummary(for: field.evidence)
        )
    }

    private nonisolated static func unresolvedField(from field: AssistantFixtureProposedField) -> UnresolvedField? {
        switch field.uncertainty {
        case .ambiguous, .missing:
            UnresolvedField(
                name: field.name,
                uncertainty: field.uncertainty,
                reason: field.reason,
                evidenceSummary: evidenceSummary(for: field.evidence)
            )
        case .known, .unsupported:
            nil
        }
    }

    private nonisolated static func displayValue(for value: AssistantFixtureCandidateValue) -> String {
        switch value {
        case let .text(text): text
        case let .strings(values): values.joined(separator: "\n")
        case let .date(date): date.formatted(date: .abbreviated, time: .shortened)
        case let .boolean(value): value ? "Yes" : "No"
        }
    }

    private nonisolated static func evidenceSummary(for evidence: [AssistantEvidenceReference]) -> String {
        evidence.map { reference in
            switch reference {
            case let .selectedTextRange(location, length): "Selected text characters \(location + 1)–\(location + length)"
            case let .localField(name): "Selected \(name.label.lowercased()) field"
            case let .localExtraction(name): "Local extraction of \(name.label.lowercased())"
            }
        }.joined(separator: ", ")
    }

}

extension AssistantExactTargetIdentity {
    var assistantReviewDescription: String {
        switch self {
        case let .intakeEnvelope(id): "Selected intake item\nID \(id.uuidString)"
        case let .uncommittedDraft(id): "Uncommitted draft\nID \(id.uuidString)"
        case let .importedActivity(identity):
            "Imported calendar occurrence\nCalendar \(identity.calendarIdentifier)\nEvent \(identity.sourceEventIdentifier)\nOriginal occurrence \(identity.occurrenceStart.formatted(date: .abbreviated, time: .shortened))"
        case let .minderActivity(id): "Minder activity\nID \(id.uuidString)"
        case let .tripSegment(id): "Reviewed trip segment\nID \(id.uuidString)"
        }
    }
}

private extension AssistantProposalReviewPresentation {
    private static func message(for error: AssistantFixtureProposalValidationError) -> String {
        switch error {
        case let .proposalNotReviewEligible(state):
            "This local suggestion is \(state.label.lowercased()) and cannot be reviewed or saved."
        case .receiptWasNotConsented:
            "This local suggestion was declined or cancelled, so there is nothing to review."
        default:
            "Minder could not validate this local suggestion. It cannot be reviewed or saved."
        }
    }
}

extension AssistantProposalFieldName {
    nonisolated var label: String {
        switch self {
        case .title: "Title"
        case .start: "Start"
        case .end: "End"
        case .allDay: "All-day"
        case .location: "Location"
        case .people: "People"
        case .notes: "Notes"
        case .packing: "Packing"
        case .reminders: "Reminders"
        case .tasks: "Tasks"
        }
    }
}

extension AssistantFixtureProposalState {
    nonisolated var label: String { rawValue }
}

extension AssistantFixtureUncertainty {
    var label: String {
        switch self {
        case .known: "Known"
        case .ambiguous: "Ambiguous"
        case .missing: "Missing"
        case .unsupported: "Unsupported"
        }
    }
}
