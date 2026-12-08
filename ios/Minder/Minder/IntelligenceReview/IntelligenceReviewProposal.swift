import Foundation

enum IntelligenceReviewReadiness: Equatable {
    case ready
    case needsMoreInformation
    case unavailable
}

enum IntelligenceReviewChoice: String, CaseIterable, Identifiable, Equatable {
    case applyMinderChange
    case keepSeparate
    case correct

    var id: String { rawValue }

    var label: String {
        switch self {
        case .applyMinderChange: "Apply in Minder"
        case .keepSeparate: "Keep separate"
        case .correct: "Correct suggestion"
        }
    }
}

/// Only pre-approved templates and labels may cross into the review surface.
/// There is intentionally no associated source title, note, provider ID, or
/// calendar name slot to sanitize later.
struct IntelligenceReviewPresentation: Equatable {
    let why: IntelligenceReviewWhyTemplate
    let evidence: IntelligenceReviewEvidenceTemplate
    let visibleEffect: IntelligenceReviewEffectTemplate
    let scope: IntelligenceReviewScopeTemplate
    let uncertainty: IntelligenceReviewUncertaintyTemplate?
}

enum IntelligenceReviewWhyTemplate: String, Equatable {
    case overlappingCommitments
    case travelReadiness

    var text: String {
        switch self {
        case .overlappingCommitments: "Minder found exact commitments that may overlap in your local day view."
        case .travelReadiness: "Minder found reviewed travel readiness facts that may affect your local day view."
        }
    }
}

enum IntelligenceReviewEvidenceTemplate: String, Equatable {
    case exactOccurrence
    case reviewedTravelFacts

    var text: String {
        switch self {
        case .exactOccurrence: "This review is bound to one exact local occurrence and its current evidence signature."
        case .reviewedTravelFacts: "This review is bound to the exact reviewed travel facts currently available in Minder."
        }
    }
}

enum IntelligenceReviewEffectTemplate: String, Equatable {
    case adjustLocalAttention
    case keepSeparateLocally

    var text: String {
        switch self {
        case .adjustLocalAttention: "Minder will change only its own local attention treatment."
        case .keepSeparateLocally: "Minder will keep the exact items separate in its local day view."
        }
    }
}

enum IntelligenceReviewScopeTemplate: String, Equatable {
    case exactTargetOnly
    var text: String { "Only the exact item shown by this review is in scope." }
}

enum IntelligenceReviewUncertaintyTemplate: String, Equatable {
    case sourceMayRefresh
    case reviewNeeded

    var text: String {
        switch self {
        case .sourceMayRefresh: "Source information may refresh, so Minder will recheck before any local change."
        case .reviewNeeded: "Minder needs a fresh review before it can make a local change."
        }
    }
}

/// Review-only input. An effect request is opaque: it carries no caller
/// supplied local values, labels, or action facts.
struct IntelligenceReviewProposal: Equatable {
    let proposalID: UUID
    let target: IntelligenceReviewTarget
    let evidenceSignature: String
    let readiness: IntelligenceReviewReadiness
    let presentation: IntelligenceReviewPresentation
    let offeredChoices: Set<IntelligenceReviewChoice>
    let localEffectProposalID: UUID?

    init(
        proposalID: UUID = UUID(),
        target: IntelligenceReviewTarget,
        evidenceSignature: String,
        readiness: IntelligenceReviewReadiness,
        presentation: IntelligenceReviewPresentation,
        offeredChoices: Set<IntelligenceReviewChoice>,
        localEffectProposalID: UUID? = nil
    ) {
        self.proposalID = proposalID
        self.target = target
        self.evidenceSignature = evidenceSignature
        self.readiness = readiness
        self.presentation = presentation
        self.offeredChoices = offeredChoices
        self.localEffectProposalID = localEffectProposalID
    }
}

/// Values are local attention treatments, never source values or arbitrary text.
enum IntelligenceReviewLocalValue: String, Equatable {
    case priority
    case informational
    case hiddenToday
}

struct IntelligenceReviewLocalEffectSnapshot: Equatable {
    let effectID: UUID
    let target: IntelligenceReviewTarget
    let evidenceSignature: String
    let targetVersion: String
    let currentValue: IntelligenceReviewLocalValue
    let proposedValue: IntelligenceReviewLocalValue
    let allowedChoice: IntelligenceReviewChoice
}

enum IntelligenceReviewEffectResolution: Equatable {
    case ready(IntelligenceReviewLocalEffectSnapshot)
    case missing
    case targetChanged
    case evidenceChanged
    case targetVersionChanged
    case currentValueChanged
    case choiceNotAllowed
}

protocol IntelligenceReviewLocalEffectResolving {
    func resolve(effectProposalID: UUID) -> IntelligenceReviewEffectResolution
}
