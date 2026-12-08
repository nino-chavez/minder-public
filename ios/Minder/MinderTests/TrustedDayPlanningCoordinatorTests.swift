import Foundation
import Testing
@testable import Minder

@MainActor
struct TrustedDayPlanningCoordinatorTests {
    @Test func productionStartsWithNoInventedPlanAndEveryRequirementExplainsRecovery() {
        let coordinator = TrustedDayPlanningCoordinator(store: MemoryStore(), now: now)

        #expect(coordinator.presentation.state == .unavailable)
        #expect(coordinator.presentation.rows.count == TrustedDayPlanningRequirement.allCases.count)
        #expect(coordinator.presentation.rows.allSatisfy { $0.freshness == .unavailable && !$0.recovery.isEmpty })
        #expect(coordinator.presentation.rows.allSatisfy { $0.effect == .none && !$0.reviewAvailable })
    }

    @Test func planningAreasHavePlainUserFacingNames() {
        let titles = TrustedDayPlanningRequirement.allCases.map(\.userFacingTitle)

        #expect(Set(titles).count == TrustedDayPlanningRequirement.allCases.count)
        #expect(titles.allSatisfy { !$0.isEmpty && !$0.contains("TD-") })
    }

    @Test func unavailablePlanningRowsStayIndividuallyReachableWithRecovery() {
        let coordinator = TrustedDayPlanningCoordinator(store: MemoryStore(), now: now)
        let waiting = TrustedDayPlanningReviewSurface.waitingRows(in: coordinator.presentation.rows)

        #expect(TrustedDayPlanningReviewSurface.presentRows(in: coordinator.presentation.rows).isEmpty)
        #expect(waiting.count == TrustedDayPlanningRequirement.allCases.count)
        #expect(waiting.allSatisfy { $0.freshness == .unavailable && !$0.reason.isEmpty && !$0.recovery.isEmpty })
    }

    @Test func unknownPlanningRowsStayIndividuallyReachableWithRecovery() {
        let unknown = row(requirement: .retrieval, freshness: .unknown, effect: .localMinderReview)

        #expect(TrustedDayPlanningReviewSurface.presentRows(in: [unknown]).isEmpty)
        #expect(TrustedDayPlanningReviewSurface.waitingRows(in: [unknown]) == [unknown])
        #expect(!unknown.reason.isEmpty && !unknown.recovery.isEmpty)
        #expect(TrustedDayPlanningReviewSurface.effectText(unknown.effect, isWaitingOnEvidence: true) == "No change")
    }

    @Test func planningReviewOmitsEmptySectionsForMixedRows() {
        let current = row(requirement: .capacity, freshness: .current)
        let unavailable = row(requirement: .timePlacement, freshness: .unavailable, effect: .localMinderReview)
        let unknown = row(requirement: .retrieval, freshness: .unknown)

        #expect(TrustedDayPlanningReviewSurface.presentRows(in: [current, unavailable, unknown]) == [current])
        #expect(TrustedDayPlanningReviewSurface.waitingRows(in: [current, unavailable, unknown]) == [unavailable, unknown])
        #expect(TrustedDayPlanningReviewSurface.effectText(unavailable.effect, isWaitingOnEvidence: true) == "No change")
        #expect(TrustedDayPlanningReviewSurface.effectText(current.effect, isWaitingOnEvidence: false) == "No change")
        #expect(TrustedDayPlanningReviewSurface.waitingRows(in: [current]).isEmpty)
        #expect(TrustedDayPlanningReviewSurface.presentRows(in: [unavailable, unknown]).isEmpty)
    }

    @Test func exactCurrentLocalReviewCanUndoWithoutChangingTheUpstreamArtifact() {
        let coordinator = TrustedDayPlanningCoordinator(store: MemoryStore(), now: now)
        let values = artifacts(localReview: .timePlacement)
        coordinator.replace(with: .init(artifacts: values, now: now))
        let target = try! #require(values.first { $0.requirement == .timePlacement })

        #expect(coordinator.presentation.state == .ready)
        #expect(coordinator.presentation.rows.first { $0.id == target.id }?.reviewAvailable == true)
        coordinator.review(target.id, now: now)
        #expect(coordinator.presentation.rows.first { $0.id == target.id }?.isReviewed == true)
        coordinator.undoReview(target.id, now: now)
        #expect(coordinator.presentation.rows.first { $0.id == target.id }?.isReviewed == false)
        #expect(target.effect == .localMinderReview)
    }

    @Test func partialOrChangedEvidenceFailsClosedAndInvalidatesPriorReview() {
        let coordinator = TrustedDayPlanningCoordinator(store: MemoryStore(), now: now)
        let values = artifacts(localReview: .timePlacement)
        let target = try! #require(values.first { $0.requirement == .timePlacement })
        coordinator.replace(with: .init(artifacts: values, now: now))
        coordinator.review(target.id, now: now)

        let changed = values.map { value in
            value.id == target.id ? artifact(.timePlacement, id: value.id, evidence: "changed-evidence", freshness: .partial, effect: .localMinderReview) : value
        }
        coordinator.replace(with: .init(artifacts: changed, now: now))

        #expect(coordinator.presentation.state == .needsReview)
        let row = try! #require(coordinator.presentation.rows.first { $0.id == target.id })
        #expect(row.isReviewed == false)
        #expect(row.reviewAvailable == false)
        #expect(row.freshness == .partial)
    }

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func artifacts(localReview: TrustedDayPlanningRequirement) -> [TrustedDayPlanningArtifact] {
        TrustedDayPlanningRequirement.allCases.enumerated().map { offset, requirement in
            artifact(requirement, id: UUID(uuidString: "10000000-0000-0000-0000-0000000000\(String(format: "%02d", offset))")!, evidence: "evidence-\(offset)", freshness: .current, effect: requirement == localReview ? .localMinderReview : .none)
        }
    }

    private func artifact(_ requirement: TrustedDayPlanningRequirement, id: UUID = UUID(), evidence: String, freshness: TrustedDayPlanningFreshness, effect: TrustedDayPlanningEffect) -> TrustedDayPlanningArtifact {
        .init(id: id, requirement: requirement, title: "\(requirement.rawValue) result", reason: "A validated upstream result explains this planning step.", source: "Selected Day view", scope: "Personal and work sources", freshness: freshness, observedAt: now.addingTimeInterval(-60), validThrough: now.addingTimeInterval(600), evidenceID: evidence, effect: effect, recovery: "Refresh the selected Day view and review again.")
    }

    private func row(
        requirement: TrustedDayPlanningRequirement,
        freshness: TrustedDayPlanningFreshness,
        effect: TrustedDayPlanningEffect = .none
    ) -> TrustedDayPlanningPresentation.Row {
        .init(
            id: UUID(),
            requirement: requirement,
            title: "\(requirement.rawValue) result",
            reason: "The state remains explicit.",
            source: "Selected Day view",
            scope: "Personal sources",
            freshness: freshness,
            effect: effect,
            recovery: "Refresh and review again.",
            reviewAvailable: false,
            isReviewed: false
        )
    }
}

private final class MemoryStore: TrustedDayPlanningReviewStoring {
    private var values: [UUID: TrustedDayPlanningReviewReceipt] = [:]
    func load() -> [UUID: TrustedDayPlanningReviewReceipt] { values }
    func save(_ values: [UUID: TrustedDayPlanningReviewReceipt]) { self.values = values }
}
