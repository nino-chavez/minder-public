import Foundation

/// Local-only contract version for deterministic consent and fixture review seams.
nonisolated enum AssistantProposalContract {
    static let version = "1"
}

/// An immutable target chosen by the person. A title never identifies a target.
nonisolated enum AssistantExactTargetIdentity: Codable, Hashable, Equatable {
    case intakeEnvelope(UUID)
    case uncommittedDraft(UUID)
    case importedActivity(ActivityIdentity)
    case minderActivity(UUID)
    case tripSegment(UUID)
}

/// A narrow task bound to the one target selected for a local preflight.
nonisolated enum AssistantBoundedTask: String, Codable, Hashable, Equatable {
    case analyzeSelectedItem
    case extractTimeAndLocation
    case organizeNotes
}

/// Field names are deliberately shared by the preview and fixture validator.
nonisolated enum AssistantProposalFieldName: String, CaseIterable, Codable, Hashable, Equatable {
    case title
    case start
    case end
    case allDay
    case location
    case people
    case notes
    case packing
    case reminders
    case tasks
}

/// Opaque local fingerprint metadata. It is never a copy of the selected content.
nonisolated struct AssistantContentFingerprint: Codable, Hashable, Equatable {
    let value: String

    init(value: String) {
        self.value = value
    }
}

/// A local preflight summary. It has no raw-content or provider-identity slot.
nonisolated struct AssistantLocalRequestPreview: Codable, Hashable, Equatable {
    let requestID: UUID
    let contractVersion: String
    let target: AssistantExactTargetIdentity
    let task: AssistantBoundedTask
    let includedFieldNames: [AssistantProposalFieldName]
    let manifestIdentifier: String
    let manifestVersion: String
    let manifestSchemaFingerprint: String
    let contentFingerprint: AssistantContentFingerprint
    let selectedTextDigest: String
    /// Non-content span limit for bounded selected-text evidence.
    let includedContentLength: Int

    init(
        requestID: UUID,
        contractVersion: String = AssistantProposalContract.version,
        target: AssistantExactTargetIdentity,
        task: AssistantBoundedTask,
        includedFieldNames: [AssistantProposalFieldName],
        manifestIdentifier: String = "unbound",
        manifestVersion: String = "unbound",
        manifestSchemaFingerprint: String = "unbound",
        contentFingerprint: AssistantContentFingerprint,
        selectedTextDigest: String = "unbound",
        includedContentLength: Int
    ) {
        self.requestID = requestID
        self.contractVersion = contractVersion
        self.target = target
        self.task = task
        self.includedFieldNames = includedFieldNames
        self.manifestIdentifier = manifestIdentifier
        self.manifestVersion = manifestVersion
        self.manifestSchemaFingerprint = manifestSchemaFingerprint
        self.contentFingerprint = contentFingerprint
        self.selectedTextDigest = selectedTextDigest
        self.includedContentLength = includedContentLength
    }
}

nonisolated enum AssistantConsentDecision: String, Codable, Hashable, Equatable {
    case consented
    case declined
    case cancelled
}

/// The disclosure boundary retained only for affirmative, item-specific consent.
nonisolated struct AssistantConsentedBoundary: Codable, Hashable, Equatable {
    let receiptID: UUID
    let requestID: UUID
    let contractVersion: String
    let task: AssistantBoundedTask
    let includedFieldNames: [AssistantProposalFieldName]
    let manifestIdentifier: String
    let manifestVersion: String
    let manifestSchemaFingerprint: String
    let contentFingerprint: AssistantContentFingerprint
    let selectedTextDigest: String
    let includedContentLength: Int
}

