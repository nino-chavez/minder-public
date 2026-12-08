import Foundation

/// Validates a bounded, app-owned authority snapshot before emitting an
/// in-app open or review request. It does not save, schedule, send, mutate a
/// source, select a Day view, or create an alert.
public struct TrustedDayIntentAuthorityResolver: Sendable {
    public let flags: TrustedDayFeatureFlags
    public let dayViews: [DayView]
    public let reviewProposals: [ReviewProposal]
    public let currentLeavePlans: [TrustedDayCurrentLeavePlan]
    public let now: Date

    public init(
        flags: TrustedDayFeatureFlags,
        dayViews: [DayView],
        reviewProposals: [ReviewProposal],
        currentLeavePlans: [TrustedDayCurrentLeavePlan],
        now: Date
    ) {
        self.flags = flags
        self.dayViews = dayViews
        self.reviewProposals = reviewProposals
        self.currentLeavePlans = currentLeavePlans
        self.now = now
    }

    public func openToday() throws -> TrustedDayIntentRequest {
        try requireEnabled()
        return .openToday
    }

    public func openNamedDayView(_ target: TrustedDayNamedDayViewTarget) throws -> TrustedDayIntentRequest {
        try requireEnabled()
        guard target.contractVersion == .current else { throw TrustedDayIntentRejection.invalidDayView }
        let sameName = dayViews.filter { $0.name == target.name }
        guard !sameName.isEmpty else { throw TrustedDayIntentRejection.missingDayView }
        guard sameName.count == 1 else { throw TrustedDayIntentRejection.ambiguousDayViewName }
        guard let exactView = sameName.first,
              exactView.id == target.id,
              exactView.membership == target.membership,
              exactView.createdAt == target.createdAt,
              exactView.updatedAt == target.updatedAt,
              exactView.contractVersion == .current else {
            throw TrustedDayIntentRejection.dayViewDoesNotMatchExactTarget
        }
        do {
            try TrustedDayContractValidator.validate(exactView)
        } catch {
            throw TrustedDayIntentRejection.invalidDayView
        }
        return .openNamedDayView(target)
    }

    public func returnToAllSources() throws -> TrustedDayIntentRequest {
        try requireEnabled()
        let allSources = dayViews.filter { $0.kind == .builtInAllSources }
        guard allSources.count == 1, let view = allSources.first, view.id == DayViewStore.allSourcesViewID else {
            throw TrustedDayIntentRejection.missingDayView
        }
        do {
            try TrustedDayContractValidator.validate(view)
        } catch {
            throw TrustedDayIntentRejection.invalidDayView
        }
        return .returnToAllSources
    }

    public func startReviewedDraft(_ target: TrustedDayReviewedDraftTarget) throws -> TrustedDayIntentRequest {
        let proposal = try currentProposal(for: target.review)
        guard proposal.visibleEffect == .createReviewedMinderDraft,
              proposal.choices.contains(.saveMinderDraft) else {
            throw TrustedDayIntentRejection.reviewedDraftIsNotOffered
        }
        return .startReviewedDraft(target)
    }

    public func openNextExactReview(_ target: TrustedDayExactReviewTarget) throws -> TrustedDayIntentRequest {
        _ = try currentProposal(for: target)
        return .openNextExactReview(target)
    }

    public func showCurrentLeavePlan(_ target: TrustedDayLeavePlanTarget) throws -> TrustedDayIntentRequest {
        try requireEnabled()
        let matches = currentLeavePlans.filter { $0.id == target.id }
        guard !matches.isEmpty else { throw TrustedDayIntentRejection.missingLeavePlan }
        guard matches.count == 1, let plan = matches.first else {
            throw TrustedDayIntentRejection.ambiguousLeavePlan
        }
        guard target.contractVersion == .current,
              plan.contractVersion == .current,
              !target.exactTarget.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              plan.exactTarget == target.exactTarget else {
            throw TrustedDayIntentRejection.leavePlanTargetMismatch
        }
        guard !plan.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !plan.evidenceIDs.isEmpty else {
            throw TrustedDayIntentRejection.leavePlanMissingEvidence
        }
        guard plan.generatedAt <= now, plan.expiresAt > now else {
            throw TrustedDayIntentRejection.leavePlanIsStale
        }
        return .showCurrentLeavePlan(plan)
    }

    private func currentProposal(for target: TrustedDayExactReviewTarget) throws -> ReviewProposal {
        try requireEnabled()
        guard let proposal = reviewProposals.first(where: { $0.id == target.proposalID }) else {
            throw TrustedDayIntentRejection.missingReviewProposal
        }
        guard proposal.state == .readyForReview,
              proposal.expiresAt.map({ $0 > now }) ?? true else {
            throw TrustedDayIntentRejection.reviewProposalIsNotCurrent
        }
        guard proposal.exactTargets.count == 1,
              proposal.exactTargets.first == target.exactTarget,
              proposal.evidenceSignature == target.evidenceSignature else {
            throw TrustedDayIntentRejection.reviewProposalTargetMismatch
        }
        return proposal
    }

    private func requireEnabled() throws {
        guard flags.systemSurfacesEnabled else {
            throw TrustedDayIntentRejection.featureDisabled
        }
    }
}

/// Compatibility name for deterministic tests that supply their own snapshot.
/// Production code must resolve only a snapshot published by the app runtime.
public typealias TrustedDayIntentFixtureValidator = TrustedDayIntentAuthorityResolver
