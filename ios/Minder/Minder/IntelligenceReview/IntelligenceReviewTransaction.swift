import CryptoKit
import Foundation

struct IntelligenceReviewTransactionCommand: Equatable {
    let idempotencyKey: UUID
    let proposal: IntelligenceReviewProposal
    let decision: IntelligenceReviewDecision
    let decidedAt: Date

    var fingerprint: String {
        let decisionPart: String
        switch decision {
        case let .choose(choice): decisionPart = "choose:\(choice.rawValue)"
        case .deferred: decisionPart = "deferred"
        case .dismiss: decisionPart = "dismiss"
        case .cancel: decisionPart = "cancel"
        }
        let pieces = [
            proposal.proposalID.uuidString,
            proposal.target.auditKind,
            proposal.target.auditOpaqueID,
            proposal.target.version,
            proposal.evidenceSignature,
            proposal.localEffectProposalID?.uuidString ?? "none",
            decisionPart,
        ]
        let canonical = pieces.map { "\($0.utf8.count):\($0)" }.joined(separator: "\u{1F}")
        let digest = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        return "intelligence-review-v1:\(digest)"
    }
}

struct IntelligenceReviewAuditRecord: Equatable {
    let receiptID: UUID
    let idempotencyKey: UUID
    let commandFingerprint: String
    let targetKind: String
    let targetOpaqueID: String
    let decision: IntelligenceReviewDecisionKind
    let decidedAt: Date
}

struct IntelligenceReviewAtomicTransaction: Equatable {
    let receipt: IntelligenceReviewDecisionReceipt
    let audit: IntelligenceReviewAuditRecord
    let localEffect: IntelligenceReviewLocalEffect?
}

protocol IntelligenceReviewTransactionPersisting {
    func receipt(for idempotencyKey: UUID) -> IntelligenceReviewDecisionReceipt?
    func appliedReceipt(id: UUID) -> IntelligenceReviewDecisionReceipt?
    func performAtomically(_ transaction: IntelligenceReviewAtomicTransaction) throws
    func localEffect(id: UUID) -> IntelligenceReviewLocalEffect?
    func undoAtomically(_ command: IntelligenceReviewUndoCommand) throws -> Bool
}

/// A local, Minder-owned effect state. There is no source record identity or
/// arbitrary text field, so source changes are unrepresentable here.
struct IntelligenceReviewLocalEffect: Equatable {
    let id: UUID
    let currentValue: IntelligenceReviewLocalValue
    let previousValue: IntelligenceReviewLocalValue
    let version: Int
    let target: IntelligenceReviewTarget
    let evidenceSignature: String
}

enum IntelligenceReviewTransactionError: Error, Equatable {
    case persistenceFailed
}

enum InMemoryIntelligenceReviewFaultStage: CaseIterable {
    case afterReceiptStage
    case afterAuditStage
    case afterEffectStage
}

/// Deterministic test implementation. It stages all data in copies and swaps
/// them only after every stage completes, so injected faults cannot strand any
/// receipt, audit, or local effect.
final class InMemoryIntelligenceReviewTransactionStore: IntelligenceReviewTransactionPersisting {
    private(set) var receipts: [UUID: IntelligenceReviewDecisionReceipt] = [:]
    private(set) var audits: [UUID: IntelligenceReviewAuditRecord] = [:]
    private(set) var localEffects: [UUID: IntelligenceReviewLocalEffect] = [:]
    var failAfterStage: InMemoryIntelligenceReviewFaultStage?

    func receipt(for idempotencyKey: UUID) -> IntelligenceReviewDecisionReceipt? {
        receipts[idempotencyKey]
    }

    func appliedReceipt(id: UUID) -> IntelligenceReviewDecisionReceipt? {
        receipts.values.first { $0.receiptID == id && $0.decision == .applied }
    }

    func performAtomically(_ transaction: IntelligenceReviewAtomicTransaction) throws {
        var stagedReceipts = receipts
        var stagedAudits = audits
        var stagedEffects = localEffects
        stagedReceipts[transaction.receipt.idempotencyKey] = transaction.receipt
        if failAfterStage == .afterReceiptStage { throw IntelligenceReviewTransactionError.persistenceFailed }
        stagedAudits[transaction.audit.receiptID] = transaction.audit
        if failAfterStage == .afterAuditStage { throw IntelligenceReviewTransactionError.persistenceFailed }
        if let effect = transaction.localEffect { stagedEffects[effect.id] = effect }
        if failAfterStage == .afterEffectStage { throw IntelligenceReviewTransactionError.persistenceFailed }
        receipts = stagedReceipts
        audits = stagedAudits
        localEffects = stagedEffects
    }

    func localEffect(id: UUID) -> IntelligenceReviewLocalEffect? { localEffects[id] }

    func undoAtomically(_ command: IntelligenceReviewUndoCommand) throws -> Bool {
        guard let receipt = appliedReceipt(id: command.receiptID),
              receipt.localEffectID == command.localEffectID,
              receipt.targetKind == command.target.auditKind,
              receipt.targetOpaqueID == command.target.auditOpaqueID,
              receipt.targetVersion == command.target.version,
              receipt.evidenceSignature == command.evidenceSignature,
              let effect = localEffects[command.localEffectID],
              effect.target == command.target,
              effect.version == command.expectedCurrentVersion,
              effect.evidenceSignature == command.evidenceSignature else {
            return false
        }
        var stagedEffects = localEffects
        stagedEffects[effect.id] = .init(
            id: effect.id,
            currentValue: effect.previousValue,
            previousValue: effect.currentValue,
            version: effect.version + 1,
            target: effect.target,
            evidenceSignature: effect.evidenceSignature
        )
        if failAfterStage == .afterEffectStage { throw IntelligenceReviewTransactionError.persistenceFailed }
        localEffects = stagedEffects
        return true
    }
}
