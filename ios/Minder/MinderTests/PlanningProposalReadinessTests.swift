import Foundation
import Testing
@testable import Minder

@MainActor
struct PlanningProposalReadinessTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let selectedTarget = ExactTargetIdentity(kind: .selectedIntake, opaqueID: "intake-1")
    private let taskTarget = ExactTargetIdentity(kind: .minderTask, opaqueID: "task-1")
    private let commitmentTarget = ExactTargetIdentity(kind: .minderActivity, opaqueID: "activity-1")

    @Test func typedPastedAndDictatedDraftsShareTheSameReadyExactBoundary() {
        let current = PlanningProposalReadiness.CurrentTarget(exactTarget: selectedTarget, evidenceSignature: "intake-v1")
        let outcomes = PlanningCaptureOrigin.allCases.map { origin in
            PlanningProposalReadiness.draft(draft(origin: origin), currentTargets: [current])
        }

        #expect(outcomes.dropFirst().allSatisfy { $0 == outcomes[0] })
        #expect(outcomes[0] == .ready(draft(origin: .typed)))
    }

    @Test func blankChangedAndMismatchedCurrentEvidenceFailClosed() {
        let candidate = draft(origin: .typed)
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: ExactTargetIdentity(kind: .selectedIntake, opaqueID: " \n"), evidenceSignature: "intake-v1")
        ]) == .unresolved(.blankCurrentTarget))
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: ExactTargetIdentity(kind: .selectedIntake, opaqueID: "intake-2"), evidenceSignature: "intake-v1")
        ]) == .unresolved(.changedTarget))
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: selectedTarget, evidenceSignature: "changed-v2")
        ]) == .unresolved(.mismatchedEvidenceSignature))
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: selectedTarget, evidenceSignature: "\t")
        ]) == .unresolved(.blankEvidenceSignature))
    }

    @Test func duplicateOrExtraCurrentTargetsStayAmbiguous() {
        let candidate = draft(origin: .typed)
        let current = PlanningProposalReadiness.CurrentTarget(exactTarget: selectedTarget, evidenceSignature: "intake-v1")
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [current, current]) == .unresolved(.ambiguousCurrentTargets))
        #expect(PlanningProposalReadiness.draft(candidate, currentTargets: [
            current,
            .init(exactTarget: ExactTargetIdentity(kind: .selectedIntake, opaqueID: "other"), evidenceSignature: "other-v1")
        ]) == .unresolved(.ambiguousCurrentTargets))
    }

    @Test func routineReadinessAcceptsOnlyAnAlreadySelectedExactCandidate() {
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")
        let first = PlanningRoutineReference(routineID: uuid(1), activityKind: "school")
        let second = PlanningRoutineReference(routineID: uuid(2), activityKind: "school")
        #expect(PlanningProposalEngine.routineCandidate(routines: [first, second], commitment: commitment, proposalID: uuid(3), now: now) == .unresolved(.ambiguousRoutineMatch))

        let candidate = routine(first, commitment: commitment)
        let outcome = PlanningProposalReadiness.routine(candidate, currentTargets: [
            .init(exactTarget: commitmentTarget, evidenceSignature: "activity-v1")
        ], currentRoutine: first)
        #expect(outcome == .ready(candidate))
        #expect(candidate.routineID == first.routineID)
    }

    @Test func routineReadinessRequiresTheExactCurrentRoutineReference() {
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")
        let selectedRoutine = PlanningRoutineReference(routineID: uuid(1), activityKind: "school")
        let candidate = routine(selectedRoutine, commitment: commitment)
        let currentTarget = PlanningProposalReadiness.CurrentTarget(exactTarget: commitmentTarget, evidenceSignature: "activity-v1")

        #expect(PlanningProposalReadiness.routine(candidate, currentTargets: [currentTarget], currentRoutine: nil) == .unresolved(.missingCurrentRoutine))
        #expect(PlanningProposalReadiness.routine(candidate, currentTargets: [currentTarget], currentRoutine: .init(routineID: uuid(2), activityKind: "school")) == .unresolved(.changedRoutine))
        #expect(PlanningProposalReadiness.routine(candidate, currentTargets: [currentTarget], currentRoutine: .init(routineID: selectedRoutine.routineID, activityKind: "work")) == .unresolved(.changedRoutine))
    }

    @Test func taskLinkPreservesTheUntimedTaskLaneAndRequiresBothExactPairs() {
        let candidate = taskLink()
        let current = [
            PlanningProposalReadiness.CurrentTarget(exactTarget: taskTarget, evidenceSignature: "task-v1"),
            .init(exactTarget: commitmentTarget, evidenceSignature: "activity-v1")
        ]
        #expect(PlanningProposalReadiness.taskLink(candidate, currentTargets: current) == .ready(candidate))
        #expect(candidate.exactTaskTarget.kind == .minderTask)
        #expect(candidate.reviewProposal.exactTargets == [taskTarget, commitmentTarget])
        #expect(!candidate.reviewProposal.choices.contains(.saveMinderDraft))

        #expect(PlanningProposalReadiness.taskLink(candidate, currentTargets: [current[0]]) == .unresolved(.ambiguousCurrentTargets))
        #expect(PlanningProposalReadiness.taskLink(candidate, currentTargets: [
            current[0],
            .init(exactTarget: commitmentTarget, evidenceSignature: "changed-v2")
        ]) == .unresolved(.mismatchedEvidenceSignature))
    }

    @Test func taskLinkEvidenceSignatureKeepsOpaqueFieldsUnambiguous() {
        let first = taskLink(taskEvidenceSignature: "a", commitmentEvidenceSignature: "b|c")
        let second = taskLink(taskEvidenceSignature: "a|b", commitmentEvidenceSignature: "c")
        let firstSignature = PlanningTaskLinkEvidenceSignature.make(taskEvidenceSignature: "a", commitmentEvidenceSignature: "b|c")
        let secondSignature = PlanningTaskLinkEvidenceSignature.make(taskEvidenceSignature: "a|b", commitmentEvidenceSignature: "c")

        #expect(firstSignature != secondSignature)
        #expect(first.reviewProposal.evidenceSignature == firstSignature)
        #expect(second.reviewProposal.evidenceSignature == secondSignature)
        #expect(PlanningProposalReadiness.taskLink(first, currentTargets: [
            .init(exactTarget: taskTarget, evidenceSignature: "a"),
            .init(exactTarget: commitmentTarget, evidenceSignature: "b|c")
        ]) == .ready(first))
        #expect(PlanningProposalReadiness.taskLink(second, currentTargets: [
            .init(exactTarget: taskTarget, evidenceSignature: "a|b"),
            .init(exactTarget: commitmentTarget, evidenceSignature: "c")
        ]) == .ready(second))
    }

    @Test func readyAndUnresolvedPathsDoNotMutateMinderRecords() {
        let activity = MinderActivity(id: uuid(7), title: "School pickup", scheduleKind: .timed, start: now, end: now.addingTimeInterval(3_600), updatedAt: now)
        let task = MinderActivity(id: uuid(8), title: "Pack passport", scheduleKind: .task, notes: ["Original"], updatedAt: now)
        let activityBefore = MinderActivityStore.snapshot(of: activity)
        let taskBefore = MinderActivityStore.snapshot(of: task)
        let candidate = draft(origin: .typed)

        _ = PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: selectedTarget, evidenceSignature: "intake-v1")
        ])
        _ = PlanningProposalReadiness.draft(candidate, currentTargets: [
            .init(exactTarget: selectedTarget, evidenceSignature: "changed-v2")
        ])
        _ = PlanningProposalReadiness.taskLink(taskLink(), currentTargets: [
            .init(exactTarget: taskTarget, evidenceSignature: "task-v1"),
            .init(exactTarget: commitmentTarget, evidenceSignature: "activity-v1")
        ])

        #expect(MinderActivityStore.snapshot(of: activity) == activityBefore)
        #expect(MinderActivityStore.snapshot(of: task) == taskBefore)
    }

    private func draft(origin: PlanningCaptureOrigin) -> PlanningDraftProposal {
        guard case let .ready(candidate) = PlanningProposalEngine.draft(
            from: .init(text: "Task: Pack passport\nBring adapter", origin: origin),
            exactTarget: selectedTarget,
            evidenceSignature: "intake-v1",
            proposalID: uuid(10),
            now: now
        ) else {
            fatalError("Invalid planning draft fixture")
        }
        return candidate
    }

    private func taskLink(
        taskEvidenceSignature: String = "task-v1",
        commitmentEvidenceSignature: String = "activity-v1"
    ) -> PlanningTaskLinkCandidate {
        guard case let .ready(candidate) = PlanningProposalEngine.taskLink(
            task: .init(exactTarget: taskTarget, evidenceSignature: taskEvidenceSignature),
            commitment: .init(exactTarget: commitmentTarget, evidenceSignature: commitmentEvidenceSignature, reviewedActivityKind: "school"),
            proposalID: uuid(11),
            now: now
        ) else {
            fatalError("Invalid task-link fixture")
        }
        return candidate
    }

    private func routine(_ routine: PlanningRoutineReference, commitment: PlanningCommitmentReference) -> PlanningRoutineCandidate {
        guard case let .ready(candidate) = PlanningProposalEngine.routineCandidate(routine: routine, commitment: commitment, proposalID: uuid(12), now: now) else {
            fatalError("Invalid routine fixture")
        }
        return candidate
    }

    private func uuid(_ value: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, value))
    }
}
