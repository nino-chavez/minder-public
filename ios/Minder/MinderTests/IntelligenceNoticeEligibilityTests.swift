import Foundation
import Testing
@testable import Minder

struct IntelligenceNoticeEligibilityTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func featureOffDoesNotResolveOrClaim() {
        let candidate = makeCandidate(); let ledger = InMemoryIntelligenceNoticeLedger()
        #expect(engine([authority(for: candidate)], enabled: false, ledger: ledger).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(!ledger.wasPresented(candidate))
    }

    @Test func requiresOneCurrentBoundAuthorityAndNestedWindow() {
        let candidate = makeCandidate()
        #expect(engine([]).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(engine([authority(for: candidate), authority(for: candidate)]).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(engine([authority(for: candidate, signature: "changed")]).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(engine([authority(for: candidate, current: false)]).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(engine([authority(for: candidate, through: now.addingTimeInterval(60))]).todaySignals(from: [candidate], now: now).isEmpty)
    }

    @Test func bindsReviewAndRecoveryToExactTargetEvidenceAndOpaqueRoute() {
        let review = makeCandidate()
        let wrongReview = makeCandidate(route: .exactReview(reviewTarget(target: "other")))
        let recovery = makeCandidate(kind: .preparationGap, target: "prep", route: .exactRecovery(recoveryTarget("prep")))
        let wrongRecovery = makeCandidate(kind: .preparationGap, target: "prep", route: .exactRecovery(recoveryTarget("prep", signature: "changed")))
        [wrongReview, wrongRecovery].forEach { item in #expect(engine([authority(for: item)]).todaySignals(from: [item], now: now).isEmpty) }
        #expect(engine([authority(for: review)]).todaySignals(from: [review], now: now).count == 1)
        #expect(engine([authority(for: recovery)]).todaySignals(from: [recovery], now: now).count == 1)
    }

    @Test func logicalClaimSuppressesEveryHistoryStateAcrossNewIDs() {
        let original = makeCandidate(id: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")
        let copy = makeCandidate(id: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")
        func rejects(_ mutate: (InMemoryIntelligenceNoticeLedger) -> Void) {
            let ledger = InMemoryIntelligenceNoticeLedger(); mutate(ledger)
            #expect(engine([authority(for: original)], ledger: ledger).todaySignals(from: [copy], now: now).isEmpty)
        }
        rejects { _ = $0.claimPresentation(for: original, at: now) }
        rejects { $0.dismiss(original) }; rejects { $0.deferUntilLater(original, until: now.addingTimeInterval(60)) }; rejects { $0.complete(original) }
    }

    @Test func atomicClaimAllowsOnlyOneDuplicatePresentation() {
        let candidate = makeCandidate(); let ledger = InMemoryIntelligenceNoticeLedger(); let check = engine([authority(for: candidate)], ledger: ledger)
        #expect(check.todaySignals(from: [candidate], now: now).count == 1)
        #expect(check.todaySignals(from: [makeCandidate(id: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB")], now: now).isEmpty)
    }

    @Test func resolvesAuthorityOnceAndUsesImmutableSnapshotForRankingAndDisclosure() {
        let candidate = makeCandidate()
        let included = authority(for: candidate, priority: 9)
        let privateChanged = authority(for: candidate, visibility: .excludedPrivate, priority: 0)
        let resolver = FlippingResolver(first: included, second: privateChanged)
        let result = IntelligenceNoticeEligibility(flags: .init(todaySignalsEnabled: true), ledger: InMemoryIntelligenceNoticeLedger(), authorityResolver: resolver).todaySignals(from: [candidate], now: now)
        #expect(result.first?.route == .exactReview(reviewTarget()))
        #expect(result.first?.title == "Review a possible overlap")
        #expect(resolver.calls == 1)
    }

    @Test func excludedPrivateHasNoRawContentPathAndCandidateCannotDowngradeIt() {
        let candidate = makeCandidate()
        let privateAuthority = authority(for: candidate, visibility: .excludedPrivate)
        let signal = try! #require(engine([privateAuthority]).todaySignals(from: [candidate], now: now).first)
        #expect(signal.title == "Some sources need attention")
        #expect(signal.detail == "Review source safety before acting.")
        #expect(signal.route == .limitedSafety)
        #expect(Mirror(reflecting: privateAuthority).children.compactMap(\.label).sorted() == ["allowedKinds", "currentThrough", "disclosure", "evidenceIDs", "evidenceSignature", "exactTarget", "isCurrent", "observedAt", "priority", "routes"])
    }

    @Test func supportsEachTypedKindAndCapsByAuthorityPriority() {
        let relationship = makeCandidate(id: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")
        let preparation = makeCandidate(id: "BBBBBBBB-BBBB-BBBB-BBBB-BBBBBBBBBBBB", kind: .preparationGap, target: "prep", route: .exactRecovery(recoveryTarget("prep")))
        let leave = makeCandidate(id: "CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC", kind: .leaveTimeReadiness, target: "leave", route: .exactReview(reviewTarget(target: "leave")))
        let signals = engine([authority(for: relationship, priority: 1), authority(for: preparation, priority: 3), authority(for: leave, priority: 2)]).todaySignals(from: [relationship, preparation, leave], now: now)
        #expect(signals.map(\.id) == [preparation.id, leave.id])
    }

    @Test func invalidOrInformationalCandidateNeverClaimsPresentation() {
        let ledger = InMemoryIntelligenceNoticeLedger(); let candidate = makeCandidate(isInformational: true)
        #expect(engine([authority(for: candidate)], ledger: ledger).todaySignals(from: [candidate], now: now).isEmpty)
        #expect(!ledger.wasPresented(candidate))
    }

    private func engine(_ authorities: [IntelligenceNoticeAuthority], enabled: Bool = true, ledger: IntelligenceNoticeLedger = InMemoryIntelligenceNoticeLedger()) -> IntelligenceNoticeEligibility { .init(flags: .init(todaySignalsEnabled: enabled), ledger: ledger, authorityResolver: InMemoryIntelligenceNoticeAuthorityResolver(values: authorities)) }
    private func authority(for candidate: IntelligenceNoticeCandidate, signature: String? = nil, current: Bool = true, through: Date? = nil, visibility: IntelligenceNoticeDisclosure = .included, priority: Int = 5) -> IntelligenceNoticeAuthority { .init(exactTarget: candidate.exactTarget ?? target("missing"), evidenceIDs: candidate.evidenceIDs, evidenceSignature: signature ?? candidate.evidenceSignature, isCurrent: current, observedAt: now.addingTimeInterval(-2), currentThrough: through ?? now.addingTimeInterval(180), allowedKinds: [candidate.kind], routes: candidate.route.map { [$0] } ?? [], disclosure: visibility, priority: priority) }
    private func makeCandidate(id: String = "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA", kind: IntelligenceNoticeKind = .relationshipReview, target targetID: String = "event", signature: String = "sig", generated: Date? = nil, expires: Date? = nil, isInformational: Bool = false, route: IntelligenceNoticeRoute? = nil) -> IntelligenceNoticeCandidate { .init(id: uuid(id), kind: kind, exactTarget: target(targetID), evidenceIDs: [.init(rawValue: uuid("11111111-1111-1111-1111-111111111111"))], evidenceSignature: signature, generatedAt: generated ?? now.addingTimeInterval(-1), expiresAt: expires ?? now.addingTimeInterval(120), isInformational: isInformational, route: route ?? .exactReview(reviewTarget(target: targetID, signature: signature))) }
    private func target(_ id: String) -> ExactTargetIdentity { .init(kind: .calendarEvent, opaqueID: id) }
    private func reviewTarget(target id: String = "event", signature: String = "sig") -> TrustedDayExactReviewTarget { .init(proposalID: .init(rawValue: uuid("22222222-2222-2222-2222-222222222222")), exactTarget: target(id), evidenceSignature: signature) }
    private func recoveryTarget(_ id: String, signature: String = "sig", route: String = "recover.v1") -> IntelligenceNoticeRecoveryTarget { .init(exactTarget: target(id), evidenceSignature: signature, opaqueRouteID: route) }
    private func uuid(_ text: String) -> UUID { UUID(uuidString: text)! }
}

private final class FlippingResolver: IntelligenceNoticeAuthorityResolving {
    private let first: IntelligenceNoticeAuthority; private let second: IntelligenceNoticeAuthority; private(set) var calls = 0
    init(first: IntelligenceNoticeAuthority, second: IntelligenceNoticeAuthority) { self.first = first; self.second = second }
    func authorities(for _: ExactTargetIdentity) -> [IntelligenceNoticeAuthority] { calls += 1; return [calls == 1 ? first : second] }
}
