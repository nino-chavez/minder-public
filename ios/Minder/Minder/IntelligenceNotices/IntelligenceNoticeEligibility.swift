import Foundation

/// Feature-off, in-app eligibility only. This layer never schedules or delivers a notification.
enum IntelligenceNoticeKind: String, CaseIterable, Equatable, Hashable, Sendable { case relationshipReview, preparationGap, leaveTimeReadiness }
enum IntelligenceNoticeDisclosure: Equatable, Sendable { case included, excludedPrivate }

struct IntelligenceNoticeRecoveryTarget: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity
    let evidenceSignature: String
    let opaqueRouteID: String
}

enum IntelligenceNoticeRoute: Equatable, Sendable {
    case exactReview(TrustedDayExactReviewTarget)
    case exactRecovery(IntelligenceNoticeRecoveryTarget)
}

struct IntelligenceNoticeCandidate: Equatable, Sendable {
    let id: UUID; let kind: IntelligenceNoticeKind; let exactTarget: ExactTargetIdentity?
    let evidenceIDs: [SourceEvidenceID]; let evidenceSignature: String
    let generatedAt: Date; let expiresAt: Date; let isInformational: Bool; let route: IntelligenceNoticeRoute?
}

/// Authoritative, app-owned facts. There are deliberately no title, source, provider, note, or raw-summary fields.
struct IntelligenceNoticeAuthority: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity; let evidenceIDs: [SourceEvidenceID]; let evidenceSignature: String
    let isCurrent: Bool; let observedAt: Date; let currentThrough: Date
    let allowedKinds: Set<IntelligenceNoticeKind>; let routes: [IntelligenceNoticeRoute]
    let disclosure: IntelligenceNoticeDisclosure; let priority: Int
}

protocol IntelligenceNoticeAuthorityResolving { func authorities(for exactTarget: ExactTargetIdentity) -> [IntelligenceNoticeAuthority] }
struct InMemoryIntelligenceNoticeAuthorityResolver: IntelligenceNoticeAuthorityResolving {
    let values: [IntelligenceNoticeAuthority]
    func authorities(for exactTarget: ExactTargetIdentity) -> [IntelligenceNoticeAuthority] { values.filter { $0.exactTarget == exactTarget } }
}

struct IntelligenceNoticeFeatureFlags: Equatable, Sendable { var todaySignalsEnabled = false }
enum IntelligenceNoticePresentationRoute: Equatable, Sendable { case exactReview(TrustedDayExactReviewTarget), exactRecovery(IntelligenceNoticeRecoveryTarget), limitedSafety }
struct IntelligenceNoticeSignal: Identifiable, Equatable, Sendable { let id: UUID; let kind: IntelligenceNoticeKind; let title: String; let detail: String; let route: IntelligenceNoticePresentationRoute }

/// App-owned novelty history. Implementations must atomically claim a logical signal.
protocol IntelligenceNoticeLedger: AnyObject {
    func claimPresentation(for candidate: IntelligenceNoticeCandidate, at date: Date) -> Bool
    func dismiss(_ candidate: IntelligenceNoticeCandidate); func deferUntilLater(_ candidate: IntelligenceNoticeCandidate, until date: Date); func complete(_ candidate: IntelligenceNoticeCandidate)
    func wasPresented(_ candidate: IntelligenceNoticeCandidate) -> Bool
}

final class InMemoryIntelligenceNoticeLedger: IntelligenceNoticeLedger {
    private let lock = NSLock(); private var presented = Set<String>(); private var dismissed = Set<String>(); private var completed = Set<String>(); private var deferred: [String: Date] = [:]
    func claimPresentation(for candidate: IntelligenceNoticeCandidate, at date: Date) -> Bool { lock.withLock { let item = key(candidate); guard !presented.contains(item), !dismissed.contains(item), !completed.contains(item), !(deferred[item].map { $0 > date } ?? false) else { return false }; presented.insert(item); return true } }
    func dismiss(_ candidate: IntelligenceNoticeCandidate) { _ = lock.withLock { dismissed.insert(key(candidate)) } }
    func deferUntilLater(_ candidate: IntelligenceNoticeCandidate, until date: Date) { lock.withLock { deferred[key(candidate)] = date } }
    func complete(_ candidate: IntelligenceNoticeCandidate) { _ = lock.withLock { completed.insert(key(candidate)) } }
    func wasPresented(_ candidate: IntelligenceNoticeCandidate) -> Bool { lock.withLock { presented.contains(key(candidate)) } }
    private func key(_ candidate: IntelligenceNoticeCandidate) -> String { IntelligenceNoticeEligibility.logicalKey(for: candidate) }
}

