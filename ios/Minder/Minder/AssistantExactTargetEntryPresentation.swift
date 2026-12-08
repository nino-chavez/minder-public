import Foundation

/// Local-only presentation data for the exact-record assistant entry point.
/// It bridges the exact-target boundary to the existing deterministic fixture
/// validator without retaining raw selected content in the fixture proposal.
struct AssistantExactTargetEntryPresentation {
    let record: AssistantExactTargetRecord
    let task: AssistantBoundedTask
    let initialIncludedFields: [AssistantProposalFieldName]

    init(
        record: AssistantExactTargetRecord,
        task: AssistantBoundedTask = .analyzeSelectedItem
    ) {
        self.record = record
        self.task = task
        initialIncludedFields = Self.defaultIncludedFields(for: record)
    }

    var targetDescription: String {
        switch record {
        case let .importedOccurrence(activity):
            "Imported calendar occurrence\nCalendar \(activity.id.calendarIdentifier)\nEvent \(activity.id.sourceEventIdentifier)\nOriginal occurrence \(activity.id.occurrenceStart.formatted(date: .abbreviated, time: .shortened))"
        case let .minderActivity(activity):
            "Minder activity\nID \(activity.id.uuidString)"
        case let .tripSegment(segment):
            "Reviewed trip segment\nID \(segment.id.uuidString)"
        case let .uncommittedDraft(draft):
            "Uncommitted draft\nID \(draft.id.uuidString)"
        }
    }

    var targetKindDescription: String {
        switch record {
        case .importedOccurrence: "Imported calendar occurrence"
        case .minderActivity: "Minder activity"
        case .tripSegment: "Reviewed trip segment"
        case .uncommittedDraft: "Uncommitted draft"
        }
    }

    static func defaultIncludedFields(for record: AssistantExactTargetRecord) -> [AssistantProposalFieldName] {
        switch record {
        case .importedOccurrence, .minderActivity:
            [.title, .start, .end, .location, .notes]
        case .tripSegment:
            [.title, .start, .end]
        case .uncommittedDraft(let draft):
            AssistantProposalFieldName.allCases.filter { draft.availableFields.contains($0) }
        }
    }

    static func makeReview(
        for record: AssistantExactTargetRecord,
        task: AssistantBoundedTask,
        includedFields: [AssistantProposalFieldName],
        requestID: UUID = UUID()
    ) -> AssistantExactTargetEntryReviewResult {
        switch AssistantExactTargetAdapter.preflight(
            record: record,
            requestID: requestID,
            task: task,
            includedFieldNames: includedFields
        ) {
        case let .unavailable(reason):
            return .unavailable(reason)
        case let .ready(exactPreview):
            return makeReview(from: exactPreview)
        }
    }

    /// Creates a fixture review from a preview that has already been validated
    /// against the current exact record. Callers must not replace this preview
    /// with a current record: doing so would silently widen old consent.
    static func makeReview(
        from exactPreview: AssistantExactTargetRequestPreview
    ) -> AssistantExactTargetEntryReviewResult {
        let localPreview = AssistantLocalRequestPreview(
            requestID: exactPreview.requestID,
            target: exactPreview.target,
            task: exactPreview.task,
            includedFieldNames: exactPreview.includedFieldNames,
            contentFingerprint: exactPreview.contentFingerprint,
            includedContentLength: exactPreview.includedContentLength
        )
        let receipt = AssistantLocalConsentReceipt(
            receiptID: UUID(),
            preview: localPreview,
            decision: .consented,
            decidedAt: .now
        )
        let proposal = localFixtureProposal(for: localPreview)
        let reviewPresentation = AssistantProposalReviewPresentation(
            preview: localPreview,
            receipt: receipt,
            proposal: proposal
        )
        guard reviewPresentation.availability == .ready else {
            return .unavailable(.unresolved)
        }
        return .review(
            .init(
                exactPreview: exactPreview,
                localPreview: localPreview,
                receipt: receipt,
                proposal: proposal,
                reviewPresentation: reviewPresentation
            )
        )
    }

    private static func localFixtureProposal(for preview: AssistantLocalRequestPreview) -> AssistantFixtureProposal {
        let fields = preview.includedFieldNames.map { field in
            if field == .title {
                AssistantFixtureProposedField(
                    name: field,
                    candidateValue: .text("Local fixture proposal"),
                    evidence: [.localField(field)],
                    uncertainty: .known,
                    reason: "This is a deterministic local fixture result, not a fact taken from the selected record."
                )
            } else {
                AssistantFixtureProposedField(
                    name: field,
                    candidateValue: nil,
                    evidence: [],
                    uncertainty: .missing,
                    reason: "This local fixture does not fill \(field.label.lowercased())."
                )
            }
        }
        return AssistantFixtureProposal(
            proposalID: UUID(),
            contractVersion: AssistantProposalContract.version,
            requestID: preview.requestID,
            target: preview.target,
            task: preview.task,
            fields: fields,
            overallState: .readyForReview,
            provenance: .localDeterministic(inputFingerprint: preview.contentFingerprint)
        )
    }
}

enum AssistantExactTargetEntryReviewResult {
    case review(AssistantExactTargetEntryReview)
    case unavailable(AssistantExactTargetUnavailableReason)
}

struct AssistantExactTargetEntryReview {
    let exactPreview: AssistantExactTargetRequestPreview
    let localPreview: AssistantLocalRequestPreview
    let receipt: AssistantLocalConsentReceipt
    let proposal: AssistantFixtureProposal
    let reviewPresentation: AssistantProposalReviewPresentation
}
