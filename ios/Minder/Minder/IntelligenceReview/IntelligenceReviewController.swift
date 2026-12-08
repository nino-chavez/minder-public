import Foundation
import Observation

@MainActor
@Observable
final class IntelligenceReviewController {
    let proposal: IntelligenceReviewProposal
    private let coordinator: IntelligenceReviewCoordinator
    private let onReturnFocus: () -> Void
    private(set) var outcome: IntelligenceReviewDecisionOutcome?

    var isActionable: Bool { proposal.readiness == .ready }

    init(
        proposal: IntelligenceReviewProposal,
        coordinator: IntelligenceReviewCoordinator,
        onReturnFocus: @escaping () -> Void = {}
    ) {
        self.proposal = proposal
        self.coordinator = coordinator
        self.onReturnFocus = onReturnFocus
    }

    func choose(_ choice: IntelligenceReviewChoice, idempotencyKey: UUID = UUID(), now: Date = .now) {
        submit(.choose(choice), idempotencyKey: idempotencyKey, now: now)
    }

    func deferProposal(idempotencyKey: UUID = UUID(), now: Date = .now) {
        submit(.deferred, idempotencyKey: idempotencyKey, now: now)
    }

    func dismissProposal(idempotencyKey: UUID = UUID(), now: Date = .now) {
        submit(.dismiss, idempotencyKey: idempotencyKey, now: now)
    }

    func cancel() {
        outcome = coordinator.decide(.init(
            idempotencyKey: UUID(),
            proposal: proposal,
            decision: .cancel,
            decidedAt: .now
        ))
        returnFocus()
    }

    func returnFocus() {
        onReturnFocus()
    }

    private func submit(_ decision: IntelligenceReviewDecision, idempotencyKey: UUID, now: Date) {
        outcome = coordinator.decide(.init(
            idempotencyKey: idempotencyKey,
            proposal: proposal,
            decision: decision,
            decidedAt: now
        ))
    }
}