/// Local history only. Non-consent cases retain only their exact target and decision time.
nonisolated enum AssistantLocalConsentReceipt: Codable, Hashable, Equatable {
    case consented(target: AssistantExactTargetIdentity, boundary: AssistantConsentedBoundary, decidedAt: Date)
    case declined(target: AssistantExactTargetIdentity, decidedAt: Date)
    case cancelled(target: AssistantExactTargetIdentity, decidedAt: Date)

    var decision: AssistantConsentDecision {
        switch self {
        case .consented: .consented
        case .declined: .declined
        case .cancelled: .cancelled
        }
    }

    var target: AssistantExactTargetIdentity {
        switch self {
        case let .consented(target, _, _), let .declined(target, _), let .cancelled(target, _): target
        }
    }

    init(
        receiptID: UUID,
        preview: AssistantLocalRequestPreview,
        decision: AssistantConsentDecision,
        decidedAt: Date
    ) {
        switch decision {
        case .consented:
            self = .consented(
                target: preview.target,
                boundary: .init(
                    receiptID: receiptID,
                    requestID: preview.requestID,
                    contractVersion: preview.contractVersion,
                    task: preview.task,
                    includedFieldNames: preview.includedFieldNames,
                    manifestIdentifier: preview.manifestIdentifier,
                    manifestVersion: preview.manifestVersion,
                    manifestSchemaFingerprint: preview.manifestSchemaFingerprint,
                    contentFingerprint: preview.contentFingerprint,
                    selectedTextDigest: preview.selectedTextDigest,
                    includedContentLength: preview.includedContentLength
                ),
                decidedAt: decidedAt
            )
        case .declined:
            self = .declined(target: preview.target, decidedAt: decidedAt)
        case .cancelled:
            self = .cancelled(target: preview.target, decidedAt: decidedAt)
        }
    }
}

nonisolated enum AssistantFixtureUncertainty: String, Codable, Hashable, Equatable {
    case known
    case ambiguous
    case missing
    case unsupported
}

/// Typed fixture output. It is review input only, never an executable mutation.
nonisolated enum AssistantFixtureCandidateValue: Codable, Hashable, Equatable {
    case text(String)
    case strings([String])
    case date(Date)
    case boolean(Bool)
}

/// Evidence stores a bounded pointer, never the raw selected item.
nonisolated enum AssistantEvidenceReference: Codable, Hashable, Equatable {
    case selectedTextRange(location: Int, length: Int)
    case localField(AssistantProposalFieldName)
    case localExtraction(AssistantProposalFieldName)
}

nonisolated struct AssistantFixtureProposedField: Codable, Hashable, Equatable {
    let name: AssistantProposalFieldName
    let candidateValue: AssistantFixtureCandidateValue?
    let evidence: [AssistantEvidenceReference]
    let uncertainty: AssistantFixtureUncertainty
    /// Local explanation for a known limit. It must not imply a provider or a fact.
    let reason: String

    init(
        name: AssistantProposalFieldName,
        candidateValue: AssistantFixtureCandidateValue?,
        evidence: [AssistantEvidenceReference],
        uncertainty: AssistantFixtureUncertainty,
        reason: String
    ) {
        self.name = name
        self.candidateValue = candidateValue
        self.evidence = evidence
        self.uncertainty = uncertainty
        self.reason = reason
    }
}

nonisolated enum AssistantFixtureProposalState: String, Codable, Hashable, Equatable {
    case readyForReview
    case unresolved
    case unsupported
    case failed
}

/// Proposal provenance is local-only. It names no provider or transport.
nonisolated enum AssistantFixtureProposalProvenance: Codable, Hashable, Equatable {
    case localDeterministic(inputFingerprint: AssistantContentFingerprint)
    case onDeviceFoundationModel(inputFingerprint: AssistantContentFingerprint)
    case unsupported
}

/// A deterministic test fixture. No provider, transport, storage, or mutation is represented.
nonisolated struct AssistantFixtureProposal: Codable, Hashable, Equatable {
    let proposalID: UUID
    let contractVersion: String
    let requestID: UUID
    let target: AssistantExactTargetIdentity
    let task: AssistantBoundedTask
    let fields: [AssistantFixtureProposedField]
    let overallState: AssistantFixtureProposalState
    let provenance: AssistantFixtureProposalProvenance
}

