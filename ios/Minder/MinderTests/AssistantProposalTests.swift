import Foundation
import Testing
@testable import Minder

struct AssistantProposalTests {
    private let requestID = UUID(uuidString: "D781CBE2-3C68-4B96-9FB7-1E16D70DCFF3")!
    private let receiptID = UUID(uuidString: "C02B5A22-46EC-4BD8-BFCB-A0DAB019F6D8")!
    private let draftID = UUID(uuidString: "A1208E73-37D9-4C3F-BF48-2ABCA7A0B4D9")!
    private let activityID = UUID(uuidString: "E45C0C81-8EAF-4B13-9E8B-1760510BD35F")!
    private let envelopeID = UUID(uuidString: "53647E58-9314-464A-8F49-99929B8DC4A8")!
    private let decidedAt = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func importedAndIntakeIdentitiesRoundTripWithoutTitleMatching() throws {
        let imported = ActivityIdentity(calendarIdentifier: "calendar-family", sourceEventIdentifier: "event-42", occurrenceStart: Date(timeIntervalSince1970: 1_799_000_000))
        let preview = makePreview(target: .importedActivity(imported))

        #expect(preview.target == .importedActivity(imported))
        #expect(preview.target != .minderActivity(activityID))
        #expect(try JSONDecoder().decode(AssistantLocalRequestPreview.self, from: JSONEncoder().encode(preview)) == preview)
        let envelopeTarget = AssistantExactTargetIdentity.intakeEnvelope(envelopeID)
        #expect(try JSONDecoder().decode(AssistantExactTargetIdentity.self, from: JSONEncoder().encode(envelopeTarget)) == envelopeTarget)
    }

