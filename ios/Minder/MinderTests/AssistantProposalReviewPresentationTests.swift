import Foundation
import Testing
@testable import Minder

struct AssistantProposalReviewPresentationTests {
    @Test func initialFixtureContainsOnlyProposalInputsBeforeContinue() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let labels = Mirror(reflecting: fixture).children.compactMap(\.label).sorted()

        #expect(labels == ["id", "initialPreview", "proposal"])
        #expect(fixture.initialPreview.target.assistantReviewDescription.contains("Uncommitted draft"))
    }

    @Test func eligibleFixtureExposesOnlyValidatedEditableFieldsAndExactTarget() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.makePreview(includedFieldNames: fixture.initialPreview.includedFieldNames)
        let presentation = AssistantProposalReviewPresentation(
            preview: preview,
            receipt: fixture.makeConsentedReceipt(for: preview),
            proposal: fixture.proposal
        )

        #expect(presentation.availability == .ready)
        #expect(presentation.initialFields.map(\.name) == [.title, .start, .location, .notes])
        #expect(presentation.initialFields.first?.value == "Synthetic school pickup")
        #expect(presentation.targetDescription.contains("Uncommitted draft"))
        #expect(presentation.targetDescription.contains("D6A7D5E7-6D52-4C54-A9D1-139455C6C4A9"))
    }

    @Test func unresolvedFixtureKeepsKnownValuesEditableAndPreservesUnresolvedDetails() {
        let fixture = AssistantProposalReviewFixture.syntheticUnresolved
        let preview = fixture.makePreview(includedFieldNames: fixture.initialPreview.includedFieldNames)
        let presentation = AssistantProposalReviewPresentation(
            preview: preview,
            receipt: fixture.makeConsentedReceipt(for: preview),
            proposal: fixture.proposal
        )

        #expect(presentation.availability == .ready)
        #expect(presentation.initialFields.map(\.name) == [.title, .notes])
        #expect(presentation.unresolvedFields.map(\.name) == [.start, .location])
        #expect(presentation.unresolvedFields[0].uncertainty == .ambiguous)
        #expect(presentation.unresolvedFields[0].reason.contains("Two possible local times"))
        #expect(presentation.unresolvedFields[0].evidenceSummary == "Selected text characters 26–37")
        #expect(presentation.unresolvedFields[1].uncertainty == .missing)
        #expect(presentation.unresolvedFields[1].reason.contains("No local location"))
        #expect(presentation.unresolvedFields[1].evidenceSummary.isEmpty)
    }

    @Test func unsupportedOrMismatchedProposalIsUnavailableAndHasNoEditableFields() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.makePreview(includedFieldNames: fixture.initialPreview.includedFieldNames)
        let unsupported = AssistantFixtureProposal(
            proposalID: fixture.proposal.proposalID,
            contractVersion: fixture.proposal.contractVersion,
            requestID: fixture.proposal.requestID,
            target: fixture.proposal.target,
            task: fixture.proposal.task,
            fields: [],
            overallState: .unsupported,
            provenance: fixture.proposal.provenance
        )
        let presentation = AssistantProposalReviewPresentation(
            preview: preview,
            receipt: fixture.makeConsentedReceipt(for: preview),
            proposal: unsupported
        )

        #expect(presentation.initialFields.isEmpty)
        #expect(presentation.availability == .unavailable(message: "This local suggestion is unsupported and cannot be reviewed or saved."))
    }

    @Test func declinedReceiptCannotExposeAReviewableSuggestion() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.makePreview(includedFieldNames: fixture.initialPreview.includedFieldNames)
        let declined = AssistantLocalConsentReceipt(
            receiptID: UUID(),
            preview: preview,
            decision: .declined,
            decidedAt: .now
        )
        let presentation = AssistantProposalReviewPresentation(
            preview: preview,
            receipt: declined,
            proposal: fixture.proposal
        )

        #expect(presentation.initialFields.isEmpty)
        #expect(presentation.availability == .unavailable(message: "This local suggestion was declined or cancelled, so there is nothing to review."))
    }

    @Test func mismatchedPreflightCannotExposeAReviewableSuggestion() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.makePreview(includedFieldNames: fixture.initialPreview.includedFieldNames)
        let mismatchedPreview = AssistantLocalRequestPreview(
            requestID: UUID(),
            target: preview.target,
            task: preview.task,
            includedFieldNames: preview.includedFieldNames,
            contentFingerprint: preview.contentFingerprint,
            includedContentLength: preview.includedContentLength
        )
        let presentation = AssistantProposalReviewPresentation(
            preview: mismatchedPreview,
            receipt: fixture.makeConsentedReceipt(for: preview),
            proposal: fixture.proposal
        )

        #expect(presentation.initialFields.isEmpty)
        #expect(presentation.availability == .unavailable(message: "Minder could not confirm the local preflight boundary. It cannot be reviewed or saved."))
    }

    @Test func removingADisclosedFieldCreatesAStaleProposalThatCannotBeReviewed() {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.makePreview(includedFieldNames: [.title, .start, .notes])
        let presentation = AssistantProposalReviewPresentation(
            preview: preview,
            receipt: fixture.makeConsentedReceipt(for: preview),
            proposal: fixture.proposal
        )

        #expect(preview.requestID != fixture.initialPreview.requestID)
        #expect(presentation.initialFields.isEmpty)
        #expect(presentation.availability == .unavailable(message: "Minder could not validate this local suggestion. It cannot be reviewed or saved."))
    }
}
