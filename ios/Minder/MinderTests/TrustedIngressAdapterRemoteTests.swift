import Foundation
import Testing
@testable import Minder

struct TrustedIngressAdapterRemoteTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let digest = String(repeating: "a", count: 64)
    private func id(_ value: String) -> TrustedIngressID { .init(opaqueValue: value) }
    private var scope: TrustedIngressScope { .init(accountID: id("account"), scopeID: id("scope"), scopeDigest: digest) }
    private var source: TrustedIngressSourceConfiguration { .init(sourceID: id("source"), channel: .forwardedEmail, scope: scope, lifecycle: .active, providerState: .available, senderVerification: .verified, identityVerification: .verified) }

    @Test func forwardingRejectsSpoofBounceAbuseAndDeletionWithoutCreatingAuthority() {
        let base = TrustedIngressForwardingFixture(sourceID: id("source"), recipientScope: scope, senderBindingDigest: digest, sourceDigest: digest, providerVerificationFixture: true, state: .delivered)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.forwarding(base, configured: source) == .unavailable(.runtimeAuthorityUnavailable))
        let unverified = TrustedIngressForwardingFixture(sourceID: id("source"), recipientScope: scope, senderBindingDigest: digest, sourceDigest: digest, providerVerificationFixture: false, state: .delivered)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.forwarding(unverified, configured: source) == .unavailable(.providerVerificationIncomplete))
        let untrustedSource = TrustedIngressSourceConfiguration(sourceID: id("source"), channel: .forwardedEmail, scope: scope, lifecycle: .active, providerState: .available, senderVerification: .pending, identityVerification: .verified)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.forwarding(base, configured: untrustedSource) == .unavailable(.providerVerificationIncomplete))
        let spoof = TrustedIngressForwardingFixture(sourceID: id("other"), recipientScope: scope, senderBindingDigest: digest, sourceDigest: digest, providerVerificationFixture: true, state: .delivered)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.forwarding(spoof, configured: source) == .unavailable(.bindingMismatch))
        for (state, failure) in [(TrustedIngressForwardingFixtureState.rejected, TrustedIngressRemoteAdapterFailure.deliveryRejected), (.bounced, .bounced), (.abuseBlocked, .abuseBlocked), (.deleted, .deleted)] {
            let item = TrustedIngressForwardingFixture(sourceID: id("source"), recipientScope: scope, senderBindingDigest: digest, sourceDigest: digest, providerVerificationFixture: true, state: state)
            #expect(TrustedIngressRemoteAdapterFixtureValidator.forwarding(item, configured: source) == .unavailable(failure))
        }
    }

    @Test func mailboxFailsClosedOnScopeCursorAndLifecycleChanges() {
        let active = TrustedIngressMailboxFixture(accountID: id("account"), scope: scope, queryDigest: digest, historyCursor: id("cursor"), lifecycle: .active, contentMinimized: true)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.mailbox(active, configured: source, priorCursor: nil) == .unavailable(.runtimeAuthorityUnavailable))
        #expect(TrustedIngressRemoteAdapterFixtureValidator.mailbox(active, configured: source, priorCursor: id("cursor")) == .unavailable(.cursorCollision))
        let wider = TrustedIngressMailboxFixture(accountID: id("other"), scope: scope, queryDigest: digest, historyCursor: id("new"), lifecycle: .active, contentMinimized: true)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.mailbox(wider, configured: source, priorCursor: nil) == .unavailable(.scopeEscalation))
        let revoked = TrustedIngressMailboxFixture(accountID: id("account"), scope: scope, queryDigest: digest, historyCursor: id("new"), lifecycle: .revoked, contentMinimized: true)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.mailbox(revoked, configured: source, priorCursor: nil) == .unavailable(.inactiveLifecycle))
    }

    @Test func hostedAIFailsClosedForConsentAllowanceRetentionOutageAndFallback() {
        let base = TrustedIngressHostedAIFixture(providerID: id("provider"), modelID: id("model"), schemaVersion: 1, dataClass: "minimal-fields", consentAffirmative: true, allowanceAvailable: true, retentionExpiresAt: now.addingTimeInterval(60), outage: .none, localFallbackAvailable: true)
        #expect(TrustedIngressRemoteAdapterFixtureValidator.hostedAI(base, now: now) == .unavailable(.runtimeAuthorityUnavailable))
        #expect(TrustedIngressRemoteAdapterFixtureValidator.hostedAI(.init(providerID: base.providerID, modelID: base.modelID, schemaVersion: 1, dataClass: base.dataClass, consentAffirmative: false, allowanceAvailable: true, retentionExpiresAt: base.retentionExpiresAt, outage: .none, localFallbackAvailable: true), now: now) == .unavailable(.consentMissing))
        #expect(TrustedIngressRemoteAdapterFixtureValidator.hostedAI(.init(providerID: base.providerID, modelID: base.modelID, schemaVersion: 1, dataClass: base.dataClass, consentAffirmative: true, allowanceAvailable: false, retentionExpiresAt: base.retentionExpiresAt, outage: .none, localFallbackAvailable: true), now: now) == .unavailable(.allowanceUnavailable))
        #expect(TrustedIngressRemoteAdapterFixtureValidator.hostedAI(.init(providerID: base.providerID, modelID: base.modelID, schemaVersion: 1, dataClass: base.dataClass, consentAffirmative: true, allowanceAvailable: true, retentionExpiresAt: now, outage: .none, localFallbackAvailable: true), now: now) == .unavailable(.retentionInvalid))
        #expect(TrustedIngressRemoteAdapterFixtureValidator.hostedAI(.init(providerID: base.providerID, modelID: base.modelID, schemaVersion: 1, dataClass: base.dataClass, consentAffirmative: true, allowanceAvailable: true, retentionExpiresAt: base.retentionExpiresAt, outage: .providerUnavailable, localFallbackAvailable: true), now: now) == .unavailable(.localFallbackRequired))
    }

    @Test func lifecycleNeedsOpaqueCurrentReceiptAndRejectsCallerAssertion() {
        let initial = TrustedIngressState(sources: [id("source"): source])
        #expect(TrustedIngressReconciler.transition(.revoked, sourceID: id("source"), authority: .localUserConfirmed(sourceID: id("source"), commandID: id("crafted")), in: initial).status == .localFallback(.invalidLifecycleAuthority))
        let expired = TrustedIngressLifecycleTransitionFixtureIssuer.issueFixture(sourceID: id("source"), prior: .active, next: .revoked, commandID: id("revoke"), operationID: id("op"), issuedAt: now.addingTimeInterval(-2), expiresAt: now.addingTimeInterval(-1))
        #expect(TrustedIngressReconciler.transition(.revoked, sourceID: id("source"), receipt: expired, in: initial, now: now).status == .localFallback(.invalidLifecycleAuthority))
        let valid = TrustedIngressLifecycleTransitionFixtureIssuer.issueFixture(sourceID: id("source"), prior: .active, next: .revoked, commandID: id("revoke"), operationID: id("op"), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let revoked = TrustedIngressReconciler.transition(.revoked, sourceID: id("source"), receipt: valid, in: initial, now: now)
        #expect(revoked.state.sources[id("source")]?.lifecycle == .revoked)
        #expect(TrustedIngressReconciler.transition(.revoked, sourceID: id("source"), receipt: valid, in: revoked.state, now: now).status == .localFallback(.replayCollision))
    }
}
