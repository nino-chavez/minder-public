import Foundation

/// Feature-off preparation for a future system notification. This type never
/// imports a notification framework, schedules work, or carries source content.
enum TrustedDaySystemDeliveryKind: String, CaseIterable, Codable, Hashable, Sendable {
    case destination, sourceConflict, scheduleTravelConflict, preparation, leaveTimeReady
}

enum TrustedDaySystemDeliveryFailure: String, Error, Equatable, Sendable {
    case featureDisabled, unsupportedKind, optOut, muted, invalidTarget, staleEvidence, unroutable, quietHours, expired, privacyUnsafe, duplicate, collision, missingFixtureClaim, mismatchedFixtureClaim, illegalLifecycleTransition, nonMonotonicLifecycleTime
}

enum TrustedDaySystemDeliveryReceiptKind: String, Equatable, Sendable {
    case scheduled, delivered, opened, dismissed, expired, cancelled, failed
}

struct TrustedDaySystemDeliveryQuietHours: Equatable, Sendable {
    let startMinute: Int
    let endMinute: Int
    let timeZoneIdentifier: String

    init(startMinute: Int, endMinute: Int, timeZoneIdentifier: String) {
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.timeZoneIdentifier = timeZoneIdentifier
    }

    func contains(_ date: Date) -> Bool? {
        guard (0..<1_440).contains(startMinute), (0..<1_440).contains(endMinute), startMinute != endMinute,
              let zone = TimeZone(identifier: timeZoneIdentifier) else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = zone
        let components = calendar.dateComponents([.hour, .minute], from: date)
        guard let hour = components.hour, let minute = components.minute else { return nil }
        let localMinute = hour * 60 + minute
        return startMinute < endMinute
            ? (startMinute..<endMinute).contains(localMinute)
            : localMinute >= startMinute || localMinute < endMinute
    }
}

enum TrustedDaySystemDeliveryRoute: Equatable, Sendable {
    case exactReview(TrustedDayExactReviewTarget)
    case leavePlan(TrustedDayLeavePlanTarget, evidenceSignature: String)
    case recovery(exactTarget: ExactTargetIdentity, evidenceSignature: String, opaqueRouteID: String)

    var exactTarget: ExactTargetIdentity {
        switch self {
        case let .exactReview(value): value.exactTarget
        case let .leavePlan(value, _): value.exactTarget
        case let .recovery(value, _, _): value
        }
    }

    var signature: String? {
        switch self {
        case let .exactReview(value): value.evidenceSignature
        case let .leavePlan(_, value), let .recovery(_, value, _): value
        }
    }

    var isUsable: Bool {
        switch self {
        case let .recovery(_, _, route): !route.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .exactReview, .leavePlan: true
        }
    }
}

/// Bound authority from the current projection. It contains no source title,
/// person, location, note, address, or free-form explanation.
struct TrustedDaySystemDeliveryAuthority: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity
    let evidenceSignature: String
    let sourceIsCurrent: Bool
    let reviewRoute: TrustedDaySystemDeliveryRoute?
    let recoveryRoute: TrustedDaySystemDeliveryRoute?
    let validThrough: Date
}

struct TrustedDaySystemDeliveryCandidate: Equatable, Sendable {
    let id: UUID
    let kind: TrustedDaySystemDeliveryKind
    let exactTarget: ExactTargetIdentity
    let evidenceSignature: String
    let generatedAt: Date
    let expiresAt: Date
    let route: TrustedDaySystemDeliveryRoute
}

/// The only values a future notification transport may receive. Both strings
/// are fixed product copy and all targeting remains opaque.
struct TrustedDaySystemDeliveryPayload: Equatable, Sendable {
    let logicalKey: String
    let title: String
    let body: String
    let route: TrustedDaySystemDeliveryRoute
}

struct TrustedDaySystemDeliveryReceipt: Equatable, Sendable {
    let kind: TrustedDaySystemDeliveryReceiptKind
    let logicalKey: String
    let evidenceSignature: String
    let recordedAt: Date
}

struct TrustedDaySystemDeliveryFixtureClaim: Equatable, Sendable {
    let logicalKey: String
    let evidenceSignature: String
    let payloadFingerprint: String
    let expiresAt: Date
    let scheduledAt: Date
}

/// Fixture-only ledger. It models possible transport receipts for tests; it is
/// not runtime scheduling state and is never exposed by the runtime boundary.
final class InMemoryTrustedDaySystemDeliveryFixtureLedger {
    private let lock = NSLock()
    private var states: [String: String] = [:]
    private var muted = Set<String>()
    private var receipts: [TrustedDaySystemDeliveryReceipt] = []
    private var claims: [String: TrustedDaySystemDeliveryFixtureClaim] = [:]
    private var lifecycle: [String: TrustedDaySystemDeliveryReceiptKind] = [:]

