import Foundation

/// Revalidates the exact current record and resolves opaque app-owned local
/// effect facts immediately before one atomic local transaction.
final class IntelligenceReviewCoordinator {
    private let store: any IntelligenceReviewTransactionPersisting
    private let resolveCurrentTarget: () -> IntelligenceReviewTarget?
    private let resolveCurrentEvidenceSignature: () -> String
    private let effectResolver: any IntelligenceReviewLocalEffectResolving

    init(
        store: any IntelligenceReviewTransactionPersisting,
        resolveCurrentTarget: @escaping () -> IntelligenceReviewTarget?,
        resolveCurrentEvidenceSignature: @escaping () -> String,
        effectResolver: any IntelligenceReviewLocalEffectResolving
    ) {
        self.store = store
        self.resolveCurrentTarget = resolveCurrentTarget
        self.resolveCurrentEvidenceSignature = resolveCurrentEvidenceSignature
        self.effectResolver = effectResolver
    }

    func decide(_ command: IntelligenceReviewTransactionCommand) -> IntelligenceReviewDecisionOutcome {
        if case .cancel = command.decision { return .cancelled }
        if let existing = store.receipt(for: command.idempotencyKey) {
            guard existing.commandFingerprint == command.fingerprint else { return .rejected(.idempotencyCollision) }
            return outcome(for: existing)
        }
        switch IntelligenceReviewProposalValidator.validateBase(
            proposal: command.proposal,
            decision: command.decision,
            currentTarget: resolveCurrentTarget(),
            currentEvidenceSignature: resolveCurrentEvidenceSignature()
        ) {
        case let .failure(rejection): return .rejected(rejection)
        case .success: break
        }

        let effect: IntelligenceReviewLocalEffect?
        if case let .choose(choice) = command.decision, choice == .applyMinderChange {
            guard let effectProposalID = command.proposal.localEffectProposalID else {
                return .rejected(.missingMinderOwnedEffect)
            }
            switch IntelligenceReviewProposalValidator.validateEffect(
                proposal: command.proposal,
                choice: choice,
                resolution: effectResolver.resolve(effectProposalID: effectProposalID)
            ) {
            case let .failure(rejection): return .rejected(rejection)
            case let .success(snapshot):
                effect = .init(
                    id: snapshot.effectID,
                    currentValue: snapshot.proposedValue,
                    previousValue: snapshot.currentValue,
                    version: 1,
                    target: snapshot.target,
                    evidenceSignature: snapshot.evidenceSignature
                )
            }
        } else {
            effect = nil
        }

        let receipt = makeReceipt(for: command, localEffectID: effect?.id)
        let audit = IntelligenceReviewAuditRecord(
            receiptID: receipt.receiptID,
            idempotencyKey: receipt.idempotencyKey,
            commandFingerprint: receipt.commandFingerprint,
            targetKind: receipt.targetKind,
            targetOpaqueID: receipt.targetOpaqueID,
            decision: receipt.decision,
            decidedAt: receipt.decidedAt
        )
        do {
            try store.performAtomically(.init(receipt: receipt, audit: audit, localEffect: effect))
            return outcome(for: receipt)
        } catch {
            return .rejected(.persistenceFailed)
        }
    }

    func makeUndoCommand(for receipt: IntelligenceReviewDecisionReceipt) -> IntelligenceReviewUndoCommand? {
        guard let authoritativeReceipt = store.appliedReceipt(id: receipt.receiptID),
              authoritativeReceipt == receipt,
              let effectID = authoritativeReceipt.localEffectID,
              let effect = store.localEffect(id: effectID) else { return nil }
        return .init(
            receiptID: authoritativeReceipt.receiptID,
            localEffectID: effect.id,
            target: effect.target,
            expectedCurrentVersion: effect.version,
            evidenceSignature: effect.evidenceSignature
        )
    }

    func undo(_ command: IntelligenceReviewUndoCommand) -> Bool {
        guard resolveCurrentTarget() == command.target,
              resolveCurrentEvidenceSignature() == command.evidenceSignature else { return false }
        do {
            return try store.undoAtomically(command)
        } catch {
            return false
        }
    }

    private func makeReceipt(
        for command: IntelligenceReviewTransactionCommand,
        localEffectID: UUID?
    ) -> IntelligenceReviewDecisionReceipt {
        let decision: IntelligenceReviewDecisionKind
        switch command.decision {
        case .deferred: decision = .deferred
        case .dismiss: decision = .dismissed
        case let .choose(choice):
            switch choice {
            case .applyMinderChange: decision = .applied
            case .keepSeparate: decision = .keptSeparate
            case .correct: decision = .correctionRequested
            }
        case .cancel: preconditionFailure("Cancellation has no durable receipt")
        }
        return .init(
            receiptID: UUID(),
            idempotencyKey: command.idempotencyKey,
            proposalID: command.proposal.proposalID,
            targetKind: command.proposal.target.auditKind,
            targetOpaqueID: command.proposal.target.auditOpaqueID,
            targetVersion: command.proposal.target.version,
            evidenceSignature: command.proposal.evidenceSignature,
            commandFingerprint: command.fingerprint,
            decision: decision,
            localEffectID: localEffectID,
            decidedAt: command.decidedAt
        )
    }

    private func outcome(for receipt: IntelligenceReviewDecisionReceipt) -> IntelligenceReviewDecisionOutcome {
        switch receipt.decision {
        case .applied, .keptSeparate, .correctionRequested: .applied(receipt)
        case .deferred: .deferred(receipt)
        case .dismissed: .dismissed(receipt)
        }
    }
}
