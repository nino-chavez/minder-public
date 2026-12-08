import ActivityKit
import Foundation

nonisolated enum TrustedDayActivityKitFixtureRejection: Error, Equatable, Sendable { case optOut, stale, invalidEvidence, targetMismatch, updateCollision, privacyUnsafe }
nonisolated enum TrustedDayActivityKitResultReceipt: Equatable, Sendable {
    case requestUnavailable
    case updateUnavailable
    case endUnavailable
    case fixturePrepared
    case started
    case updated
    case ended
}

/// Fixture-only authority. It is unavailable to release builds so a test
/// payload cannot become a production authority constructor.
#if DEBUG
nonisolated struct TrustedDayActivityKitFixtureAuthority: Equatable, Sendable {
    let optedIn: Bool
    let projectionCurrent: Bool
    let leavePlan: TrustedDayCurrentLeavePlan
    let reviewRequest: TrustedDayIntentRequest
}
#endif

nonisolated struct TrustedDayActivityKitFixtureCandidate: Sendable {
    let attributes: TrustedDayCurrentActionActivityAttributes
    let content: TrustedDayCurrentActionActivityAttributes.ContentState
    let staleDate: Date
}

extension TrustedDayActivityKitFixtureCandidate {
    nonisolated func hasSameTarget(as other: Self) -> Bool {
        attributes.opaqueActionID == other.attributes.opaqueActionID
            && attributes.opaqueTargetKind == other.attributes.opaqueTargetKind
            && attributes.opaqueTargetID == other.attributes.opaqueTargetID
    }
}

@MainActor
private enum TrustedDayActivityKitCandidateValidator {
    static func prepare(
        optedIn: Bool,
        projectionCurrent: Bool,
        leavePlan plan: TrustedDayCurrentLeavePlan,
        reviewRequest: TrustedDayIntentRequest,
        now: Date
    ) -> Result<TrustedDayActivityKitFixtureCandidate, TrustedDayActivityKitFixtureRejection> {
        guard optedIn else { return .failure(.optOut) }
        guard projectionCurrent, plan.generatedAt <= now, plan.leaveBy > now, plan.expiresAt > now, plan.leaveBy <= plan.expiresAt else { return .failure(.stale) }
        guard !plan.evidenceSignature.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !plan.evidenceIDs.isEmpty else { return .failure(.invalidEvidence) }
        guard case let .showCurrentLeavePlan(request) = reviewRequest, request.id == plan.id, request.exactTarget == plan.exactTarget, request.evidenceSignature == plan.evidenceSignature else { return .failure(.targetMismatch) }
        guard let link = TrustedDayCurrentActionActivityDeepLink(leavePlanID: plan.id.rawValue, targetKind: plan.exactTarget.kind.rawValue, targetID: plan.exactTarget.opaqueID, evidenceSignature: plan.evidenceSignature).url else { return .failure(.privacyUnsafe) }
        let attributes = TrustedDayCurrentActionActivityAttributes(opaqueActionID: plan.id.rawValue.uuidString, opaqueTargetKind: plan.exactTarget.kind.rawValue, opaqueTargetID: plan.exactTarget.opaqueID)
        let content = TrustedDayCurrentActionActivityAttributes.ContentState(evidenceSignature: plan.evidenceSignature, statusCode: TrustedDayCurrentActionActivityCopy.leaveStatus, countdownEnd: plan.leaveBy, deepLink: link)
        return .success(.init(attributes: attributes, content: content, staleDate: min(plan.leaveBy, plan.expiresAt)))
    }

    static func canUpdate(_ prior: TrustedDayActivityKitFixtureCandidate, with next: TrustedDayActivityKitFixtureCandidate, now: Date) -> Result<Void, TrustedDayActivityKitFixtureRejection> {
        guard prior.attributes == next.attributes else { return .failure(.targetMismatch) }
        guard prior.content.evidenceSignature == next.content.evidenceSignature else { return .failure(.updateCollision) }
        guard now < prior.staleDate, now < next.staleDate else { return .failure(.stale) }
        return .success(())
    }

    static func shouldEnd(_ candidate: TrustedDayActivityKitFixtureCandidate, at date: Date) -> Bool { date >= candidate.staleDate }
}