    func claimFixture(_ candidate: TrustedDaySystemDeliveryCandidate, payload: TrustedDaySystemDeliveryPayload, at date: Date) -> Result<TrustedDaySystemDeliveryFixtureClaim, TrustedDaySystemDeliveryFailure> {
        lock.withLock {
            let key = TrustedDaySystemDeliveryFixtureValidator.logicalKey(candidate)
            if muted.contains(key) { return .failure(.muted) }
            if let existing = states[key] { return .failure(existing == candidate.evidenceSignature ? .duplicate : .collision) }
            states[key] = candidate.evidenceSignature
            let claim = TrustedDaySystemDeliveryFixtureClaim(logicalKey: key, evidenceSignature: candidate.evidenceSignature, payloadFingerprint: Self.payloadFingerprint(payload), expiresAt: candidate.expiresAt, scheduledAt: date)
            claims[key] = claim; lifecycle[key] = .scheduled
            receipts.append(.init(kind: .scheduled, logicalKey: key, evidenceSignature: candidate.evidenceSignature, recordedAt: date))
            return .success(claim)
        }
    }

    func transitionFixture(_ kind: TrustedDaySystemDeliveryReceiptKind, claim: TrustedDaySystemDeliveryFixtureClaim, candidate: TrustedDaySystemDeliveryCandidate, payload: TrustedDaySystemDeliveryPayload, at date: Date) -> Result<TrustedDaySystemDeliveryReceipt, TrustedDaySystemDeliveryFailure> {
        lock.withLock {
            let key = TrustedDaySystemDeliveryFixtureValidator.logicalKey(candidate)
            guard let stored = claims[key] else { return .failure(.missingFixtureClaim) }
            guard stored == claim, stored.evidenceSignature == candidate.evidenceSignature, stored.expiresAt == candidate.expiresAt, stored.payloadFingerprint == Self.payloadFingerprint(payload) else { return .failure(.mismatchedFixtureClaim) }
            guard date >= (receipts.last { $0.logicalKey == key }?.recordedAt ?? claim.scheduledAt) else { return .failure(.nonMonotonicLifecycleTime) }
            guard date <= claim.expiresAt else { return .failure(.expired) }
            let previous = lifecycle[key] ?? .scheduled
            guard Self.permits(kind, after: previous) else { return .failure(.illegalLifecycleTransition) }
            lifecycle[key] = kind
            let receipt = TrustedDaySystemDeliveryReceipt(kind: kind, logicalKey: key, evidenceSignature: candidate.evidenceSignature, recordedAt: date)
            receipts.append(receipt); return .success(receipt)
        }
    }

    func cancelClaimedFixtureForChangedEvidence(_ refreshedCandidate: TrustedDaySystemDeliveryCandidate, at date: Date) -> Bool {
        lock.withLock {
            let key = TrustedDaySystemDeliveryFixtureValidator.logicalKey(refreshedCandidate)
            guard let claim = claims[key], claim.evidenceSignature != refreshedCandidate.evidenceSignature, Self.permits(.cancelled, after: lifecycle[key] ?? .scheduled), date >= (receipts.last { $0.logicalKey == key }?.recordedAt ?? claim.scheduledAt), date <= claim.expiresAt else { return false }
            lifecycle[key] = .cancelled
            receipts.append(.init(kind: .cancelled, logicalKey: key, evidenceSignature: claim.evidenceSignature, recordedAt: date))
            return true
        }
    }

    @discardableResult
    func mute(_ candidate: TrustedDaySystemDeliveryCandidate, at date: Date) -> Bool {
        lock.withLock {
            let key = TrustedDaySystemDeliveryFixtureValidator.logicalKey(candidate)
            guard let claim = claims[key] else { muted.insert(key); return true }
            guard Self.permits(.cancelled, after: lifecycle[key] ?? .scheduled),
                  date >= (receipts.last { $0.logicalKey == key }?.recordedAt ?? claim.scheduledAt),
                  date <= claim.expiresAt else { return false }
            muted.insert(key); lifecycle[key] = .cancelled
            receipts.append(.init(kind: .cancelled, logicalKey: key, evidenceSignature: claim.evidenceSignature, recordedAt: date))
            return true
        }
    }
    func restore(_ candidate: TrustedDaySystemDeliveryCandidate) { _ = lock.withLock { muted.remove(TrustedDaySystemDeliveryFixtureValidator.logicalKey(candidate)) } }
    func isMuted(_ candidate: TrustedDaySystemDeliveryCandidate) -> Bool { lock.withLock { muted.contains(TrustedDaySystemDeliveryFixtureValidator.logicalKey(candidate)) } }
    var allReceipts: [TrustedDaySystemDeliveryReceipt] { lock.withLock { receipts } }

    private static func payloadFingerprint(_ payload: TrustedDaySystemDeliveryPayload) -> String { [payload.logicalKey, payload.title, payload.body, payload.route.exactTarget.kind.rawValue, payload.route.exactTarget.opaqueID, payload.route.signature ?? ""].joined(separator: "|") }
    private static func permits(_ next: TrustedDaySystemDeliveryReceiptKind, after previous: TrustedDaySystemDeliveryReceiptKind) -> Bool {
        switch previous {
        case .scheduled: [.delivered, .dismissed, .expired, .cancelled, .failed].contains(next)
        case .delivered: [.opened, .dismissed, .expired, .cancelled, .failed].contains(next)
        case .opened, .dismissed, .expired, .cancelled, .failed: false
        }
    }
}