struct IntelligenceNoticeEligibility {
    private struct EligibleCandidate { let candidate: IntelligenceNoticeCandidate; let authority: IntelligenceNoticeAuthority }
    let flags: IntelligenceNoticeFeatureFlags; let ledger: IntelligenceNoticeLedger; let authorityResolver: IntelligenceNoticeAuthorityResolving

    func todaySignals(from candidates: [IntelligenceNoticeCandidate], now: Date) -> [IntelligenceNoticeSignal] {
        guard flags.todaySignalsEnabled else { return [] }
        let snapshots = candidates.compactMap { eligibleSnapshot(for: $0, now: now) }
        let distinct = snapshots.reduce(into: [String: EligibleCandidate]()) { result, item in
            let key = Self.logicalKey(for: item.candidate)
            if let current = result[key] { if ordered(item, before: current) { result[key] = item } } else { result[key] = item }
        }
        var signals: [IntelligenceNoticeSignal] = []
        for item in distinct.values.sorted(by: ordered) {
            guard signals.count < 2, let signal = materialize(item) else { continue }
            if ledger.claimPresentation(for: item.candidate, at: now) { signals.append(signal) }
        }
        return signals
    }

    private func eligibleSnapshot(for candidate: IntelligenceNoticeCandidate, now: Date) -> EligibleCandidate? {
        guard let target = candidate.exactTarget, !target.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !candidate.evidenceIDs.isEmpty, Set(candidate.evidenceIDs).count == candidate.evidenceIDs.count,
              !candidate.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              candidate.generatedAt <= now, candidate.expiresAt > now, !candidate.isInformational, let route = candidate.route else { return nil }
        let records = authorityResolver.authorities(for: target)
        guard records.count == 1, let authority = records.first,
              Set(authority.evidenceIDs).count == authority.evidenceIDs.count,
              Set(authority.evidenceIDs) == Set(candidate.evidenceIDs), authority.evidenceSignature == candidate.evidenceSignature,
              authority.isCurrent, authority.observedAt <= now, now < authority.currentThrough,
              candidate.generatedAt >= authority.observedAt, candidate.expiresAt <= authority.currentThrough,
              authority.allowedKinds.contains(candidate.kind), routeIsBound(route, candidate: candidate, authority: authority) else { return nil }
        return .init(candidate: candidate, authority: authority)
    }

    private func routeIsBound(_ route: IntelligenceNoticeRoute, candidate: IntelligenceNoticeCandidate, authority: IntelligenceNoticeAuthority) -> Bool {
        switch route {
        case .exactReview(let target):
            guard target.exactTarget == candidate.exactTarget, target.evidenceSignature == candidate.evidenceSignature else { return false }
        case .exactRecovery(let target):
            guard target.exactTarget == candidate.exactTarget, target.evidenceSignature == candidate.evidenceSignature, !target.opaqueRouteID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        }
        return authority.routes.contains(route)
    }

    private func ordered(_ lhs: EligibleCandidate, before rhs: EligibleCandidate) -> Bool {
        if lhs.authority.priority != rhs.authority.priority { return lhs.authority.priority > rhs.authority.priority }
        if lhs.candidate.expiresAt != rhs.candidate.expiresAt { return lhs.candidate.expiresAt < rhs.candidate.expiresAt }
        return lhs.candidate.id.uuidString < rhs.candidate.id.uuidString
    }

    private func materialize(_ item: EligibleCandidate) -> IntelligenceNoticeSignal? {
        switch item.authority.disclosure {
        case .excludedPrivate:
            return .init(id: item.candidate.id, kind: item.candidate.kind, title: "Some sources need attention", detail: "Review source safety before acting.", route: .limitedSafety)
        case .included:
            let title: String; let detail: String
            switch item.candidate.kind {
            case .relationshipReview: title = "Review a possible overlap"; detail = "Review the current details before acting."
            case .preparationGap: title = "Preparation needs attention"; detail = "Review the current details before acting."
            case .leaveTimeReadiness: title = "Check your leave time"; detail = "Review the current details before acting."
            }
            switch item.candidate.route! {
            case .exactReview(let target): return .init(id: item.candidate.id, kind: item.candidate.kind, title: title, detail: detail, route: .exactReview(target))
            case .exactRecovery(let target): return .init(id: item.candidate.id, kind: item.candidate.kind, title: title, detail: detail, route: .exactRecovery(target))
            }
        }
    }

    static func logicalKey(for candidate: IntelligenceNoticeCandidate) -> String { guard let target = candidate.exactTarget else { return "invalid|\(candidate.id.uuidString)" }; return "\(candidate.kind.rawValue)|\(target.kind.rawValue)|\(target.opaqueID)|\(candidate.evidenceSignature)" }
}