#if DEBUG
@MainActor
enum TrustedDayActivityKitFixtureValidator {
    static func prepare(_ authority: TrustedDayActivityKitFixtureAuthority, now: Date) -> Result<TrustedDayActivityKitFixtureCandidate, TrustedDayActivityKitFixtureRejection> {
        TrustedDayActivityKitCandidateValidator.prepare(
            optedIn: authority.optedIn,
            projectionCurrent: authority.projectionCurrent,
            leavePlan: authority.leavePlan,
            reviewRequest: authority.reviewRequest,
            now: now
        )
    }

    static func canUpdate(_ prior: TrustedDayActivityKitFixtureCandidate, with next: TrustedDayActivityKitFixtureCandidate, now: Date) -> Result<Void, TrustedDayActivityKitFixtureRejection> {
        TrustedDayActivityKitCandidateValidator.canUpdate(prior, with: next, now: now)
    }

    static func shouldEnd(_ candidate: TrustedDayActivityKitFixtureCandidate, at date: Date) -> Bool {
        TrustedDayActivityKitCandidateValidator.shouldEnd(candidate, at: date)
    }
}
#endif

nonisolated enum TrustedDayActivityKitRuntimeUnavailable: Equatable, Sendable {
    case featureFlagDisabled
    case trustedProjectionIntegrationMissing
    case explicitOptInMissing
    case authorizationUnavailable
    case currentLeavePlanResolutionMissing
}

/// This release ships the local control and fail-closed lifecycle behavior,
/// but not the shared Trusted Day projection bridge. Keep production creation
/// disabled until that bridge can issue the file-private authority below.
private nonisolated enum TrustedDayActivityKitFeatureGate {
    static var currentLeaveActionEnabled: Bool {
#if DEBUG
        true
#else
        false
#endif
    }
}

/// The central Trusted Day projection owner has not yet installed its sealed
/// authority bridge. A local setting must remain unavailable until it does.
private nonisolated enum TrustedDayActivityKitProductionMountGate {
    static let isMounted = false

    static var isAvailable: Bool {
        TrustedDayActivityKitFeatureGate.currentLeaveActionEnabled && isMounted
    }
}

/// The resolver is the only production input boundary. It must resolve the
/// current plan and its exact review route from trusted runtime state; callers
/// cannot pass a title, source text, location, or leave-plan payload here.
private nonisolated struct TrustedDayActivityKitTrustedAuthority: Equatable, Sendable {
    let projectionCurrent: Bool
    let leavePlan: TrustedDayCurrentLeavePlan
    let reviewRequest: TrustedDayIntentRequest
}

private nonisolated protocol TrustedDayActivityKitTrustedAuthorityResolving: Sendable {
    func resolveCurrentLeaveAuthority(at now: Date) async -> TrustedDayActivityKitTrustedAuthority?
}

/// Local preference is intentionally separate from projection authority. A
/// calendar refresh or system surface cannot silently opt a person in.
nonisolated protocol TrustedDayActivityKitLocalOptInResolving: Sendable {
    func isCurrentLeaveActionOptedIn() async -> Bool
}

/// The only persisted ActivityKit preference is an explicit local switch. It
/// has no source content, target identity, or permission state. A missing,
/// malformed, or future state is treated as opted out.
nonisolated struct TrustedDayActivityKitOptInState: Codable, Equatable, Sendable {
    static let currentVersion = 1

    let version: Int
    let currentLeaveActionEnabled: Bool

    init(currentLeaveActionEnabled: Bool = false, version: Int = Self.currentVersion) {
        self.version = version
        self.currentLeaveActionEnabled = currentLeaveActionEnabled
    }

    func validated() throws -> Self {
        guard version == Self.currentVersion else {
            throw TrustedDayActivityKitOptInStoreError.invalidState
        }
        return self
    }
}

nonisolated enum TrustedDayActivityKitOptInStoreError: Error, Equatable, Sendable {
    case invalidState
}

nonisolated enum TrustedDayActivityKitProductionControlState: Equatable, Sendable {
    case unavailable
    case off
    case on
}

nonisolated protocol TrustedDayActivityKitOptInStoring: Sendable {
    func load() throws -> TrustedDayActivityKitOptInState
    func save(_ state: TrustedDayActivityKitOptInState) throws
}