struct TrustedDaySystemDeliveryFixturePolicy: Equatable, Sendable {
    var enabled = false
    var optedInKinds = Set<TrustedDaySystemDeliveryKind>()
    var quietHours: TrustedDaySystemDeliveryQuietHours?
}

struct TrustedDaySystemDeliveryFixtureValidator {
    let policy: TrustedDaySystemDeliveryFixturePolicy
    let ledger: InMemoryTrustedDaySystemDeliveryFixtureLedger

    /// Validates only an explicitly supplied fixture. A production call cannot
    /// reach this API through `TrustedDaySystemDeliveryRuntimeBoundary`.
    func validateAndClaimFixture(_ candidate: TrustedDaySystemDeliveryCandidate, authority: TrustedDaySystemDeliveryAuthority?, now: Date) -> Result<(payload: TrustedDaySystemDeliveryPayload, claim: TrustedDaySystemDeliveryFixtureClaim), TrustedDaySystemDeliveryFailure> {
        guard policy.enabled else { return .failure(.featureDisabled) }
        guard TrustedDaySystemDeliveryKind.allCases.contains(candidate.kind) else { return .failure(.unsupportedKind) }
        guard policy.optedInKinds.contains(candidate.kind) else { return .failure(.optOut) }
        guard !ledger.isMuted(candidate) else { return .failure(.muted) }
        guard valid(candidate.exactTarget), !candidate.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, candidate.generatedAt <= now, candidate.expiresAt > now else { return .failure(candidate.expiresAt <= now ? .expired : .invalidTarget) }
        guard let authority, authority.sourceIsCurrent, authority.validThrough > now, authority.exactTarget == candidate.exactTarget, authority.evidenceSignature == candidate.evidenceSignature else { return .failure(.staleEvidence) }
        guard candidate.expiresAt <= authority.validThrough, routeIsBound(candidate.route, candidate: candidate), authority.reviewRoute.map({ routeIsBound($0, candidate: candidate) }) == true, authority.recoveryRoute.map({ routeIsBound($0, candidate: candidate) }) == true else { return .failure(.unroutable) }
        if let quietHours = policy.quietHours { guard let quiet = quietHours.contains(now) else { return .failure(.privacyUnsafe) }; guard !quiet else { return .failure(.quietHours) } }
        guard let copy = copy(for: candidate.kind) else { return .failure(.privacyUnsafe) }
        let payload = TrustedDaySystemDeliveryPayload(logicalKey: Self.logicalKey(candidate), title: copy.title, body: copy.body, route: candidate.route)
        return ledger.claimFixture(candidate, payload: payload, at: now).map { (payload, $0) }
    }

    func cancelIfEvidenceChanged(_ candidate: TrustedDaySystemDeliveryCandidate, authority: TrustedDaySystemDeliveryAuthority?, now: Date) -> Bool {
        let current = authority?.sourceIsCurrent == true && authority?.exactTarget == candidate.exactTarget && authority?.evidenceSignature == candidate.evidenceSignature && authority!.validThrough > now
        guard !current else { return false }
        return ledger.cancelClaimedFixtureForChangedEvidence(candidate, at: now)
    }

    static func logicalKey(_ candidate: TrustedDaySystemDeliveryCandidate) -> String { "\(candidate.kind.rawValue)|\(candidate.exactTarget.kind.rawValue)|\(candidate.exactTarget.opaqueID)" }

    private func valid(_ target: ExactTargetIdentity) -> Bool { !target.opaqueID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private func routeIsBound(_ route: TrustedDaySystemDeliveryRoute, candidate: TrustedDaySystemDeliveryCandidate) -> Bool { route.isUsable && route.exactTarget == candidate.exactTarget && route.signature == candidate.evidenceSignature }
    private func copy(for kind: TrustedDaySystemDeliveryKind) -> (title: String, body: String)? {
        switch kind {
        case .destination: ("Check a destination", "Review the current details before acting.")
        case .sourceConflict: ("Sources need attention", "Review the current details before acting.")
        case .scheduleTravelConflict: ("Your schedule needs attention", "Review the current details before acting.")
        case .preparation: ("Preparation needs attention", "Review the current details before acting.")
        case .leaveTimeReady: ("Check your leave time", "Review the current details before acting.")
        }
    }
}

enum TrustedDaySystemDeliveryRuntimeUnavailableReason: Equatable, Sendable { case trustedProjectionIntegrationMissing, platformUnavailable }
enum TrustedDaySystemDeliveryRuntimeAvailability: Equatable, Sendable { case unavailable(TrustedDaySystemDeliveryRuntimeUnavailableReason) }

/// Production boundary accepts no policy, source-currentness, candidate, or
/// receipt input. Until the central flag and trusted projection bridge exist,
/// runtime cannot create a payload or a scheduled record.
enum TrustedDaySystemDeliveryRuntimeBoundary {
    static func currentState() -> TrustedDaySystemDeliveryRuntimeAvailability { .unavailable(.trustedProjectionIntegrationMissing) }
}