    @Test func consentedMatchingReceiptAcceptsValidFixture() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target), against: makeReceipt(preview: preview, decision: .consented))
    }

    @Test func declinedAndCancelledReceiptsDiscardDisclosedBoundaryOnCodableRoundTrip() throws {
        let preview = makePreview(target: .intakeEnvelope(envelopeID))
        for decision in [AssistantConsentDecision.declined, .cancelled] {
            let decoded = try JSONDecoder().decode(AssistantLocalConsentReceipt.self, from: JSONEncoder().encode(makeReceipt(preview: preview, decision: decision)))
            #expect(decoded.decision == decision)
            #expect(decoded.target == .intakeEnvelope(envelopeID))
            let encoded = String(decoding: try JSONEncoder().encode(decoded), as: UTF8.self)
            #expect(!encoded.contains("receiptID"))
            #expect(!encoded.contains("requestID"))
            #expect(!encoded.contains("contractVersion"))
            #expect(!encoded.contains("task"))
            #expect(!encoded.contains("includedFieldNames"))
            #expect(!encoded.contains("contentFingerprint"))
            #expect(throws: AssistantFixtureProposalValidationError.receiptWasNotConsented) {
                try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target), against: decoded)
            }
        }
    }

    @Test func mismatchedRequestTargetTaskFingerprintAndProvenanceAreRejected() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        let receipt = makeReceipt(preview: preview, decision: .consented)
        let unrelatedPreview = AssistantLocalRequestPreview(requestID: UUID(uuidString: "8C73D573-2AA1-4F9A-84DE-11E4D48776E1")!, target: .minderActivity(activityID), task: .organizeNotes, includedFieldNames: [.notes], contentFingerprint: .init(value: "opaque-fingerprint-b"), includedContentLength: 100)

        #expect(throws: AssistantFixtureProposalValidationError.requestMismatch) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target), against: makeReceipt(preview: unrelatedPreview, decision: .consented)) }
        #expect(throws: AssistantFixtureProposalValidationError.targetMismatch) { try AssistantFixtureProposalValidator.validate(makeProposal(target: .minderActivity(activityID)), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.taskMismatch) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, task: .organizeNotes), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.fingerprintMismatch) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, fingerprint: .init(value: "different")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.provenanceMustBeLocalDeterministic) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, provenance: .unsupported), against: receipt) }
    }

    @Test func proposedFieldsMustStayInsideConsentedBoundary() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        let proposal = makeProposal(target: preview.target, field: .init(name: .notes, candidateValue: .strings(["Bring water"]), evidence: [.localField(.notes)], uncertainty: .known, reason: "A local note was found."))
        #expect(throws: AssistantFixtureProposalValidationError.fieldOutsideConsentedBoundary(.notes)) {
            try AssistantFixtureProposalValidator.validate(proposal, against: makeReceipt(preview: preview, decision: .consented))
        }
    }

    @Test func unresolvedOrUnsupportedOutputCannotBecomeAUsableCandidate() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        let receipt = makeReceipt(preview: preview, decision: .consented)
        for uncertainty in [AssistantFixtureUncertainty.missing, .ambiguous] {
            let proposal = makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.selectedTextRange(location: 0, length: 10)], uncertainty: uncertainty, reason: "The local fixture is unresolved."))
            #expect(throws: AssistantFixtureProposalValidationError.unresolvedFieldHasCandidate(.title)) { try AssistantFixtureProposalValidator.validate(proposal, against: receipt) }
        }
        #expect(throws: AssistantFixtureProposalValidationError.unsupportedField(.title)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: nil, evidence: [], uncertainty: .unsupported, reason: "This field is unsupported.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.proposalNotReviewEligible(.unsupported)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, state: .unsupported), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.proposalNotReviewEligible(.failed)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, state: .failed), against: receipt) }
    }

    @Test func knownCandidatesNeedEvidenceCorrectTypesAndBoundedEvidenceRanges() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        let receipt = makeReceipt(preview: preview, decision: .consented)
        #expect(throws: AssistantFixtureProposalValidationError.evidenceRequired(.title)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.incompatibleCandidateType(.title)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .date(decidedAt), evidence: [.localField(.title)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.invalidSelectedTextRange(location: -1, length: 4)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.selectedTextRange(location: -1, length: 4)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.invalidSelectedTextRange(location: 0, length: 0)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.selectedTextRange(location: 0, length: 0)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.selectedTextRangeOutsideDisclosedLength(location: 98, length: 3)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.selectedTextRange(location: 98, length: 3)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.evidenceOutsideConsentedBoundary(.notes)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.localField(.notes)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
        #expect(throws: AssistantFixtureProposalValidationError.evidenceOutsideConsentedBoundary(.notes)) { try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, field: .init(name: .title, candidateValue: .text("School pickup"), evidence: [.localExtraction(.notes)], uncertainty: .known, reason: "A local title was found.")), against: receipt) }
    }

    @Test func fieldsNeedANonemptyLocalReason() throws {
        let preview = makePreview(target: .uncommittedDraft(draftID))
        let proposal = makeProposal(
            target: preview.target,
            field: .init(
                name: .title,
                candidateValue: .text("School pickup"),
                evidence: [.localField(.title)],
                uncertainty: .known,
                reason: "   "
            )
        )

        #expect(throws: AssistantFixtureProposalValidationError.missingReason(.title)) {
            try AssistantFixtureProposalValidator.validate(proposal, against: makeReceipt(preview: preview, decision: .consented))
        }
    }

    @Test func allSupportedFieldTypesValidate() throws {
        let preview = AssistantLocalRequestPreview(requestID: requestID, target: .uncommittedDraft(draftID), task: .analyzeSelectedItem, includedFieldNames: AssistantProposalFieldName.allCases, contentFingerprint: .init(value: "opaque-fingerprint-a"), includedContentLength: 100)
        let fields: [AssistantFixtureProposedField] = [
            .init(name: .title, candidateValue: .text("School pickup"), evidence: [.localField(.title)], uncertainty: .known, reason: "A local title was found."), .init(name: .start, candidateValue: .date(decidedAt), evidence: [.localField(.start)], uncertainty: .known, reason: "A local start was found."), .init(name: .end, candidateValue: .date(decidedAt), evidence: [.localField(.end)], uncertainty: .known, reason: "A local end was found."), .init(name: .allDay, candidateValue: .boolean(false), evidence: [.localField(.allDay)], uncertainty: .known, reason: "A local all-day value was found."), .init(name: .location, candidateValue: .text("North Field"), evidence: [.localField(.location)], uncertainty: .known, reason: "A local location was found."), .init(name: .people, candidateValue: .strings(["Maya"]), evidence: [.localField(.people)], uncertainty: .known, reason: "A local person was found."), .init(name: .notes, candidateValue: .strings(["Bring water"]), evidence: [.localField(.notes)], uncertainty: .known, reason: "A local note was found."), .init(name: .packing, candidateValue: .strings(["Shoes"]), evidence: [.localField(.packing)], uncertainty: .known, reason: "A local packing item was found."), .init(name: .reminders, candidateValue: .strings(["Leave early"]), evidence: [.localField(.reminders)], uncertainty: .known, reason: "A local reminder was found."), .init(name: .tasks, candidateValue: .strings(["Pack bag"]), evidence: [.localField(.tasks)], uncertainty: .known, reason: "A local task was found.")
        ]
        try AssistantFixtureProposalValidator.validate(makeProposal(target: preview.target, fields: fields), against: makeReceipt(preview: preview, decision: .consented))
    }

    @Test func previewHasOnlyNamesAndOpaqueFingerprintAndValidationMutatesNothing() throws {
        let preview = makePreview(target: .minderActivity(activityID))
        #expect(preview.includedFieldNames == [.title, .location])
        #expect(preview.contentFingerprint == .init(value: "opaque-fingerprint-a"))
        #expect(Mirror(reflecting: preview).children.map(\.label).compactMap { $0 }.sorted() == ["contentFingerprint", "contractVersion", "includedContentLength", "includedFieldNames", "manifestIdentifier", "manifestSchemaFingerprint", "manifestVersion", "requestID", "selectedTextDigest", "target", "task"].sorted())
        let proposal = makeProposal(target: preview.target)
        try AssistantFixtureProposalValidator.validate(proposal, against: makeReceipt(preview: preview, decision: .consented))
        #expect(proposal.target == .minderActivity(activityID))
    }

    private func makePreview(target: AssistantExactTargetIdentity) -> AssistantLocalRequestPreview {
        AssistantLocalRequestPreview(requestID: requestID, target: target, task: .analyzeSelectedItem, includedFieldNames: [.title, .location], contentFingerprint: .init(value: "opaque-fingerprint-a"), includedContentLength: 100)
    }

    private func makeReceipt(preview: AssistantLocalRequestPreview, decision: AssistantConsentDecision) -> AssistantLocalConsentReceipt {
        AssistantLocalConsentReceipt(receiptID: receiptID, preview: preview, decision: decision, decidedAt: decidedAt)
    }

    private func makeProposal(target: AssistantExactTargetIdentity, task: AssistantBoundedTask = .analyzeSelectedItem, field: AssistantFixtureProposedField? = nil, fields: [AssistantFixtureProposedField]? = nil, fingerprint: AssistantContentFingerprint = .init(value: "opaque-fingerprint-a"), provenance: AssistantFixtureProposalProvenance? = nil, state: AssistantFixtureProposalState = .readyForReview) -> AssistantFixtureProposal {
        AssistantFixtureProposal(proposalID: UUID(uuidString: "D74C426E-48BE-4B10-8E11-3E6A9695CC82")!, contractVersion: AssistantProposalContract.version, requestID: requestID, target: target, task: task, fields: fields ?? [field ?? .init(name: .title, candidateValue: .text("School pickup"), evidence: [.localField(.title)], uncertainty: .known, reason: "A local title was found.")], overallState: state, provenance: provenance ?? .localDeterministic(inputFingerprint: fingerprint))
    }
}