nonisolated final class UserDefaultsTrustedDayActivityKitOptInStore: TrustedDayActivityKitOptInStoring, @unchecked Sendable {
    static let defaultsKey = "minder.trusted-day.current-leave-live-activity.v1"

    private let defaults: UserDefaults
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(defaults: UserDefaults = .standard, encoder: JSONEncoder = .init(), decoder: JSONDecoder = .init()) {
        self.defaults = defaults
        self.encoder = encoder
        self.decoder = decoder
    }

    func load() throws -> TrustedDayActivityKitOptInState {
        guard let data = defaults.data(forKey: Self.defaultsKey) else {
            return .init()
        }
        return try decoder.decode(TrustedDayActivityKitOptInState.self, from: data).validated()
    }

    func save(_ state: TrustedDayActivityKitOptInState) throws {
        defaults.set(try encoder.encode(try state.validated()), forKey: Self.defaultsKey)
    }
}

/// Owns an atomic local preference transition. The disabled path first ends
/// app-owned activities, then persists the opt-out. If storage fails, the
/// in-memory state does not change and the caller can show recovery, but an
/// already-visible action still disappears rather than surviving a disable.
actor TrustedDayActivityKitLocalOptInController: TrustedDayActivityKitLocalOptInResolving {
    private let store: any TrustedDayActivityKitOptInStoring
    private let endOwnedActivities: @Sendable () async -> Void
    private let productionAvailable: @Sendable () -> Bool
    private var state: TrustedDayActivityKitOptInState
    private var transitionInFlight = false
    private var transitionWaiters: [CheckedContinuation<Void, Never>] = []

    init(
        store: any TrustedDayActivityKitOptInStoring = UserDefaultsTrustedDayActivityKitOptInStore(),
        endOwnedActivities: @escaping @Sendable () async -> Void = {
            if #available(iOS 16.1, *) {
                let transport = await MainActor.run { TrustedDayActivityKitProductionTransport() }
                await transport.endAllOwnedActivities()
            }
        },
        productionAvailable: @escaping @Sendable () -> Bool = { TrustedDayActivityKitProductionMountGate.isAvailable }
    ) throws {
        self.store = store
        self.endOwnedActivities = endOwnedActivities
        self.productionAvailable = productionAvailable
        self.state = try store.load()
    }

    func isCurrentLeaveActionOptedIn() async -> Bool {
        state.currentLeaveActionEnabled
    }

    func setCurrentLeaveActionEnabled(_ enabled: Bool) async -> Bool {
        await acquireTransition()
        defer { releaseTransition() }
        let next = TrustedDayActivityKitOptInState(currentLeaveActionEnabled: enabled)
        if !enabled {
            await endOwnedActivities()
        }
        do {
            try store.save(next)
            state = next
            return true
        } catch {
            return false
        }
    }

    func productionControlState() -> TrustedDayActivityKitProductionControlState {
        guard productionAvailable() else { return .unavailable }
        return state.currentLeaveActionEnabled ? .on : .off
    }

    func setProductionCurrentLeaveActionEnabled(_ enabled: Bool) async -> Bool {
        guard productionAvailable() else { return false }
        return await setCurrentLeaveActionEnabled(enabled)
    }

    private func acquireTransition() async {
        guard transitionInFlight else {
            transitionInFlight = true
            return
        }
        await withCheckedContinuation { transitionWaiters.append($0) }
    }

    private func releaseTransition() {
        guard !transitionWaiters.isEmpty else {
            transitionInFlight = false
            return
        }
        transitionWaiters.removeFirst().resume()
    }

    private static let sharedProductionController = try? TrustedDayActivityKitLocalOptInController()

    static func productionControlState() async -> TrustedDayActivityKitProductionControlState {
        guard let controller = sharedProductionController else { return .unavailable }
        return await controller.productionControlState()
    }

    static func setProductionValue(_ enabled: Bool) async -> Bool {
        guard let controller = sharedProductionController else { return false }
        return await controller.setProductionCurrentLeaveActionEnabled(enabled)
    }
}

nonisolated enum TrustedDayActivityKitAuthorization: Equatable, Sendable {
    case authorized
    case unavailable
}

nonisolated struct TrustedDayActivityKitActiveActivity: Sendable {
    let id: String
    let candidate: TrustedDayActivityKitFixtureCandidate
}

