import Foundation
import Testing
@testable import Minder

@MainActor
struct PlanningIntelligenceTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let selectedTarget = ExactTargetIdentity(kind: .selectedIntake, opaqueID: "intake-1")
    private let commitmentTarget = ExactTargetIdentity(kind: .minderActivity, opaqueID: "activity-1")
    private let taskTarget = ExactTargetIdentity(kind: .minderTask, opaqueID: "task-1")

    @Test func typedPastedAndDictatedEquivalentTextProduceTheSameEditableProposal() {
        let text = "Task: Pack passport\nBring adapter"
        let outcomes = PlanningCaptureOrigin.allCases.map {
            PlanningProposalEngine.draft(
                from: .init(text: text, origin: $0),
                exactTarget: selectedTarget,
                evidenceSignature: "intake-v1",
                proposalID: uuid(1),
                now: now
            )
        }

        #expect(outcomes.dropFirst().allSatisfy { $0 == outcomes[0] })
        guard case let .ready(proposal) = outcomes[0] else {
            Issue.record("Expected a review-ready selected-input draft")
            return
        }
        #expect(proposal.draft == .init(title: "Pack passport", kind: .task, notes: ["Bring adapter"]))
        #expect(proposal.reviewProposal.exactTargets == [selectedTarget])
        #expect(proposal.reviewProposal.visibleEffect == .createReviewedMinderDraft)
        #expect(proposal.reviewProposal.choices.contains(.saveMinderDraft))
    }

    @Test func exactTaskAndCommitmentBindWithoutTitleLookup() {
        let task = PlanningTaskReference(exactTarget: taskTarget, evidenceSignature: "task-v1")
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")

        let outcome = PlanningProposalEngine.taskLink(task: task, commitment: commitment, proposalID: uuid(2), now: now)

        guard case let .ready(candidate) = outcome else {
            Issue.record("Expected an exact task link candidate")
            return
        }
        #expect(candidate.exactTaskTarget == taskTarget)
        #expect(candidate.exactCommitmentTarget == commitmentTarget)
        #expect(candidate.reviewProposal.exactTargets == [taskTarget, commitmentTarget])
        #expect(candidate.reviewProposal.visibleEffect == .linkMinderOwnedTask)
        #expect(candidate.reviewProposal.scope == .exactTargetsOnly)
    }

    @Test func malformedInputAndNonTaskBindingsRemainUnresolved() {
        let malformed = PlanningProposalEngine.draft(
            from: .init(text: "- Pack passport", origin: .pasted),
            exactTarget: selectedTarget,
            evidenceSignature: "input-v1",
            proposalID: uuid(3),
            now: now
        )
        let invalidTask = PlanningTaskReference(exactTarget: ExactTargetIdentity(kind: .minderActivity, opaqueID: "same title"), evidenceSignature: "task-v1")
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")

        #expect(malformed == .unresolved(.malformedInput))
        #expect(PlanningProposalEngine.taskLink(task: invalidTask, commitment: commitment, proposalID: uuid(4), now: now) == .unresolved(.targetIsNotTask))
    }

    @Test func blankEvidenceSignaturesKeepTaskAndCommitmentLinksUnresolved() {
        let validTask = PlanningTaskReference(exactTarget: taskTarget, evidenceSignature: "task-v1")
        let validCommitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")
        let blankTaskSignature = PlanningTaskReference(exactTarget: taskTarget, evidenceSignature: " \n ")
        let blankCommitmentSignature = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "\t", reviewedActivityKind: "school")

        #expect(PlanningProposalEngine.taskLink(task: blankTaskSignature, commitment: validCommitment, proposalID: uuid(5), now: now) == .unresolved(.exactTargetMissing))
        #expect(PlanningProposalEngine.taskLink(task: validTask, commitment: blankCommitmentSignature, proposalID: uuid(6), now: now) == .unresolved(.exactTargetMissing))
    }

    @Test func routineCandidateRequiresTheExactReviewedActivityKindNotATitle() {
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "School")
        let matching = PlanningRoutineReference(routineID: uuid(6), activityKind: " school ")
        let mismatch = PlanningRoutineReference(routineID: uuid(7), activityKind: "travel")

        guard case let .ready(candidate) = PlanningProposalEngine.routineCandidate(routine: matching, commitment: commitment, proposalID: uuid(8), now: now) else {
            Issue.record("Expected the explicit activity-kind match")
            return
        }
        #expect(candidate.routineID == matching.routineID)
        #expect(candidate.exactCommitmentTarget == commitmentTarget)
        #expect(candidate.reviewProposal.visibleEffect == .applyMinderRoutine)
        #expect(PlanningProposalEngine.routineCandidate(routine: mismatch, commitment: commitment, proposalID: uuid(9), now: now) == .unresolved(.noExactRoutineMatch))
    }

    @Test func blankUnderlyingActivityEvidenceKeepsRoutineCandidatesUnresolved() {
        let matching = PlanningRoutineReference(routineID: uuid(10), activityKind: "school")
        let blankEvidence = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: " \n ", reviewedActivityKind: "school")

        #expect(PlanningProposalEngine.routineCandidate(routine: matching, commitment: blankEvidence, proposalID: uuid(11), now: now) == .unresolved(.exactTargetMissing))
        #expect(PlanningProposalEngine.routineCandidate(routines: [matching], commitment: blankEvidence, proposalID: uuid(12), now: now) == .unresolved(.exactTargetMissing))
    }

    @Test func ambiguousRoutineChoicesStayUnresolvedUntilThePersonSelectsOne() {
        let commitment = PlanningCommitmentReference(exactTarget: commitmentTarget, evidenceSignature: "activity-v1", reviewedActivityKind: "school")
        let routines = [
            PlanningRoutineReference(routineID: uuid(13), activityKind: "school"),
            PlanningRoutineReference(routineID: uuid(14), activityKind: "school"),
        ]

        #expect(PlanningProposalEngine.routineCandidate(routines: routines, commitment: commitment, proposalID: uuid(15), now: now) == .unresolved(.ambiguousRoutineMatch))
    }

    @Test func unavailableAssistanceAndSourceMutationAreOutsideThePlanningBoundary() {
        let missingTarget = PlanningProposalEngine.draft(
            from: .init(text: "Task: Pack passport", origin: .dictated),
            exactTarget: ExactTargetIdentity(kind: .selectedIntake, opaqueID: ""),
            evidenceSignature: "input-v1",
            proposalID: uuid(13),
            now: now
        )
        let unavailable = PlanningProposalEngine.draft(
            from: .init(text: "Task: Pack passport", origin: .dictated),
            exactTarget: selectedTarget,
            evidenceSignature: "input-v1",
            assistanceAvailable: false,
            proposalID: uuid(14),
            now: now
        )
        let activity = MinderActivity(id: uuid(15), title: "School pickup", scheduleKind: .timed, start: now, end: now.addingTimeInterval(3_600), notes: ["Original"], updatedAt: now)
        let task = MinderActivity(id: uuid(16), title: "Pack backpack", scheduleKind: .task, notes: ["Original"], updatedAt: now)
        let activityBefore = MinderActivityStore.snapshot(of: activity)
        let taskBefore = MinderActivityStore.snapshot(of: task)

        _ = PlanningExistingRecordAdapter.commitment(activity, reviewedActivityKind: "school")
        _ = PlanningExistingRecordAdapter.task(task)
        _ = PlanningProposalEngine.draft(from: .init(text: "Task: Pack passport", origin: .typed), exactTarget: selectedTarget, evidenceSignature: "input-v1", proposalID: uuid(17), now: now)

        #expect(missingTarget == .unresolved(.exactTargetMissing))
        #expect(unavailable == .unresolved(.assistanceUnavailable))
        #expect(MinderActivityStore.snapshot(of: activity) == activityBefore)
        #expect(MinderActivityStore.snapshot(of: task) == taskBefore)
    }

    @Test func titleOnlyMatchCannotSubstituteForTheSelectedExactIDs() {
        let activity = MinderActivity(id: uuid(18), title: "Same title", scheduleKind: .timed, updatedAt: now)
        let task = MinderActivity(id: uuid(19), title: "Same title", scheduleKind: .task, updatedAt: now)
        let unscheduledTask = MinderActivity(id: uuid(20), title: "Same title", scheduleKind: .unscheduled, updatedAt: now)

        let commitment = PlanningExistingRecordAdapter.commitment(activity, reviewedActivityKind: "school")
        let selectedTask = PlanningExistingRecordAdapter.task(task)

        #expect(commitment?.exactTarget == .init(kind: .minderActivity, opaqueID: activity.id.uuidString))
        #expect(selectedTask?.exactTarget == .init(kind: .minderTask, opaqueID: task.id.uuidString))
        guard let commitment, let selectedTask,
              case let .ready(candidate) = PlanningProposalEngine.taskLink(task: selectedTask, commitment: commitment, proposalID: uuid(21), now: now) else {
            Issue.record("Expected exact IDs, not the shared title, to bind the link")
            return
        }
        #expect(candidate.reviewProposal.exactTargets == [selectedTask.exactTarget, commitment.exactTarget])
        #expect(candidate.reviewProposal.exactTargets.allSatisfy { $0.opaqueID != "Same title" })
        #expect(PlanningExistingRecordAdapter.task(unscheduledTask) == nil)
        #expect(PlanningExistingRecordAdapter.commitment(activity, reviewedActivityKind: "") == nil)
    }

    private func uuid(_ value: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, value))
    }
}
