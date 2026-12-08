import Foundation

/// Deterministic, selected-input-only planning preparation for TD-34 through
/// TD-36. This type intentionally accepts values, never persistence contexts,
/// mutable source records, completion state, or a scheduling service.
enum PlanningProposalEngine {
    static func draft(
        from selectedText: PlanningSelectedText,
        exactTarget: ExactTargetIdentity,
        evidenceSignature: String,
        assistanceAvailable: Bool = true,
        proposalID: UUID = UUID(),
        now: Date = .now
    ) -> PlanningProposalOutcome<PlanningDraftProposal> {
        guard assistanceAvailable else {
            return .unresolved(.assistanceUnavailable)
        }
        guard hasExactTarget(exactTarget), hasEvidenceSignature(evidenceSignature) else {
            return .unresolved(.exactTargetMissing)
        }
        guard let editableDraft = parse(selectedText.text) else {
            return .unresolved(selectedText.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .emptyInput : .malformedInput)
        }

        let reviewProposal = ReviewProposal(
            id: .init(rawValue: proposalID),
            candidateID: nil,
            exactTargets: [exactTarget],
            evidenceSignature: evidenceSignature,
            deterministicExplanation: .init(templateID: "planning.draft.selected-input.v1", evidenceIDs: []),
            generationKind: .deterministic,
            choices: [.edit, .saveMinderDraft, .deferProposal, .dismiss, .cancel],
            visibleEffect: .createReviewedMinderDraft,
            scope: .exactTargetsOnly,
            hardExclusions: [],
            assumptions: [],
            uncertainty: .exact,
            state: .readyForReview,
            createdAt: now,
            expiresAt: nil
        )
        return .ready(.init(draft: editableDraft, reviewProposal: reviewProposal))
    }

    static func taskLink(
        task: PlanningTaskReference,
        commitment: PlanningCommitmentReference,
        proposalID: UUID = UUID(),
        now: Date = .now
    ) -> PlanningProposalOutcome<PlanningTaskLinkCandidate> {
        guard hasExactTarget(task.exactTarget),
              hasExactTarget(commitment.exactTarget),
              hasEvidenceSignature(task.evidenceSignature),
              hasEvidenceSignature(commitment.evidenceSignature) else {
            return .unresolved(.exactTargetMissing)
        }
        guard task.exactTarget.kind == .minderTask else {
            return .unresolved(.targetIsNotTask)
        }
        guard commitment.exactTarget.kind != .minderTask else {
            return .unresolved(.targetIsNotCommitment)
        }
        let reviewProposal = ReviewProposal(
            id: .init(rawValue: proposalID),
            candidateID: nil,
            exactTargets: [task.exactTarget, commitment.exactTarget],
            evidenceSignature: PlanningTaskLinkEvidenceSignature.make(
                taskEvidenceSignature: task.evidenceSignature,
                commitmentEvidenceSignature: commitment.evidenceSignature
            ),
            deterministicExplanation: .init(templateID: "planning.task-link.exact-target.v1", evidenceIDs: []),
            generationKind: .deterministic,
            choices: [.edit, .applyMinderOwnedChange, .deferProposal, .dismiss, .cancel],
            visibleEffect: .linkMinderOwnedTask,
            scope: .exactTargetsOnly,
            hardExclusions: [],
            assumptions: [],
            uncertainty: .exact,
            state: .readyForReview,
            createdAt: now,
            expiresAt: nil
        )
        return .ready(.init(exactTaskTarget: task.exactTarget, exactCommitmentTarget: commitment.exactTarget, reviewProposal: reviewProposal))
    }

    static func routineCandidate(
        routine: PlanningRoutineReference,
        commitment: PlanningCommitmentReference,
        proposalID: UUID = UUID(),
        now: Date = .now
    ) -> PlanningProposalOutcome<PlanningRoutineCandidate> {
        guard hasExactTarget(commitment.exactTarget), hasEvidenceSignature(commitment.evidenceSignature) else {
            return .unresolved(.exactTargetMissing)
        }
        guard commitment.exactTarget.kind != .minderTask else {
            return .unresolved(.targetIsNotCommitment)
        }
        guard let commitmentKind = normalizedKind(commitment.reviewedActivityKind),
              let routineKind = normalizedKind(routine.activityKind) else {
            return .unresolved(.routineActivityKindMissing)
        }
        guard commitmentKind == routineKind else {
            return .unresolved(.noExactRoutineMatch)
        }

        let reviewProposal = ReviewProposal(
            id: .init(rawValue: proposalID),
            candidateID: nil,
            exactTargets: [commitment.exactTarget],
            evidenceSignature: commitment.evidenceSignature,
            deterministicExplanation: .init(templateID: "planning.routine.exact-kind.v1", evidenceIDs: []),
            generationKind: .deterministic,
            choices: [.edit, .applyMinderOwnedChange, .deferProposal, .dismiss, .cancel],
            visibleEffect: .applyMinderRoutine,
            scope: .exactTargetsOnly,
            hardExclusions: [],
            assumptions: [],
            uncertainty: .exact,
            state: .readyForReview,
            createdAt: now,
            expiresAt: nil
        )
        return .ready(.init(
            routineID: routine.routineID,
            routineActivityKind: routineKind,
            exactCommitmentTarget: commitment.exactTarget,
            reviewProposal: reviewProposal
        ))
    }