/// This is a DEBUG fixture seam, not production authority. A conformer cannot
/// request a Live Activity because the only production transport is private
/// and the host constructor is file-scoped beside its private resolver.
nonisolated protocol TrustedDayActivityKitTransport: Sendable {
    func authorization() async -> TrustedDayActivityKitAuthorization
    func activeActivities() async -> [TrustedDayActivityKitActiveActivity]
    func request(_ candidate: TrustedDayActivityKitFixtureCandidate) async throws -> String
    func update(id: String, candidate: TrustedDayActivityKitFixtureCandidate) async
    func end(id: String, candidate: TrustedDayActivityKitFixtureCandidate) async
}

/// Production coordinator for exactly one privacy-filtered current leave
/// action. Its public operations have no payload parameters: current trusted
/// authority, local opt-in, and platform authorization are re-read on every
/// attempt. It never requests Calendar permission, writes Calendar, or sends
/// a provider request.
@available(iOS 16.1, *)
actor TrustedDayActivityKitHostAdapter {
    private let authorityResolver: any TrustedDayActivityKitTrustedAuthorityResolving
    private let optInResolver: any TrustedDayActivityKitLocalOptInResolving
    private let transport: any TrustedDayActivityKitTransport
    private let clock: @Sendable () -> Date

    fileprivate init(
        authorityResolver: any TrustedDayActivityKitTrustedAuthorityResolving,
        optInResolver: any TrustedDayActivityKitLocalOptInResolving,
        transport: any TrustedDayActivityKitTransport,
        clock: @escaping @Sendable () -> Date = { .now }
    ) {
        self.authorityResolver = authorityResolver
        self.optInResolver = optInResolver
        self.transport = transport
        self.clock = clock
    }

    func startFromTrustedProjection() async -> TrustedDayActivityKitResultReceipt {
        let now = clock()
        guard TrustedDayActivityKitFeatureGate.currentLeaveActionEnabled else {
            await endAllActiveActivities()
            return .requestUnavailable
        }
        guard await optInResolver.isCurrentLeaveActionOptedIn() else {
            await endAllActiveActivities()
            return .requestUnavailable
        }
        guard await transport.authorization() == .authorized else {
            await endAllActiveActivities()
            return .requestUnavailable
        }
        guard let candidate = await currentCandidate(now: now) else {
            await endAllActiveActivities()
            return .requestUnavailable
        }

        let active = await transport.activeActivities()
        let matching = active.filter { $0.candidate.hasSameTarget(as: candidate) }
        if matching.count == 1,
           case .success = await TrustedDayActivityKitCandidateValidator.canUpdate(matching[0].candidate, with: candidate, now: now) {
            await transport.update(id: matching[0].id, candidate: candidate)
            await end(active.filter { $0.id != matching[0].id })
            return .updated
        }

        await end(active)
        do {
            _ = try await transport.request(candidate)
            return .started
        } catch {
            return .requestUnavailable
        }
    }

    func updateFromTrustedProjection() async -> TrustedDayActivityKitResultReceipt {
        let now = clock()
        guard TrustedDayActivityKitFeatureGate.currentLeaveActionEnabled else {
            await endAllActiveActivities()
            return .updateUnavailable
        }
        guard await optInResolver.isCurrentLeaveActionOptedIn() else {
            await endAllActiveActivities()
            return .updateUnavailable
        }
        guard await transport.authorization() == .authorized else {
            await endAllActiveActivities()
            return .updateUnavailable
        }
        guard let candidate = await currentCandidate(now: now) else {
            await endAllActiveActivities()
            return .updateUnavailable
        }
        let active = await transport.activeActivities()
        let matching = active.filter { $0.candidate.hasSameTarget(as: candidate) }
        guard matching.count == 1 else {
            await end(active)
            return .updateUnavailable
        }
        guard case .success = await TrustedDayActivityKitCandidateValidator.canUpdate(matching[0].candidate, with: candidate, now: now) else {
            await end(active)
            return .updateUnavailable
        }
        await transport.update(id: matching[0].id, candidate: candidate)
        await end(active.filter { $0.id != matching[0].id })
        return .updated
    }

    func endFromTrustedProjection() async -> TrustedDayActivityKitResultReceipt {
        let active = await transport.activeActivities()
        guard !active.isEmpty else { return .endUnavailable }
        await end(active)
        return .ended
    }

    static func currentUnavailableReasons() -> [TrustedDayActivityKitRuntimeUnavailable] {
        [.featureFlagDisabled, .trustedProjectionIntegrationMissing, .currentLeavePlanResolutionMissing]
    }

    private func currentCandidate(now: Date) async -> TrustedDayActivityKitFixtureCandidate? {
        guard let authority = await authorityResolver.resolveCurrentLeaveAuthority(at: now) else { return nil }
        return try? await TrustedDayActivityKitCandidateValidator.prepare(
            optedIn: true,
            projectionCurrent: authority.projectionCurrent,
            leavePlan: authority.leavePlan,
            reviewRequest: authority.reviewRequest,
            now: now
        ).get()
    }

    private func endAllActiveActivities() async {
        let active = await transport.activeActivities()
        await end(active)
    }

    private func end(_ active: [TrustedDayActivityKitActiveActivity]) async {
        for activity in active {
            await transport.end(id: activity.id, candidate: activity.candidate)
        }
    }
}