nonisolated enum AssistantFixtureProposalValidationError: Error, Hashable, Equatable {
    case receiptWasNotConsented
    case contractVersionMismatch
    case requestMismatch
    case targetMismatch
    case taskMismatch
    case consentedReceiptMissingBoundary
    case provenanceMustBeLocalDeterministic
    case fingerprintMismatch
    case proposalNotReviewEligible(AssistantFixtureProposalState)
    case fieldOutsideConsentedBoundary(AssistantProposalFieldName)
    case duplicateFieldName(AssistantProposalFieldName)
    case missingReason(AssistantProposalFieldName)
    case missingCandidateForKnownField(AssistantProposalFieldName)
    case evidenceRequired(AssistantProposalFieldName)
    case unresolvedFieldHasCandidate(AssistantProposalFieldName)
    case unsupportedField(AssistantProposalFieldName)
    case incompatibleCandidateType(AssistantProposalFieldName)
    case invalidSelectedTextRange(location: Int, length: Int)
    case selectedTextRangeOutsideDisclosedLength(location: Int, length: Int)
    case evidenceOutsideConsentedBoundary(AssistantProposalFieldName)
}

/// Validation is intentionally pure: success grants review eligibility, not save authority.
nonisolated enum AssistantFixtureProposalValidator {
    /// Structural validation has no consent authority. Callers that render or
    /// apply a proposal must additionally validate against an affirmative receipt.
    static func validateStructural(
        _ proposal: AssistantFixtureProposal,
        against preview: AssistantLocalRequestPreview
    ) throws {
        guard proposal.contractVersion == preview.contractVersion else { throw AssistantFixtureProposalValidationError.contractVersionMismatch }
        guard proposal.requestID == preview.requestID else { throw AssistantFixtureProposalValidationError.requestMismatch }
        guard proposal.target == preview.target else { throw AssistantFixtureProposalValidationError.targetMismatch }
        guard proposal.task == preview.task else { throw AssistantFixtureProposalValidationError.taskMismatch }
        guard proposal.overallState == .readyForReview else { throw AssistantFixtureProposalValidationError.proposalNotReviewEligible(proposal.overallState) }
        switch proposal.provenance {
        case let .localDeterministic(fingerprint), let .onDeviceFoundationModel(fingerprint):
            guard fingerprint == preview.contentFingerprint else { throw AssistantFixtureProposalValidationError.fingerprintMismatch }
        case .unsupported: throw AssistantFixtureProposalValidationError.provenanceMustBeLocalDeterministic
        }
        var names = Set<AssistantProposalFieldName>()
        for field in proposal.fields {
            guard preview.includedFieldNames.contains(field.name) else { throw AssistantFixtureProposalValidationError.fieldOutsideConsentedBoundary(field.name) }
            guard names.insert(field.name).inserted else { throw AssistantFixtureProposalValidationError.duplicateFieldName(field.name) }
            guard !field.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw AssistantFixtureProposalValidationError.missingReason(field.name) }
            guard !field.evidence.isEmpty else { throw AssistantFixtureProposalValidationError.evidenceRequired(field.name) }
            for evidence in field.evidence {
                if case let .selectedTextRange(location, length) = evidence {
                    guard location >= 0, length > 0 else { throw AssistantFixtureProposalValidationError.invalidSelectedTextRange(location: location, length: length) }
                    guard length <= preview.includedContentLength, location <= preview.includedContentLength - length else { throw AssistantFixtureProposalValidationError.selectedTextRangeOutsideDisclosedLength(location: location, length: length) }
                }
            }
            if field.uncertainty == .known {
                guard let value = field.candidateValue else { throw AssistantFixtureProposalValidationError.missingCandidateForKnownField(field.name) }
                guard value.isCompatible(with: field.name) else { throw AssistantFixtureProposalValidationError.incompatibleCandidateType(field.name) }
            }
        }
    }

    static func validate(
        _ proposal: AssistantFixtureProposal,
        against receipt: AssistantLocalConsentReceipt
    ) throws {
        let target: AssistantExactTargetIdentity
        let boundary: AssistantConsentedBoundary
        switch receipt {
        case let .consented(receiptTarget, receiptBoundary, _):
            target = receiptTarget
            boundary = receiptBoundary
        case .declined, .cancelled:
            throw AssistantFixtureProposalValidationError.receiptWasNotConsented
        }
        guard proposal.contractVersion == boundary.contractVersion else {
            throw AssistantFixtureProposalValidationError.contractVersionMismatch
        }
        guard proposal.requestID == boundary.requestID else {
            throw AssistantFixtureProposalValidationError.requestMismatch
        }
        guard proposal.target == target else {
            throw AssistantFixtureProposalValidationError.targetMismatch
        }
        guard proposal.task == boundary.task else {
            throw AssistantFixtureProposalValidationError.taskMismatch
        }
        guard proposal.overallState == .readyForReview else {
            throw AssistantFixtureProposalValidationError.proposalNotReviewEligible(proposal.overallState)
        }
        switch proposal.provenance {
        case let .localDeterministic(inputFingerprint), let .onDeviceFoundationModel(inputFingerprint):
            guard inputFingerprint == boundary.contentFingerprint else {
                throw AssistantFixtureProposalValidationError.fingerprintMismatch
            }
        case .unsupported:
            throw AssistantFixtureProposalValidationError.provenanceMustBeLocalDeterministic
        }

        var fieldNames = Set<AssistantProposalFieldName>()
        for field in proposal.fields {
            guard boundary.includedFieldNames.contains(field.name) else {
                throw AssistantFixtureProposalValidationError.fieldOutsideConsentedBoundary(field.name)
            }
            guard fieldNames.insert(field.name).inserted else {
                throw AssistantFixtureProposalValidationError.duplicateFieldName(field.name)
            }
            guard !field.reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw AssistantFixtureProposalValidationError.missingReason(field.name)
            }

            for evidence in field.evidence {
                switch evidence {
                case let .selectedTextRange(location, length):
                    guard location >= 0, length > 0 else {
                        throw AssistantFixtureProposalValidationError.invalidSelectedTextRange(location: location, length: length)
                    }
                    guard length <= boundary.includedContentLength,
                          location <= boundary.includedContentLength - length else {
                        throw AssistantFixtureProposalValidationError.selectedTextRangeOutsideDisclosedLength(location: location, length: length)
                    }
                case let .localField(name), let .localExtraction(name):
                    guard boundary.includedFieldNames.contains(name) else {
                        throw AssistantFixtureProposalValidationError.evidenceOutsideConsentedBoundary(name)
                    }
                }
            }

            switch field.uncertainty {
            case .known:
                guard let candidateValue = field.candidateValue else {
                    throw AssistantFixtureProposalValidationError.missingCandidateForKnownField(field.name)
                }
                guard !field.evidence.isEmpty else {
                    throw AssistantFixtureProposalValidationError.evidenceRequired(field.name)
                }
                guard candidateValue.isCompatible(with: field.name) else {
                    throw AssistantFixtureProposalValidationError.incompatibleCandidateType(field.name)
                }
            case .ambiguous:
                guard field.candidateValue == nil else {
                    throw AssistantFixtureProposalValidationError.unresolvedFieldHasCandidate(field.name)
                }
                guard !field.evidence.isEmpty else {
                    throw AssistantFixtureProposalValidationError.evidenceRequired(field.name)
                }
            case .missing:
                guard field.candidateValue == nil else {
                    throw AssistantFixtureProposalValidationError.unresolvedFieldHasCandidate(field.name)
                }
            case .unsupported:
                throw AssistantFixtureProposalValidationError.unsupportedField(field.name)
            }
        }
    }
}

private extension AssistantFixtureCandidateValue {
    nonisolated func isCompatible(with fieldName: AssistantProposalFieldName) -> Bool {
        switch (fieldName, self) {
        case (.title, .text), (.location, .text), (.start, .date), (.end, .date), (.allDay, .boolean),
             (.people, .strings), (.notes, .strings), (.packing, .strings), (.reminders, .strings), (.tasks, .strings):
            true
        default:
            false
        }
    }
}