    /// A title is not a routine-selection rule. If more than one routine has
    /// the reviewed activity kind, the caller must present the exact choices.
    static func routineCandidate(
        routines: [PlanningRoutineReference],
        commitment: PlanningCommitmentReference,
        proposalID: UUID = UUID(),
        now: Date = .now
    ) -> PlanningProposalOutcome<PlanningRoutineCandidate> {
        guard hasExactTarget(commitment.exactTarget), hasEvidenceSignature(commitment.evidenceSignature) else {
            return .unresolved(.exactTargetMissing)
        }
        guard let commitmentKind = normalizedKind(commitment.reviewedActivityKind) else {
            return .unresolved(.routineActivityKindMissing)
        }
        let matches = routines.filter { normalizedKind($0.activityKind) == commitmentKind }
        switch matches.count {
        case 0:
            return .unresolved(.noExactRoutineMatch)
        case 1:
            return routineCandidate(routine: matches[0], commitment: commitment, proposalID: proposalID, now: now)
        default:
            return .unresolved(.ambiguousRoutineMatch)
        }
    }

    private static func parse(_ text: String) -> PlanningEditableDraft? {
        let lines = text
            .split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard let first = lines.first else { return nil }

        let parsed = parsedTitle(first)
        guard !parsed.title.isEmpty, parsed.title.count <= 160, !parsed.title.hasPrefix("-") else { return nil }
        return .init(title: parsed.title, kind: parsed.kind, notes: Array(lines.dropFirst()))
    }

    private static func parsedTitle(_ line: String) -> (title: String, kind: PlanningDraftKind) {
        let prefixes: [(String, PlanningDraftKind)] = [
            ("task:", .task),
            ("todo:", .task),
            ("activity:", .activity),
        ]
        let lowercased = line.lowercased()
        for (prefix, kind) in prefixes where lowercased.hasPrefix(prefix) {
            return (line.dropFirst(prefix.count).trimmingCharacters(in: .whitespacesAndNewlines), kind)
        }
        return (line, .task)
    }

    private static func hasExactTarget(_ target: ExactTargetIdentity) -> Bool {
        !target.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func hasEvidenceSignature(_ signature: String) -> Bool {
        !signature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private static func normalizedKind(_ value: String) -> String? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty ? nil : normalized
    }

}

/// Read-only bridges to existing Minder-owned records. The target identity is
/// stable UUID data, not a title lookup. No bridge exposes a save or completion
/// operation.
enum PlanningExistingRecordAdapter {
    static func task(_ activity: MinderActivity) -> PlanningTaskReference? {
        guard activity.scheduleKind == .task else { return nil }
        return .init(
            exactTarget: .init(kind: .minderTask, opaqueID: activity.id.uuidString),
            evidenceSignature: "minder-task-v1|\(activity.id.uuidString)|\(activity.updatedAt.timeIntervalSinceReferenceDate)"
        )
    }

    static func commitment(
        _ activity: MinderActivity,
        reviewedActivityKind: String
    ) -> PlanningCommitmentReference? {
        guard activity.scheduleKind != .task, normalizedKind(reviewedActivityKind) != nil else { return nil }
        return .init(
            exactTarget: .init(kind: .minderActivity, opaqueID: activity.id.uuidString),
            evidenceSignature: "minder-activity-v1|\(activity.id.uuidString)|\(activity.updatedAt.timeIntervalSinceReferenceDate)",
            reviewedActivityKind: reviewedActivityKind
        )
    }

    static func routine(_ routine: PreparationRoutine) -> PlanningRoutineReference? {
        guard let activityKind = normalizedKind(routine.activityKind ?? "") else { return nil }
        return .init(routineID: routine.id, activityKind: activityKind)
    }

    private static func normalizedKind(_ value: String) -> String? {
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.isEmpty ? nil : normalized
    }
}