/// The ActivityKit implementation has no persistence and no source access.
/// Relaunch reconciliation comes from ActivityKit's app-owned active set.
@available(iOS 16.1, *)
@MainActor
private final class TrustedDayActivityKitProductionTransport: TrustedDayActivityKitTransport {
    func authorization() async -> TrustedDayActivityKitAuthorization {
        ActivityAuthorizationInfo().areActivitiesEnabled ? .authorized : .unavailable
    }

    func activeActivities() async -> [TrustedDayActivityKitActiveActivity] {
        Activity<TrustedDayCurrentActionActivityAttributes>.activities.map { activity in
            .init(
                id: activity.id,
                candidate: .init(
                    attributes: activity.attributes,
                    content: activity.content.state,
                    staleDate: activity.content.state.countdownEnd
                )
            )
        }
    }

    func request(_ candidate: TrustedDayActivityKitFixtureCandidate) async throws -> String {
        let activity = try Activity.request(
            attributes: candidate.attributes,
            content: ActivityContent(state: candidate.content, staleDate: candidate.staleDate),
            pushType: nil
        )
        return activity.id
    }

    func update(id: String, candidate: TrustedDayActivityKitFixtureCandidate) async {
        guard let activity = Activity<TrustedDayCurrentActionActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.update(ActivityContent(state: candidate.content, staleDate: candidate.staleDate))
    }

    func end(id: String, candidate: TrustedDayActivityKitFixtureCandidate) async {
        guard let activity = Activity<TrustedDayCurrentActionActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        await activity.end(ActivityContent(state: candidate.content, staleDate: candidate.staleDate), dismissalPolicy: .immediate)
    }

    func endAllOwnedActivities() async {
        for activity in Activity<TrustedDayCurrentActionActivityAttributes>.activities {
            await activity.end(
                ActivityContent(state: activity.content.state, staleDate: activity.content.state.countdownEnd),
                dismissalPolicy: .immediate
            )
        }
    }
}

#if DEBUG
/// Test-only construction path. A production mount must live beside the trusted
/// projection owner so it can issue the private authority above; none exists
/// in this release slice yet.
@available(iOS 16.1, *)
enum TrustedDayActivityKitFixtureHostAdapterIssuer {
    static func make(
        authority: TrustedDayActivityKitFixtureAuthority,
        optInResolver: any TrustedDayActivityKitLocalOptInResolving,
        transport: any TrustedDayActivityKitTransport,
        clock: @escaping @Sendable () -> Date
    ) -> TrustedDayActivityKitHostAdapter {
        TrustedDayActivityKitHostAdapter(
            authorityResolver: FixtureAuthorityResolver(authority: authority),
            optInResolver: optInResolver,
            transport: transport,
            clock: clock
        )
    }

    private actor FixtureAuthorityResolver: TrustedDayActivityKitTrustedAuthorityResolving {
        let authority: TrustedDayActivityKitFixtureAuthority
        init(authority: TrustedDayActivityKitFixtureAuthority) { self.authority = authority }
        func resolveCurrentLeaveAuthority(at _: Date) async -> TrustedDayActivityKitTrustedAuthority? {
            .init(
                projectionCurrent: authority.projectionCurrent,
                leavePlan: authority.leavePlan,
                reviewRequest: authority.reviewRequest
            )
        }
    }
}
#endif
