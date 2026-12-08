import CryptoKit
import Foundation
import Testing
@testable import Minder

struct TrustedIngressContractTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let digest = String(repeating: "a", count: 64)
    private let sourceDigest = String(repeating: "b", count: 64)

    @Test func forwardingUsesConfiguredSourceAndReviewOnlyProposal() {
        let result = TrustedIngressReconciler.reconcile(envelope(), into: state(), now: now)
        guard case .accepted(let proposal) = result.status else { Issue.record("expected proposal"); return }
        #expect(proposal.kind == .intakeReview)
        #expect(proposal.authority == .reviewOnly)
        #expect(result.receipt?.scopeID == id("scope"))
    }

    @Test func exactReplaySurvivesExpiredRetentionButNewExpiredItemFails() {
        let first = TrustedIngressReconciler.reconcile(envelope(retention: now.addingTimeInterval(1)), into: state(), now: now)
        let replay = TrustedIngressReconciler.reconcile(envelope(retention: now.addingTimeInterval(1)), into: first.state, now: now.addingTimeInterval(2))
        let expired = TrustedIngressReconciler.reconcile(envelope(operation: "new", retention: now), into: state(), now: now)
        #expect(replay.status == .replay)
        #expect(expired.status == .localFallback(.unboundedRetention))
    }

    @Test func hostedNeedsLocalExactAuthorityAndRejectsSubstitution() {
        let hosted = hostedEnvelope()
        #expect(TrustedIngressReconciler.reconcile(hosted, into: state(channel: .hostedAIFallback, hosted: hostedAuthority(for: hosted)), now: now).status == .localFallback(.hostedAuthorityBridgeUnavailable))
        let altered = hostedEnvelope(content: sourceDigest)
        #expect(TrustedIngressReconciler.reconcile(altered, into: state(channel: .hostedAIFallback, hosted: hostedAuthority(for: hosted)), now: now).status == .localFallback(.hostedAuthorityInvalid))
        #expect(TrustedIngressReconciler.reconcile(hosted, into: state(channel: .hostedAIFallback), now: now).status == .localFallback(.hostedAuthorityInvalid))
    }

    @Test func signedCommandNeedsSeparateLocalVerificationReceipt() {
        let command = signedEnvelope()
        #expect(TrustedIngressReconciler.reconcile(command, into: state(channel: .signedAutomation), now: now).status == .localFallback(.invalidSignedCommand))
        let receipt = verification(for: command)
        #expect(TrustedIngressReconciler.reconcile(command, into: state(channel: .signedAutomation, verification: receipt), now: now).status == .localFallback(.signatureVerificationBridgeUnavailable))
        let changed = signedEnvelope(content: sourceDigest)
        #expect(TrustedIngressReconciler.reconcile(changed, into: state(channel: .signedAutomation, verification: receipt), now: now).status == .localFallback(.invalidSignedCommand))
    }

    @Test func signedCapabilityVersionNonceAndVerificationTimeFailClosed() {
        let unknown = signedEnvelope(capabilityVersion: 2)
        #expect(TrustedIngressReconciler.reconcile(unknown, into: state(channel: .signedAutomation), now: now).status == .localFallback(.invalidSignedCommand))
        let future = signedEnvelope()
        #expect(TrustedIngressReconciler.reconcile(future, into: state(channel: .signedAutomation), now: now).status == .localFallback(.invalidSignedCommand))
        let unsupportedAuthority = signedEnvelope(authorityVersion: 2)
        #expect(TrustedIngressReconciler.reconcile(unsupportedAuthority, into: state(channel: .signedAutomation), now: now).status == .localFallback(.invalidSignedCommand))
        let unsupportedAlgorithm = signedEnvelope()
        #expect(TrustedIngressReconciler.reconcile(unsupportedAlgorithm, into: state(channel: .signedAutomation), now: now).status == .localFallback(.invalidSignedCommand))
    }

    @Test func lifecyclePurgesAuthorityReceiptsAndBlocksResurrection() {
        let command = signedEnvelope()
        let initial = state(channel: .signedAutomation, verification: verification(for: command))
        let accepted = TrustedIngressReconciler.reconcile(command, into: initial, now: now)
        let receipt = TrustedIngressLifecycleTransitionFixtureIssuer.issueFixture(sourceID: id("source"), prior: .active, next: .revoked, commandID: id("revoke"), operationID: id("revoke-operation"), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let revoked = TrustedIngressReconciler.transition(.revoked, sourceID: id("source"), receipt: receipt, in: accepted.state, now: now)
        #expect(revoked.state.receipts.isEmpty && revoked.state.signatureVerificationReceipts.isEmpty && revoked.state.usedNonces.isEmpty)
        let invalid = TrustedIngressLifecycleTransitionFixtureIssuer.issueFixture(sourceID: id("source"), prior: .revoked, next: .active, commandID: id("again"), operationID: id("again-operation"), issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        #expect(TrustedIngressReconciler.transition(.active, sourceID: id("source"), receipt: invalid, in: revoked.state, now: now).status == .localFallback(.invalidLifecycleTransition))
    }

    @Test func restoredStateDiscardsForgedOrPreviouslyVerifiedCryptoReceipts() throws {
        let command = signedEnvelope()
        let verified = state(channel: .signedAutomation, verification: verification(for: command))
        let encoded = try JSONEncoder().encode(verified)
        #expect(String(decoding: encoded, as: UTF8.self).contains("signatureVerificationReceipts") == false)

        var forged = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        forged["signatureVerificationReceipts"] = ["operation": ["canonicalPayloadDigest": digest]]
        let restored = try JSONDecoder().decode(TrustedIngressState.self, from: JSONSerialization.data(withJSONObject: forged))
        #expect(restored.signatureVerificationReceipts.isEmpty)
        #expect(TrustedIngressReconciler.reconcile(command, into: restored, now: now).status == .localFallback(.invalidSignedCommand))
    }

    private var target: TrustedIngressExactTarget { .init(opaqueTargetID: "activity", proposalKind: "activity") }
    private func id(_ value: String) -> TrustedIngressID { .init(opaqueValue: value) }
    private func scope() -> TrustedIngressScope { .init(accountID: id("account"), scopeID: id("scope"), scopeDigest: digest) }
    private func state(channel: TrustedIngressChannel = .forwardedEmail, hosted: TrustedIngressHostedAuthority? = nil, verification: TrustedIngressLocalCryptoVerificationReceipt? = nil) -> TrustedIngressState {
        let source = TrustedIngressSourceConfiguration(sourceID: id("source"), channel: channel, scope: scope(), lifecycle: .active, providerState: .available, senderVerification: .verified, identityVerification: .verified)
        return .init(sources: [id("source"): source], hostedAuthorities: hosted.map { [$0.authorityID: $0] } ?? [:], signatureVerificationReceipts: verification.map { [$0.operationID: $0] } ?? [:])
    }
    private func envelope(operation: String = "operation", channel: TrustedIngressChannel = .forwardedEmail, content: String? = nil, retention: Date? = nil, hostedID: TrustedIngressID? = nil) -> TrustedIngressEnvelope {
        .init(envelopeID: id("envelope"), operationID: id(operation), channel: channel, sourceID: id("source"), scope: scope(), senderVerification: .verified, identityVerification: .verified, exactTarget: target, contentDigest: content ?? digest, sourceDigest: sourceDigest, receivedAt: now, retentionExpiresAt: retention ?? now.addingTimeInterval(60), hostedAuthorityID: hostedID)
    }
    private func hostedEnvelope(content: String? = nil) -> TrustedIngressEnvelope { envelope(channel: .hostedAIFallback, content: content, hostedID: id("hosted")) }
    private func hostedAuthority(for envelope: TrustedIngressEnvelope) -> TrustedIngressHostedAuthority {
        let consent = TrustedIngressConsentAuthority(version: 1, consentID: id("consent"), affirmative: true, channel: envelope.channel, sourceID: envelope.sourceID, scope: envelope.scope, target: envelope.exactTarget, contentDigest: envelope.contentDigest, sourceDigest: envelope.sourceDigest, grantedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        return .init(version: 1, authorityID: id("hosted"), processorID: id("processor"), providerEvidenceID: id("provider"), dataAuthorityID: id("data"), allowanceEvidenceID: id("allowance"), allowanceVersion: 1, allowedDataClass: "minimal-fields", purpose: "propose", localInsufficiencyObserved: true, channel: envelope.channel, sourceID: envelope.sourceID, scope: envelope.scope, target: envelope.exactTarget, contentDigest: envelope.contentDigest, sourceDigest: envelope.sourceDigest, consent: consent, grantedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
    }
    private func signedEnvelope(capabilityVersion: Int = 1, authorityVersion: Int = 1, content: String? = nil) -> TrustedIngressEnvelope {
        let seed = envelope(channel: .signedAutomation, content: content)
        let authority = TrustedIngressSignatureAuthority(version: authorityVersion, signerIdentityID: id("signer"), keyReferenceID: id("key"), signatureMaterialReferenceID: id("material"))
        let command = TrustedIngressSignedCommand(capabilityVersion: capabilityVersion, capability: .draftExactTarget, nonce: id("nonce"), canonicalPayloadDigest: digest, authority: authority)
        let unsigned = TrustedIngressEnvelope(envelopeID: seed.envelopeID, operationID: seed.operationID, channel: seed.channel, sourceID: seed.sourceID, scope: seed.scope, senderVerification: .verified, identityVerification: .verified, exactTarget: seed.exactTarget, contentDigest: seed.contentDigest, sourceDigest: seed.sourceDigest, receivedAt: seed.receivedAt, retentionExpiresAt: seed.retentionExpiresAt, signedCommand: command)
        let source = TrustedIngressSourceConfiguration(sourceID: id("source"), channel: .signedAutomation, scope: scope(), lifecycle: .active, providerState: .available, senderVerification: .verified, identityVerification: .verified)
        let payload = TrustedIngressCanonicalSignedCommandPayload.make(envelope: unsigned, source: source, algorithm: "ed25519", dataClass: "minimal-fields", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))!.digest()!
        let bound = TrustedIngressSignedCommand(capabilityVersion: capabilityVersion, capability: .draftExactTarget, nonce: id("nonce"), canonicalPayloadDigest: payload, authority: authority)
        return .init(envelopeID: seed.envelopeID, operationID: seed.operationID, channel: seed.channel, sourceID: seed.sourceID, scope: seed.scope, senderVerification: .verified, identityVerification: .verified, exactTarget: seed.exactTarget, contentDigest: seed.contentDigest, sourceDigest: seed.sourceDigest, receivedAt: seed.receivedAt, retentionExpiresAt: seed.retentionExpiresAt, signedCommand: bound)
    }
    private func verification(for envelope: TrustedIngressEnvelope, verifiedAt: Date? = nil, algorithm: String = "ed25519") -> TrustedIngressLocalCryptoVerificationReceipt {
        let key = Curve25519.Signing.PrivateKey(); let source = TrustedIngressSourceConfiguration(sourceID: id("source"), channel: .signedAutomation, scope: scope(), lifecycle: .active, providerState: .available, senderVerification: .verified, identityVerification: .verified)
        let payload = TrustedIngressCanonicalSignedCommandPayload.make(envelope: envelope, source: source, algorithm: algorithm, dataClass: "minimal-fields", issuedAt: verifiedAt ?? now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))!
        let bytes = payload.encoded()!; let signed = TrustedIngressSignedCommandFixture(encodedPayload: bytes, signature: try! key.signature(for: bytes)); var verifier = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
        return try! verifier.verifyFixture(expected: payload, signed: signed, now: now).get()
    }
}
