import Foundation
import Testing
@testable import Minder

@MainActor
struct IntelligenceReviewFoundationTests {
    private let now = Date(timeIntervalSince1970: 1_800_100_000)

    @Test func appliesOnlyCurrentAuthoritativeOpaqueEffect() throws {
        let state = currentState()
        let effectID = UUID()
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: effectID, target: try #require(state.target), evidence: state.evidence)))
        let store = InMemoryIntelligenceReviewTransactionStore()
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
        guard case let .applied(receipt) = coordinator(state, store, resolver).decide(command(proposal, .choose(.applyMinderChange))) else {
            Issue.record("Expected current local application")
            return
        }
        #expect(receipt.localEffectID == effectID)
        #expect(store.localEffect(id: effectID)?.currentValue == .hiddenToday)
        #expect(store.audits[receipt.receiptID]?.targetOpaqueID == receipt.targetOpaqueID)
    }

    @Test func baseExactTargetAndEvidenceChangesNeverApply() throws {
        let state = currentState()
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: UUID(), target: try #require(state.target), evidence: state.evidence)))
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
        state.target = nil
        #expect(coordinator(state, .init(), resolver).decide(command(proposal, .choose(.applyMinderChange))) == .rejected(.targetMissing))
        state.target = .init(identity: .minderActivity(UUID()), version: "other")
        #expect(coordinator(state, .init(), resolver).decide(command(proposal, .choose(.applyMinderChange))) == .rejected(.targetChanged))
        state.target = proposal.target
        state.evidence = "changed"
        #expect(coordinator(state, .init(), resolver).decide(command(proposal, .choose(.applyMinderChange))) == .rejected(.evidenceChanged))
    }

    @Test func effectResolverBindsEveryAuthoritativeActionFact() throws {
        let state = currentState()
        let target = try #require(state.target)
        let proposalID = UUID()
        let proposal = makeProposal(target: target, evidence: state.evidence, effectProposalID: proposalID)
        let otherTarget = IntelligenceReviewTarget(identity: .minderActivity(UUID()), version: "revision-1")
        let cases: [(IntelligenceReviewLocalEffectSnapshot, IntelligenceReviewRejection)] = [
            (effectSnapshot(id: UUID(), target: otherTarget, evidence: state.evidence), .effectTargetChanged),
            (effectSnapshot(id: UUID(), target: target, evidence: "wrong-evidence"), .effectEvidenceChanged),
            (.init(effectID: UUID(), target: target, evidenceSignature: state.evidence, targetVersion: "wrong-version", currentValue: .priority, proposedValue: .hiddenToday, allowedChoice: .applyMinderChange), .effectTargetVersionChanged),
            (effectSnapshot(id: UUID(), target: target, evidence: state.evidence, current: .priority, proposed: .priority), .effectCurrentValueChanged),
            (.init(effectID: UUID(), target: target, evidenceSignature: state.evidence, targetVersion: target.version, currentValue: .priority, proposedValue: .hiddenToday, allowedChoice: .keepSeparate), .effectChoiceNotAllowed),
        ]
        for (snapshot, expected) in cases {
            let resolver = ReviewEffectResolver(.ready(snapshot), proposalID: proposalID)
            #expect(coordinator(state, .init(), resolver).decide(command(proposal, .choose(.applyMinderChange))) == .rejected(expected))
        }
    }

