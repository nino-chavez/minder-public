import CryptoKit
import Foundation
import Testing
@testable import Minder

struct TrustedIngressAdapterCryptoTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let digest = String(repeating: "a", count: 64)
    private func id(_ value: String) -> TrustedIngressID { .init(opaqueValue: value) }
    private func payload(operation: String = "operation", key: String = "key", material: String = "material", nonce: String = "nonce", algorithm: String = "ed25519", issuedAt: Date? = nil, expiresAt: Date? = nil) -> TrustedIngressCanonicalSignedCommandPayload {
        .init(operationID: id(operation), envelopeID: id("envelope"), schemaVersion: 1, channel: .signedAutomation, sourceID: id("source"), scope: .init(accountID: id("account"), scopeID: id("scope"), scopeDigest: digest), target: .init(opaqueTargetID: "target", proposalKind: "review"), contentDigest: digest, sourceDigest: String(repeating: "b", count: 64), envelopeSenderVerification: .verified, envelopeIdentityVerification: .verified, configuredProviderState: .available, configuredSenderVerification: .verified, configuredIdentityVerification: .verified, configuredLifecycle: .active, receivedAt: now, retentionExpiresAt: now.addingTimeInterval(60), rateState: .permitted, capabilityVersion: 1, capability: .draftExactTarget, signerIdentityID: id("signer"), keyReferenceID: id(key), signatureMaterialReferenceID: id(material), authorityVersion: 1, algorithm: algorithm, nonce: id(nonce), issuedAt: issuedAt ?? now.addingTimeInterval(-1), expiresAt: expiresAt ?? now.addingTimeInterval(60), dataClass: "minimal-fields")
    }
    private func signed(_ payload: TrustedIngressCanonicalSignedCommandPayload, by key: Curve25519.Signing.PrivateKey) -> TrustedIngressSignedCommandFixture { .init(encodedPayload: payload.encoded()!, signature: try! key.signature(for: payload.encoded()!)) }

    @Test func canonicalSignatureBindsEveryExecutionFieldAndRejectsSubstitution() {
        let key = Curve25519.Signing.PrivateKey(); let base = payload(); let fixture = signed(base, by: key)
        var verifier = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
        guard case .success(let receipt) = verifier.verifyFixture(expected: base, signed: fixture, now: now) else { Issue.record("expected receipt"); return }
        #expect(receipt.operationID == id("operation") && receipt.nonce == id("nonce"))
        for substituted in [payload(operation: "other"), payload(key: "other"), payload(material: "other"), payload(nonce: "other"), payload(issuedAt: now.addingTimeInterval(-2)), payload(expiresAt: now.addingTimeInterval(120))] {
            var fresh = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
            #expect(fresh.verifyFixture(expected: substituted, signed: fixture, now: now) == .failure(.invalidPayload))
        }
    }

    @Test func cryptoRejectsWrongKeySignatureAlgorithmVersionReplayAndTime() {
        let key = Curve25519.Signing.PrivateKey(); let other = Curve25519.Signing.PrivateKey(); let base = payload(); let fixture = signed(base, by: key)
        var wrongKey = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): other.publicKey.rawRepresentation])
        #expect(wrongKey.verifyFixture(expected: base, signed: fixture, now: now) == .failure(.invalidSignature))
        var unsupported = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
        #expect(unsupported.verifyFixture(expected: payload(algorithm: "rsa"), signed: fixture, now: now) == .failure(.unsupportedAlgorithm))
        var replay = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
        #expect({ _ = replay.verifyFixture(expected: base, signed: fixture, now: now); return replay.verifyFixture(expected: base, signed: fixture, now: now) }() == .failure(.replay))
        var expired = TrustedIngressLocalCryptoVerifier(fixturePublicKeys: [id("key"): key.publicKey.rawRepresentation])
        #expect(expired.verifyFixture(expected: base, signed: fixture, now: base.expiresAt) == .failure(.invalidTime))
        #expect(TrustedIngressRuntimeCryptoAuthority.verify() == .failure(.runtimeAuthorityUnavailable))
    }
}
