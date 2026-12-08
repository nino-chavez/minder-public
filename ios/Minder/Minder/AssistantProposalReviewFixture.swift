import Foundation

/// Synthetic, deterministic input for exercising the review-only local surface.
/// It is available only from Minder's synthetic pilot day.
struct AssistantProposalReviewFixture: Identifiable {
    let id: UUID
    let initialPreview: AssistantLocalRequestPreview
    let proposal: AssistantFixtureProposal

    static let synthetic = makeSynthetic()
    static let syntheticUnresolved = makeSyntheticUnresolved()

    /// A changed disclosure list represents a new local request boundary.
    /// The fixture proposal remains tied to `initialPreview` and therefore cannot review it.
    func makePreview(includedFieldNames: [AssistantProposalFieldName]) -> AssistantLocalRequestPreview {
        AssistantLocalRequestPreview(
            requestID: includedFieldNames == initialPreview.includedFieldNames ? initialPreview.requestID : UUID(),
            contractVersion: initialPreview.contractVersion,
            target: initialPreview.target,
            task: initialPreview.task,
            includedFieldNames: includedFieldNames,
            contentFingerprint: initialPreview.contentFingerprint,
            includedContentLength: initialPreview.includedContentLength
        )
    }

    /// This is ephemeral fixture state only; the app does not retain the receipt.
    func makeConsentedReceipt(for preview: AssistantLocalRequestPreview, decidedAt: Date = .now) -> AssistantLocalConsentReceipt {
        AssistantLocalConsentReceipt(receiptID: UUID(), preview: preview, decision: .consented, decidedAt: decidedAt)
    }

    private static func makeSynthetic() -> AssistantProposalReviewFixture {
        let target = AssistantExactTargetIdentity.uncommittedDraft(UUID(uuidString: "D6A7D5E7-6D52-4C54-A9D1-139455C6C4A9")!)
        let requestID = UUID(uuidString: "0E8E526A-BAC9-4D64-A7B9-97A86A6A6938")!
        let preview = AssistantLocalRequestPreview(
            requestID: requestID,
            target: target,
            task: .extractTimeAndLocation,
            includedFieldNames: [.title, .start, .location, .notes],
            contentFingerprint: .init(value: "synthetic-local-fixture-fingerprint"),
            includedContentLength: 96
        )
        let proposal = AssistantFixtureProposal(
            proposalID: UUID(uuidString: "91371A16-BD5D-46A2-A8E4-3785991DB19F")!,
            contractVersion: AssistantProposalContract.version,
            requestID: requestID,
            target: target,
            task: .extractTimeAndLocation,
            fields: [
                .init(name: .title, candidateValue: .text("Synthetic school pickup"), evidence: [.selectedTextRange(location: 0, length: 24)], uncertainty: .known, reason: "A local title was found in the selected fixture."),
                .init(name: .start, candidateValue: .date(Date(timeIntervalSince1970: 1_800_007_200)), evidence: [.selectedTextRange(location: 25, length: 12)], uncertainty: .known, reason: "One local time was found in the selected fixture."),
                .init(name: .location, candidateValue: .text("Synthetic north entrance"), evidence: [.localExtraction(.location)], uncertainty: .known, reason: "A local extraction identified the fixture location."),
                .init(name: .notes, candidateValue: .strings(["Bring the blue folder"]), evidence: [.selectedTextRange(location: 38, length: 22)], uncertainty: .known, reason: "The selected fixture includes one local note.")
            ],
            overallState: .readyForReview,
            provenance: .localDeterministic(inputFingerprint: preview.contentFingerprint)
        )
        return AssistantProposalReviewFixture(id: requestID, initialPreview: preview, proposal: proposal)
    }

    private static func makeSyntheticUnresolved() -> AssistantProposalReviewFixture {
        let target = AssistantExactTargetIdentity.uncommittedDraft(UUID(uuidString: "0A76C1BB-D17A-40A9-92D2-4229191A7B57")!)
        let requestID = UUID(uuidString: "B9D080AE-1BCA-49BD-994C-A9B2A8942EB0")!
        let preview = AssistantLocalRequestPreview(
            requestID: requestID,
            target: target,
            task: .extractTimeAndLocation,
            includedFieldNames: [.title, .start, .location, .notes],
            contentFingerprint: .init(value: "synthetic-unresolved-fixture-fingerprint"),
            includedContentLength: 96
        )
        let proposal = AssistantFixtureProposal(
            proposalID: UUID(uuidString: "5ADAF05A-5384-4D2D-94FC-A84F0B06BB67")!,
            contractVersion: AssistantProposalContract.version,
            requestID: requestID,
            target: target,
            task: .extractTimeAndLocation,
            fields: [
                .init(name: .title, candidateValue: .text("Synthetic school pickup"), evidence: [.selectedTextRange(location: 0, length: 24)], uncertainty: .known, reason: "A local title was found in the selected fixture."),
                .init(name: .start, candidateValue: nil, evidence: [.selectedTextRange(location: 25, length: 12)], uncertainty: .ambiguous, reason: "Two possible local times were found. Choose the correct time before any later save path."),
                .init(name: .location, candidateValue: nil, evidence: [], uncertainty: .missing, reason: "No local location was found. Add one manually only if it is correct."),
                .init(name: .notes, candidateValue: .strings(["Bring the blue folder"]), evidence: [.selectedTextRange(location: 38, length: 22)], uncertainty: .known, reason: "The selected fixture includes one local note.")
            ],
            overallState: .readyForReview,
            provenance: .localDeterministic(inputFingerprint: preview.contentFingerprint)
        )
        return AssistantProposalReviewFixture(id: requestID, initialPreview: preview, proposal: proposal)
    }
}