    @Test func unofferedAndMissingEffectRequestsNeverApply() throws {
        let state = currentState()
        let target = try #require(state.target)
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: UUID(), target: target, evidence: state.evidence)))
        let unoffered = makeProposal(target: target, evidence: state.evidence, offered: [.keepSeparate], effectProposalID: resolver.proposalID)
        #expect(coordinator(state, .init(), resolver).decide(command(unoffered, .choose(.applyMinderChange))) == .rejected(.choiceNotOffered))
        let missing = makeProposal(target: target, evidence: state.evidence)
        #expect(coordinator(state, .init(), resolver).decide(command(missing, .choose(.applyMinderChange))) == .rejected(.missingMinderOwnedEffect))
    }

    @Test func atomicallyFaultsAtEveryStageWithoutStrandingState() throws {
        let state = currentState()
        for stage in InMemoryIntelligenceReviewFaultStage.allCases {
            let store = InMemoryIntelligenceReviewTransactionStore()
            store.failAfterStage = stage
            let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: UUID(), target: try #require(state.target), evidence: state.evidence)))
            let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
            #expect(coordinator(state, store, resolver).decide(command(proposal, .choose(.applyMinderChange))) == .rejected(.persistenceFailed))
            #expect(store.receipts.isEmpty)
        #expect(store.audits.isEmpty)
        #expect(store.localEffects.isEmpty)
        }
    }

    @Test func idempotentRetryReturnsSameResultAndAllFingerprintCollisionsAreRejected() throws {
        let state = currentState()
        let store = InMemoryIntelligenceReviewTransactionStore()
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: UUID(), target: try #require(state.target), evidence: state.evidence)))
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
        let key = UUID()
        let review = coordinator(state, store, resolver)
        let first = review.decide(command(proposal, .choose(.applyMinderChange), key: key))
        let retry = review.decide(command(proposal, .choose(.applyMinderChange), key: key))
        #expect(first == retry)
        #expect(store.receipts.count == 1)
        let variants = [
            command(proposal, .dismiss, key: key),
            command(makeProposal(target: proposal.target, evidence: "other-evidence", effectProposalID: resolver.proposalID), .choose(.applyMinderChange), key: key),
            command(makeProposal(target: .init(identity: .minderActivity(UUID()), version: "other"), evidence: state.evidence, effectProposalID: resolver.proposalID), .choose(.applyMinderChange), key: key),
            command(.init(proposalID: UUID(), target: proposal.target, evidenceSignature: state.evidence, readiness: .ready, presentation: proposal.presentation, offeredChoices: proposal.offeredChoices, localEffectProposalID: resolver.proposalID), .choose(.applyMinderChange), key: key),
            command(makeProposal(target: proposal.target, evidence: state.evidence, effectProposalID: UUID()), .choose(.applyMinderChange), key: key),
        ]
        for variant in variants {
            #expect(review.decide(variant) == .rejected(.idempotencyCollision))
        }
    }

    @Test func deferDismissCancelAndNonreadyActionsHaveDifferentMeaning() throws {
        let state = currentState()
        let resolver = ReviewEffectResolver(.missing)
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence)
        let review = coordinator(state, .init(), resolver)
        guard case let .deferred(deferred) = review.decide(command(proposal, .deferred)),
              case let .dismissed(dismissed) = review.decide(command(proposal, .dismiss)),
              review.decide(command(proposal, .cancel)) == .cancelled else {
            Issue.record("Expected separate decision outcomes")
            return
        }
        #expect(deferred.decision == .deferred)
        #expect(dismissed.decision == .dismissed)
        let nonready = makeProposal(target: proposal.target, evidence: state.evidence, readiness: .needsMoreInformation)
        let controller = IntelligenceReviewController(proposal: nonready, coordinator: review)
        #expect(!controller.isActionable)
        #expect(review.decide(command(nonready, .dismiss)) == .rejected(.notReady))
    }

    @Test func undoRequiresAuthoritativeReceiptEffectAndSnapshotAndDerivesRestoreValue() throws {
        let state = currentState()
        let store = InMemoryIntelligenceReviewTransactionStore()
        let effectID = UUID()
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: effectID, target: try #require(state.target), evidence: state.evidence)))
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
        let review = coordinator(state, store, resolver)
        guard case let .applied(receipt) = review.decide(command(proposal, .choose(.applyMinderChange))),
              let undo = review.makeUndoCommand(for: receipt) else {
            Issue.record("Expected authoritative Undo")
            return
        }
        let forgedReceipt = IntelligenceReviewUndoCommand(receiptID: UUID(), localEffectID: undo.localEffectID, target: undo.target, expectedCurrentVersion: undo.expectedCurrentVersion, evidenceSignature: undo.evidenceSignature)
        let wrongEffect = IntelligenceReviewUndoCommand(receiptID: undo.receiptID, localEffectID: UUID(), target: undo.target, expectedCurrentVersion: undo.expectedCurrentVersion, evidenceSignature: undo.evidenceSignature)
        let forgedProof = IntelligenceReviewUndoCommand(receiptID: undo.receiptID, localEffectID: undo.localEffectID, target: undo.target, expectedCurrentVersion: undo.expectedCurrentVersion, evidenceSignature: "forged")
        #expect(!review.undo(forgedReceipt))
        #expect(!review.undo(wrongEffect))
        #expect(!review.undo(forgedProof))
        #expect(!Mirror(reflecting: undo).children.compactMap(\.label).contains("restoreValue"))
        #expect(review.undo(undo))
        #expect(store.localEffect(id: effectID)?.currentValue == .priority)
        #expect(!review.undo(undo))
    }

    @Test func typedPresentationCannotCarryExcludedPrivateSourceContent() throws {
        let presentation = IntelligenceReviewPresentation(
            why: .overlappingCommitments,
            evidence: .exactOccurrence,
            visibleEffect: .adjustLocalAttention,
            scope: .exactTargetOnly,
            uncertainty: .sourceMayRefresh
        )
        let rendered = [presentation.why.text, presentation.evidence.text, presentation.visibleEffect.text, presentation.scope.text, presentation.uncertainty?.text ?? ""].joined(separator: " ")
        #expect(!rendered.contains("Private Family Calendar"))
        #expect(!rendered.contains("provider-event-123"))
        #expect(!rendered.contains("private note"))
    }

    @Test func importedTargetOnlyProducesMinderOwnedLocalEffectAndFocusReturns() throws {
        let state = currentState(imported: true)
        let effectID = UUID()
        let resolver = ReviewEffectResolver(.ready(effectSnapshot(id: effectID, target: try #require(state.target), evidence: state.evidence)))
        let store = InMemoryIntelligenceReviewTransactionStore()
        let proposal = makeProposal(target: try #require(state.target), evidence: state.evidence, effectProposalID: resolver.proposalID)
        guard case let .applied(receipt) = coordinator(state, store, resolver).decide(command(proposal, .choose(.applyMinderChange))) else {
            Issue.record("Expected local-only effect")
            return
        }
        #expect(receipt.targetKind == "importedActivity")
        #expect(store.localEffect(id: effectID)?.currentValue == .hiddenToday)
        var focusReturns = 0
        let controller = IntelligenceReviewController(proposal: proposal, coordinator: coordinator(state, store, resolver), onReturnFocus: { focusReturns += 1 })
        controller.cancel()
        controller.returnFocus()
        #expect(focusReturns == 2)
    }

    private func currentState(imported: Bool = false) -> ReviewCurrentState {
        let identity: AssistantExactTargetIdentity = imported
            ? .importedActivity(.init(calendarIdentifier: "family", sourceEventIdentifier: "event", occurrenceStart: now))
            : .minderActivity(UUID(uuidString: "99999999-9999-9999-9999-999999999999")!)
        return .init(target: .init(identity: identity, version: "revision-1"), evidence: "evidence-v1")
    }

    private func effectSnapshot(id: UUID, target: IntelligenceReviewTarget, evidence: String, current: IntelligenceReviewLocalValue = .priority, proposed: IntelligenceReviewLocalValue = .hiddenToday) -> IntelligenceReviewLocalEffectSnapshot {
        .init(effectID: id, target: target, evidenceSignature: evidence, targetVersion: target.version, currentValue: current, proposedValue: proposed, allowedChoice: .applyMinderChange)
    }

    private func coordinator(_ state: ReviewCurrentState, _ store: InMemoryIntelligenceReviewTransactionStore, _ resolver: ReviewEffectResolver) -> IntelligenceReviewCoordinator {
        .init(store: store, resolveCurrentTarget: { state.target }, resolveCurrentEvidenceSignature: { state.evidence }, effectResolver: resolver)
    }

    private func makeProposal(target: IntelligenceReviewTarget, evidence: String, readiness: IntelligenceReviewReadiness = .ready, offered: Set<IntelligenceReviewChoice> = Set(IntelligenceReviewChoice.allCases), effectProposalID: UUID? = nil) -> IntelligenceReviewProposal {
        .init(target: target, evidenceSignature: evidence, readiness: readiness, presentation: .init(why: .overlappingCommitments, evidence: .exactOccurrence, visibleEffect: .adjustLocalAttention, scope: .exactTargetOnly, uncertainty: .sourceMayRefresh), offeredChoices: offered, localEffectProposalID: effectProposalID)
    }

    private func command(_ proposal: IntelligenceReviewProposal, _ decision: IntelligenceReviewDecision, key: UUID = UUID()) -> IntelligenceReviewTransactionCommand {
        .init(idempotencyKey: key, proposal: proposal, decision: decision, decidedAt: now)
    }
}

@MainActor
private final class ReviewCurrentState {
    var target: IntelligenceReviewTarget?
    var evidence: String
    init(target: IntelligenceReviewTarget?, evidence: String) { self.target = target; self.evidence = evidence }
}

private final class ReviewEffectResolver: IntelligenceReviewLocalEffectResolving {
    let proposalID: UUID
    var resolution: IntelligenceReviewEffectResolution
    init(_ resolution: IntelligenceReviewEffectResolution, proposalID: UUID = UUID()) { self.resolution = resolution; self.proposalID = proposalID }
    func resolve(effectProposalID: UUID) -> IntelligenceReviewEffectResolution {
        effectProposalID == proposalID ? resolution : .missing
    }
}
