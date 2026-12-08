import Foundation
import Testing
@testable import Minder

struct TrustedDayIntentTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func featureOffRejectsEverySystemSurfaceBeforeRouting() {
        let router = TrustedDayIntentFixtureValidator(flags: .init(), dayViews: [dayView(), allSourcesView()], reviewProposals: [draftProposal()], currentLeavePlans: [leavePlan()], now: now)
        let review = reviewTarget()
        let plan = leavePlanTarget()

        #expect(throws: TrustedDayIntentRejection.featureDisabled) { try router.openToday() }
        #expect(throws: TrustedDayIntentRejection.featureDisabled) { try router.openNamedDayView(dayViewTarget()) }
        #expect(throws: TrustedDayIntentRejection.featureDisabled) { try router.startReviewedDraft(.init(review: review)) }
        #expect(throws: TrustedDayIntentRejection.featureDisabled) { try router.openNextExactReview(review) }
        #expect(throws: TrustedDayIntentRejection.featureDisabled) { try router.showCurrentLeavePlan(plan) }
    }

    @Test func namedDayViewRequiresOneMatchingNameAndStableID() throws {
        let exact = dayView()
        let enabled = TrustedDayFeatureFlags(systemSurfacesEnabled: true)
        let router = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [exact], reviewProposals: [], currentLeavePlans: [], now: now)

        #expect(try router.openNamedDayView(dayViewTarget()) == .openNamedDayView(dayViewTarget()))

        let mismatchedID = TrustedDayNamedDayViewTarget(id: .init(rawValue: uuid("BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")), name: exact.name, membership: exact.membership, createdAt: exact.createdAt, updatedAt: exact.updatedAt)
        #expect(throws: TrustedDayIntentRejection.dayViewDoesNotMatchExactTarget) { try router.openNamedDayView(mismatchedID) }

        let duplicateName = DayView(id: .init(rawValue: uuid("CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")), name: exact.name, kind: .saved, membership: .exact([.init(rawValue: "family")]), sortOrder: 1, createdAt: now, updatedAt: now)
        let ambiguousRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [exact, duplicateName], reviewProposals: [], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.ambiguousDayViewName) { try ambiguousRouter.openNamedDayView(dayViewTarget()) }
    }

    @Test func returnToAllSourcesUsesOnlyTheBuiltInExactIdentity() throws {
        let enabled = TrustedDayFeatureFlags(systemSurfacesEnabled: true)
        let valid = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [dayView(), allSourcesView()], reviewProposals: [], currentLeavePlans: [], now: now)
        #expect(try valid.returnToAllSources() == .returnToAllSources)

        let impostor = DayView(id: .init(rawValue: uuid("ABABABAB-ABAB-ABAB-ABAB-ABABABABABAB")), name: "All sources", kind: .builtInAllSources, membership: .allConfigured, sortOrder: 0, createdAt: .distantPast, updatedAt: .distantPast)
        let invalid = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [dayView(), impostor], reviewProposals: [], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.missingDayView) { try invalid.returnToAllSources() }
    }

    @Test func reviewAndDraftRequestsKeepOneExactCurrentTarget() throws {
        let enabled = TrustedDayFeatureFlags(systemSurfacesEnabled: true)
        let proposal = draftProposal()
        let target = reviewTarget()
        let router = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [proposal], currentLeavePlans: [], now: now)

        #expect(try router.openNextExactReview(target) == .openNextExactReview(target))
        #expect(try router.startReviewedDraft(.init(review: target)) == .startReviewedDraft(.init(review: target)))

        let changedSignature = TrustedDayExactReviewTarget(proposalID: target.proposalID, exactTarget: target.exactTarget, evidenceSignature: "changed")
        #expect(throws: TrustedDayIntentRejection.reviewProposalTargetMismatch) { try router.openNextExactReview(changedSignature) }

        let multiTargetProposal = ReviewProposal(id: proposal.id, candidateID: nil, exactTargets: [target.exactTarget, .init(kind: .minderTask, opaqueID: "second")], evidenceSignature: proposal.evidenceSignature, deterministicExplanation: proposal.deterministicExplanation, generationKind: .deterministic, choices: proposal.choices, visibleEffect: proposal.visibleEffect, scope: proposal.scope, hardExclusions: [], assumptions: [], uncertainty: .exact, state: .readyForReview, createdAt: now, expiresAt: nil)
        let multiTargetRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [multiTargetProposal], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.reviewProposalTargetMismatch) { try multiTargetRouter.openNextExactReview(target) }
    }

    @Test func missingStaleAndNotOfferedReviewInputsDoNotOpenAnything() {
        let enabled = TrustedDayFeatureFlags(systemSurfacesEnabled: true)
        let target = reviewTarget()
        let missing = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.missingReviewProposal) { try missing.openNextExactReview(target) }

        let expired = ReviewProposal(id: target.proposalID, candidateID: nil, exactTargets: [target.exactTarget], evidenceSignature: target.evidenceSignature, deterministicExplanation: .init(templateID: "draft.v1", evidenceIDs: []), generationKind: .deterministic, choices: [.saveMinderDraft], visibleEffect: .createReviewedMinderDraft, scope: .minderOwnedChangeOnly, hardExclusions: [], assumptions: [], uncertainty: .exact, state: .readyForReview, createdAt: now.addingTimeInterval(-100), expiresAt: now)
        let expiredRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [expired], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.reviewProposalIsNotCurrent) { try expiredRouter.openNextExactReview(target) }

        let openOnly = ReviewProposal(id: target.proposalID, candidateID: nil, exactTargets: [target.exactTarget], evidenceSignature: target.evidenceSignature, deterministicExplanation: .init(templateID: "review.v1", evidenceIDs: []), generationKind: .deterministic, choices: [.reviewSource, .cancel], visibleEffect: .noChange, scope: .exactTargetsOnly, hardExclusions: [], assumptions: [], uncertainty: .exact, state: .readyForReview, createdAt: now, expiresAt: nil)
        let openOnlyRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [openOnly], currentLeavePlans: [], now: now)
        #expect(throws: TrustedDayIntentRejection.reviewedDraftIsNotOffered) { try openOnlyRouter.startReviewedDraft(.init(review: target)) }
    }

    @Test func leavePlanTargetResolvesOneAuthoritativeCurrentPlanWithoutActionAuthority() throws {
        let enabled = TrustedDayFeatureFlags(systemSurfacesEnabled: true)
        let plan = leavePlan()
        let target = leavePlanTarget()
        let router = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [], currentLeavePlans: [plan], now: now)
        let request = try router.showCurrentLeavePlan(target)

        #expect(request == .showCurrentLeavePlan(plan))
        #expect(Mirror(reflecting: request).children.compactMap(\.label) == ["showCurrentLeavePlan"])
        #expect(Mirror(reflecting: target).children.compactMap(\.label).sorted() == ["contractVersion", "exactTarget", "id"])
        #expect(Mirror(reflecting: plan).children.compactMap(\.label).sorted() == ["contractVersion", "evidenceIDs", "evidenceSignature", "exactTarget", "expiresAt", "generatedAt", "id", "leaveBy"])

        let fakeTarget = TrustedDayLeavePlanTarget(id: .init(rawValue: uuid("11111111-1111-1111-1111-111111111111")), exactTarget: target.exactTarget)
        #expect(throws: TrustedDayIntentRejection.missingLeavePlan) { try router.showCurrentLeavePlan(fakeTarget) }

        let wrongTarget = TrustedDayLeavePlanTarget(id: plan.id, exactTarget: .init(kind: .calendarEvent, opaqueID: "flight-2"))
        #expect(throws: TrustedDayIntentRejection.leavePlanTargetMismatch) { try router.showCurrentLeavePlan(wrongTarget) }

        let noEvidence = TrustedDayCurrentLeavePlan(id: plan.id, exactTarget: plan.exactTarget, leaveBy: plan.leaveBy, evidenceSignature: " \n ", evidenceIDs: plan.evidenceIDs, generatedAt: plan.generatedAt, expiresAt: plan.expiresAt)
        let noEvidenceRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [], currentLeavePlans: [noEvidence], now: now)
        #expect(throws: TrustedDayIntentRejection.leavePlanMissingEvidence) { try noEvidenceRouter.showCurrentLeavePlan(target) }

        let stale = TrustedDayCurrentLeavePlan(id: plan.id, exactTarget: plan.exactTarget, leaveBy: plan.leaveBy, evidenceSignature: plan.evidenceSignature, evidenceIDs: plan.evidenceIDs, generatedAt: now.addingTimeInterval(-60), expiresAt: now)
        let staleRouter = TrustedDayIntentFixtureValidator(flags: enabled, dayViews: [], reviewProposals: [], currentLeavePlans: [stale], now: now)
        #expect(throws: TrustedDayIntentRejection.leavePlanIsStale) { try staleRouter.showCurrentLeavePlan(target) }
    }

    private func dayView() -> DayView {
        .init(id: .init(rawValue: uuid("AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")), name: "Work", kind: .saved, membership: .exact([.init(rawValue: "work")]), sortOrder: 0, createdAt: now, updatedAt: now)
    }

    private func dayViewTarget() -> TrustedDayNamedDayViewTarget {
        let view = dayView()
        return .init(id: view.id, name: view.name, membership: view.membership, createdAt: view.createdAt, updatedAt: view.updatedAt)
    }

    private func allSourcesView() -> DayView {
        .init(id: DayViewStore.allSourcesViewID, name: "All sources", kind: .builtInAllSources, membership: .allConfigured, sortOrder: 0, createdAt: .distantPast, updatedAt: .distantPast)
    }

    private func reviewTarget() -> TrustedDayExactReviewTarget {
        .init(proposalID: .init(rawValue: uuid("DDDDDDDD-DDDD-DDDD-DDDD-DDDDDDDDDDDD")), exactTarget: .init(kind: .calendarEvent, opaqueID: "event-1"), evidenceSignature: "evidence-v1")
    }

    private func draftProposal() -> ReviewProposal {
        let target = reviewTarget()
        return .init(id: target.proposalID, candidateID: nil, exactTargets: [target.exactTarget], evidenceSignature: target.evidenceSignature, deterministicExplanation: .init(templateID: "draft.v1", evidenceIDs: [.init(rawValue: uuid("EEEEEEEE-EEEE-EEEE-EEEE-EEEEEEEEEEEE"))]), generationKind: .deterministic, choices: [.edit, .saveMinderDraft, .cancel], visibleEffect: .createReviewedMinderDraft, scope: .minderOwnedChangeOnly, hardExclusions: [], assumptions: [], uncertainty: .exact, state: .readyForReview, createdAt: now, expiresAt: now.addingTimeInterval(60))
    }

    private func leavePlan() -> TrustedDayCurrentLeavePlan {
        .init(id: .init(rawValue: uuid("99999999-9999-9999-9999-999999999999")), exactTarget: .init(kind: .calendarEvent, opaqueID: "flight-1"), leaveBy: now.addingTimeInterval(1_800), evidenceSignature: "flight-1-readiness-v1", evidenceIDs: [.init(rawValue: uuid("FFFFFFFF-FFFF-FFFF-FFFF-FFFFFFFFFFFF"))], generatedAt: now.addingTimeInterval(-60), expiresAt: now.addingTimeInterval(60))
    }

    private func leavePlanTarget() -> TrustedDayLeavePlanTarget {
        .init(id: leavePlan().id, exactTarget: leavePlan().exactTarget)
    }

    private func uuid(_ rawValue: String) -> UUID {
        UUID(uuidString: rawValue) ?? UUID()
    }
}
