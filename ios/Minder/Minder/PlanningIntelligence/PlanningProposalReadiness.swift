import Foundation

/// Pure revalidation for planning candidates before a later review host may
/// present them. It accepts only caller-supplied current identity/evidence
/// pairs and deliberately has no routine lookup or mutation authority.
enum PlanningProposalReadiness {
    struct CurrentTarget: Equatable {
        let exactTarget: ExactTargetIdentity
        let evidenceSignature: String

        init(exactTarget: ExactTargetIdentity, evidenceSignature: String) {
            self.exactTarget = exactTarget
            self.evidenceSignature = evidenceSignature
        }
    }

    enum UnavailableReason: Equatable {
        case blankCurrentTarget
        case blankEvidenceSignature
        case changedTarget
        case mismatchedEvidenceSignature
        case ambiguousCurrentTargets
        case missingCurrentRoutine
        case changedRoutine
        case malformedCandidate
    }

    enum Outcome<Value: Equatable>: Equatable {
        case ready(Value)
        case unresolved(UnavailableReason)
    }

    static func draft(
        _ candidate: PlanningDraftProposal,
        currentTargets: [CurrentTarget]
    ) -> Outcome<PlanningDraftProposal> {
        guard candidate.reviewProposal.exactTargets.count == 1,
              candidate.reviewProposal.visibleEffect == .createReviewedMinderDraft,
              candidate.reviewProposal.scope == .exactTargetsOnly else {
            return .unresolved(.malformedCandidate)
        }
        return validate(candidate, currentTargets: currentTargets)
    }

    static func taskLink(
        _ candidate: PlanningTaskLinkCandidate,
        currentTargets: [CurrentTarget]
    ) -> Outcome<PlanningTaskLinkCandidate> {
        guard candidate.exactTaskTarget.kind == .minderTask,
              candidate.reviewProposal.exactTargets == [candidate.exactTaskTarget, candidate.exactCommitmentTarget],
              candidate.reviewProposal.visibleEffect == .linkMinderOwnedTask,
              candidate.reviewProposal.scope == .exactTargetsOnly else {
            return .unresolved(.malformedCandidate)
        }
        return validate(candidate, currentTargets: currentTargets)
    }

    static func routine(
        _ candidate: PlanningRoutineCandidate,
        currentTargets: [CurrentTarget],
        currentRoutine: PlanningRoutineReference?
    ) -> Outcome<PlanningRoutineCandidate> {
        guard candidate.reviewProposal.exactTargets == [candidate.exactCommitmentTarget],
              candidate.reviewProposal.visibleEffect == .applyMinderRoutine,
              candidate.reviewProposal.scope == .exactTargetsOnly,
              let candidateRoutineKind = Self.normalizedKind(candidate.routineActivityKind) else {
            return .unresolved(.malformedCandidate)
        }
        guard let currentRoutine else {
            return .unresolved(.missingCurrentRoutine)
        }
        guard currentRoutine.routineID == candidate.routineID,
              Self.normalizedKind(currentRoutine.activityKind) == candidateRoutineKind else {
            return .unresolved(.changedRoutine)
        }
        return validate(candidate, currentTargets: currentTargets)
    }
}

private extension PlanningProposalReadiness {
    static func validate<Value: Equatable>(
        _ candidate: Value,
        currentTargets: [CurrentTarget]
    ) -> Outcome<Value> {
        let proposal: ReviewProposal
        switch candidate {
        case let draft as PlanningDraftProposal: proposal = draft.reviewProposal
        case let taskLink as PlanningTaskLinkCandidate: proposal = taskLink.reviewProposal
        case let routine as PlanningRoutineCandidate: proposal = routine.reviewProposal
        default: return .unresolved(.malformedCandidate)
        }

        guard proposal.exactTargets.count == currentTargets.count,
              !proposal.exactTargets.isEmpty,
              Set(proposal.exactTargets).count == proposal.exactTargets.count,
              Set(currentTargets.map(\.exactTarget)).count == currentTargets.count else {
            return .unresolved(.ambiguousCurrentTargets)
        }
        guard proposal.exactTargets.allSatisfy({ !$0.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              currentTargets.allSatisfy({ !$0.exactTarget.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) else {
            return .unresolved(.blankCurrentTarget)
        }
        guard hasEvidenceSignature(proposal.evidenceSignature),
              currentTargets.allSatisfy({ hasEvidenceSignature($0.evidenceSignature) }) else {
            return .unresolved(.blankEvidenceSignature)
        }
        guard proposal.exactTargets == currentTargets.map(\.exactTarget) else {
            return .unresolved(.changedTarget)
        }
        guard proposal.evidenceSignature == expectedEvidenceSignature(for: currentTargets) else {
            return .unresolved(.mismatchedEvidenceSignature)
        }
        return .ready(candidate)
    }

    static func expectedEvidenceSignature(for currentTargets: [CurrentTarget]) -> String {
        switch currentTargets.count {
        case 1:
            currentTargets[0].evidenceSignature
        case 2:
            PlanningTaskLinkEvidenceSignature.make(
                taskEvidenceSignature: currentTargets[0].evidenceSignature,
                commitmentEvidenceSignature: currentTargets[1].evidenceSignature
            )
        default:
            ""
        }
    }

    static func hasEvidenceSignature(_ signature: String) -> Bool {
        !signature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    static func normalizedKind(_ value: String) -> String? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty ? nil : normalized
    }
}

/// The task and commitment signatures are arbitrary opaque strings. Length
/// prefixes keep the versioned pair identity unambiguous without interpreting
/// either source signature.
enum PlanningTaskLinkEvidenceSignature {
    static func make(
        taskEvidenceSignature: String,
        commitmentEvidenceSignature: String
    ) -> String {
        "planning-task-link-v2|task:\(taskEvidenceSignature.utf8.count):\(taskEvidenceSignature)|commitment:\(commitmentEvidenceSignature.utf8.count):\(commitmentEvidenceSignature)"
    }
}
