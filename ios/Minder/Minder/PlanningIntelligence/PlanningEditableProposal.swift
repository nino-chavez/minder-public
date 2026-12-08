import Foundation

/// All capture surfaces retain their own presentation, but they enter planning
/// through the same selected-text contract. The origin is intentionally not an
/// input to classification, so typing, paste, and keyboard dictation receive
/// the same deterministic result for the same text.
enum PlanningCaptureOrigin: String, CaseIterable, Equatable {
    case typed
    case pasted
    case dictated
}

struct PlanningSelectedText: Equatable {
    let text: String
    let origin: PlanningCaptureOrigin

    init(text: String, origin: PlanningCaptureOrigin) {
        self.text = text
        self.origin = origin
    }
}

enum PlanningDraftKind: String, Equatable {
    case task
    case activity
}

/// This is an editable, unsaved Minder-owned draft. It has no schedule,
/// completion, persistence, or source-provider fields.
struct PlanningEditableDraft: Equatable {
    var title: String
    var kind: PlanningDraftKind
    var notes: [String]

    init(title: String, kind: PlanningDraftKind, notes: [String]) {
        self.title = title
        self.kind = kind
        self.notes = notes
    }
}

/// A feature-off review artifact. The only executable-looking value it exposes
/// is the shared, immutable ReviewProposal contract; callers still need the
/// existing review and save route to create a Minder-owned record.
struct PlanningDraftProposal: Equatable {
    let draft: PlanningEditableDraft
    let reviewProposal: ReviewProposal
}

enum PlanningProposalUnavailableReason: Equatable {
    case assistanceUnavailable
    case emptyInput
    case malformedInput
    case exactTargetMissing
    case targetIsNotTask
    case targetIsNotCommitment
    case routineActivityKindMissing
    case noExactRoutineMatch
    case ambiguousRoutineMatch
}

enum PlanningProposalOutcome<Value: Equatable>: Equatable {
    case ready(Value)
    case unresolved(PlanningProposalUnavailableReason)
}

/// An immutable, caller-supplied record reference. Planning never searches by
/// title; only the opaque target is used to bind a proposal.
struct PlanningCommitmentReference: Equatable {
    let exactTarget: ExactTargetIdentity
    let evidenceSignature: String
    let reviewedActivityKind: String

    init(exactTarget: ExactTargetIdentity, evidenceSignature: String, reviewedActivityKind: String) {
        self.exactTarget = exactTarget
        self.evidenceSignature = evidenceSignature
        self.reviewedActivityKind = reviewedActivityKind
    }
}

struct PlanningTaskReference: Equatable {
    let exactTarget: ExactTargetIdentity
    let evidenceSignature: String

    init(exactTarget: ExactTargetIdentity, evidenceSignature: String) {
        self.exactTarget = exactTarget
        self.evidenceSignature = evidenceSignature
    }
}

/// The routine's stable UUID is deliberately kept alongside its matching kind.
/// ReviewProposal cannot represent a routine target in contract v1, so it only
/// binds the exact commitment that would receive a later, reviewed application.
struct PlanningRoutineReference: Equatable {
    let routineID: UUID
    let activityKind: String

    init(routineID: UUID, activityKind: String) {
        self.routineID = routineID
        self.activityKind = activityKind
    }
}

struct PlanningRoutineCandidate: Equatable {
    let routineID: UUID
    let routineActivityKind: String
    let exactCommitmentTarget: ExactTargetIdentity
    let reviewProposal: ReviewProposal
}

struct PlanningTaskLinkCandidate: Equatable {
    let exactTaskTarget: ExactTargetIdentity
    let exactCommitmentTarget: ExactTargetIdentity
    let reviewProposal: ReviewProposal
}
