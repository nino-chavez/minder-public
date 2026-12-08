import Foundation

enum IntelligenceReviewProposalValidator {
    static func validateBase(
        proposal: IntelligenceReviewProposal,
        decision: IntelligenceReviewDecision,
        currentTarget: IntelligenceReviewTarget?,
        currentEvidenceSignature: String
    ) -> Result<Void, IntelligenceReviewRejection> {
        guard case .cancel = decision else {
            guard proposal.readiness == .ready else { return .failure(.notReady) }
            guard !proposal.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.missingEvidenceSignature)
            }
            guard let currentTarget else { return .failure(.targetMissing) }
            guard currentTarget == proposal.target else { return .failure(.targetChanged) }
            guard currentEvidenceSignature == proposal.evidenceSignature else { return .failure(.evidenceChanged) }
            if case let .choose(choice) = decision,
               !proposal.offeredChoices.contains(choice) {
                return .failure(.choiceNotOffered)
            }
            return .success(())
        }
        return .success(())
    }

    static func validateEffect(
        proposal: IntelligenceReviewProposal,
        choice: IntelligenceReviewChoice,
        resolution: IntelligenceReviewEffectResolution
    ) -> Result<IntelligenceReviewLocalEffectSnapshot, IntelligenceReviewRejection> {
        guard choice == .applyMinderChange else { return .failure(.sourceWriteAttempt) }
        guard proposal.localEffectProposalID != nil else { return .failure(.missingMinderOwnedEffect) }
        switch resolution {
        case let .ready(snapshot):
            guard snapshot.target == proposal.target else { return .failure(.effectTargetChanged) }
            guard snapshot.evidenceSignature == proposal.evidenceSignature else { return .failure(.effectEvidenceChanged) }
            guard snapshot.targetVersion == proposal.target.version else { return .failure(.effectTargetVersionChanged) }
            guard snapshot.allowedChoice == choice else { return .failure(.effectChoiceNotAllowed) }
            guard snapshot.currentValue != snapshot.proposedValue else { return .failure(.effectCurrentValueChanged) }
            return .success(snapshot)
        case .missing: return .failure(.missingMinderOwnedEffect)
        case .targetChanged: return .failure(.effectTargetChanged)
        case .evidenceChanged: return .failure(.effectEvidenceChanged)
        case .targetVersionChanged: return .failure(.effectTargetVersionChanged)
        case .currentValueChanged: return .failure(.effectCurrentValueChanged)
        case .choiceNotAllowed: return .failure(.effectChoiceNotAllowed)
        }
    }
}
