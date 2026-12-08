import Foundation

/// These are untrusted fixture shapes. They retain opaque bindings and digests,
/// never message bodies, addresses, folder names, queries, or provider tokens.
enum TrustedIngressRemoteAdapterFailure: Error, Equatable, Sendable {
    case runtimeAuthorityUnavailable
    case providerVerificationIncomplete
    case bindingMismatch
    case deliveryRejected
    case bounced
    case abuseBlocked
    case deleted
    case scopeEscalation
    case cursorCollision
    case inactiveLifecycle
    case consentMissing
    case allowanceUnavailable
    case retentionInvalid
    case providerOutage
    case localFallbackRequired
}
enum TrustedIngressRemoteAdapterResult: Equatable, Sendable { case unavailable(TrustedIngressRemoteAdapterFailure) }

enum TrustedIngressForwardingFixtureState: Sendable { case delivered, rejected, bounced, abuseBlocked, deleted }
struct TrustedIngressForwardingFixture: Sendable {
    let sourceID: TrustedIngressID
    let recipientScope: TrustedIngressScope
    let senderBindingDigest: String
    let sourceDigest: String
    let providerVerificationFixture: Bool
    let state: TrustedIngressForwardingFixtureState
}

enum TrustedIngressMailboxFixtureLifecycle: Sendable { case active, revoked, disconnected, deleted }
struct TrustedIngressMailboxFixture: Sendable {
    let accountID: TrustedIngressID
    let scope: TrustedIngressScope
    let queryDigest: String
    let historyCursor: TrustedIngressID
    let lifecycle: TrustedIngressMailboxFixtureLifecycle
    let contentMinimized: Bool
}

enum TrustedIngressHostedFixtureOutage: Equatable, Sendable { case none, providerUnavailable }
struct TrustedIngressHostedAIFixture: Sendable {
    let providerID: TrustedIngressID
    let modelID: TrustedIngressID
    let schemaVersion: Int
    let dataClass: String
    let consentAffirmative: Bool
    let allowanceAvailable: Bool
    let retentionExpiresAt: Date
    let outage: TrustedIngressHostedFixtureOutage
    let localFallbackAvailable: Bool
}

/// Fixture validation is intentionally not a route to reconciliation or state.
enum TrustedIngressRemoteAdapterFixtureValidator {
    static func forwarding(_ fixture: TrustedIngressForwardingFixture, configured: TrustedIngressSourceConfiguration) -> TrustedIngressRemoteAdapterResult {
        guard fixture.sourceID == configured.sourceID, fixture.recipientScope == configured.scope, fixture.sourceDigest.count == 64, fixture.senderBindingDigest.count == 64 else { return .unavailable(.bindingMismatch) }
        guard fixture.providerVerificationFixture, configured.providerState == .available, configured.senderVerification == .verified, configured.identityVerification == .verified else { return .unavailable(.providerVerificationIncomplete) }
        switch fixture.state {
        case .delivered: return .unavailable(.runtimeAuthorityUnavailable)
        case .rejected: return .unavailable(.deliveryRejected)
        case .bounced: return .unavailable(.bounced)
        case .abuseBlocked: return .unavailable(.abuseBlocked)
        case .deleted: return .unavailable(.deleted)
        }
    }

    static func mailbox(_ fixture: TrustedIngressMailboxFixture, configured: TrustedIngressSourceConfiguration, priorCursor: TrustedIngressID?) -> TrustedIngressRemoteAdapterResult {
        guard fixture.accountID == configured.scope.accountID, fixture.scope == configured.scope else { return .unavailable(.scopeEscalation) }
        guard fixture.contentMinimized else { return .unavailable(.scopeEscalation) }
        guard fixture.lifecycle == .active else { return .unavailable(.inactiveLifecycle) }
        guard fixture.historyCursor != priorCursor else { return .unavailable(.cursorCollision) }
        return .unavailable(.runtimeAuthorityUnavailable)
    }

    static func hostedAI(_ fixture: TrustedIngressHostedAIFixture, now: Date) -> TrustedIngressRemoteAdapterResult {
        guard fixture.consentAffirmative else { return .unavailable(.consentMissing) }
        guard fixture.allowanceAvailable else { return .unavailable(.allowanceUnavailable) }
        guard fixture.retentionExpiresAt > now else { return .unavailable(.retentionInvalid) }
        guard fixture.outage == .none else { return fixture.localFallbackAvailable ? .unavailable(.localFallbackRequired) : .unavailable(.providerOutage) }
        guard fixture.localFallbackAvailable else { return .unavailable(.localFallbackRequired) }
        return .unavailable(.runtimeAuthorityUnavailable)
    }

    static func runtimeAvailability() -> TrustedIngressRemoteAdapterFailure { .runtimeAuthorityUnavailable }
}
