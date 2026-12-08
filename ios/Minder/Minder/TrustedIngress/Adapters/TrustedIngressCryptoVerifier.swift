import CryptoKit
import Foundation

/// Canonical bytes bind every execution-relevant value using opaque IDs/digests.
struct TrustedIngressCanonicalSignedCommandPayload: Codable, Equatable, Sendable {
    let operationID: TrustedIngressID; let envelopeID: TrustedIngressID; let schemaVersion: Int; let channel: TrustedIngressChannel; let sourceID: TrustedIngressID; let scope: TrustedIngressScope; let target: TrustedIngressExactTarget; let contentDigest: String; let sourceDigest: String; let envelopeSenderVerification: TrustedIngressVerification; let envelopeIdentityVerification: TrustedIngressVerification; let configuredProviderState: TrustedIngressProviderState; let configuredSenderVerification: TrustedIngressVerification; let configuredIdentityVerification: TrustedIngressVerification; let configuredLifecycle: TrustedIngressLifecycle; let receivedAt: Date; let retentionExpiresAt: Date; let rateState: TrustedIngressRateState; let capabilityVersion: Int; let capability: TrustedIngressAutomationCapability; let signerIdentityID: TrustedIngressID; let keyReferenceID: TrustedIngressID; let signatureMaterialReferenceID: TrustedIngressID; let authorityVersion: Int; let algorithm: String; let nonce: TrustedIngressID; let issuedAt: Date; let expiresAt: Date; let dataClass: String
    static func make(envelope: TrustedIngressEnvelope, source: TrustedIngressSourceConfiguration, algorithm: String, dataClass: String, issuedAt: Date, expiresAt: Date) -> Self? {
        guard let command = envelope.signedCommand else { return nil }
        return .init(operationID: envelope.operationID, envelopeID: envelope.envelopeID, schemaVersion: envelope.schemaVersion, channel: envelope.channel, sourceID: envelope.sourceID, scope: envelope.scope, target: envelope.exactTarget, contentDigest: envelope.contentDigest, sourceDigest: envelope.sourceDigest, envelopeSenderVerification: envelope.senderVerification, envelopeIdentityVerification: envelope.identityVerification, configuredProviderState: source.providerState, configuredSenderVerification: source.senderVerification, configuredIdentityVerification: source.identityVerification, configuredLifecycle: source.lifecycle, receivedAt: envelope.receivedAt, retentionExpiresAt: envelope.retentionExpiresAt, rateState: envelope.rateState, capabilityVersion: command.capabilityVersion, capability: command.capability, signerIdentityID: command.authority.signerIdentityID, keyReferenceID: command.authority.keyReferenceID, signatureMaterialReferenceID: command.authority.signatureMaterialReferenceID, authorityVersion: command.authority.version, algorithm: algorithm, nonce: command.nonce, issuedAt: issuedAt, expiresAt: expiresAt, dataClass: dataClass)
    }
    func encoded() -> Data? { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return try? encoder.encode(self) }
    func digest() -> String? { encoded().map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() } }
}

/// Untrusted transport bytes: no caller-controlled validity assertion exists.
#if DEBUG
struct TrustedIngressSignedCommandFixture: Sendable { let encodedPayload: Data; let signature: Data }
#endif
enum TrustedIngressCryptoVerificationFailure: Error, Equatable, Sendable { case runtimeAuthorityUnavailable, unsupportedAlgorithm, unsupportedSchema, unknownKey, invalidTime, invalidPayload, invalidSignature, replay }

/// Opaque verifier-issued evidence. It is unavailable to callers for fabrication.
/// This is in-memory verifier output, not durable input. Removing `Codable` is
/// intentional: restoring a process must require a fresh provider verification.
struct TrustedIngressLocalCryptoVerificationReceipt: Equatable, Sendable {
    let operationID: TrustedIngressID; let sourceID: TrustedIngressID; let signerIdentityID: TrustedIngressID; let keyReferenceID: TrustedIngressID; let canonicalPayloadDigest: String; let nonce: TrustedIngressID; let verifiedAt: Date; let expiresAt: Date
    private let payload: TrustedIngressCanonicalSignedCommandPayload
    private init(payload: TrustedIngressCanonicalSignedCommandPayload, verifiedAt: Date, digest: String) { operationID = payload.operationID; sourceID = payload.sourceID; signerIdentityID = payload.signerIdentityID; keyReferenceID = payload.keyReferenceID; canonicalPayloadDigest = digest; nonce = payload.nonce; self.verifiedAt = verifiedAt; expiresAt = payload.expiresAt; self.payload = payload }
#if DEBUG
    fileprivate static func issueFixture(payload: TrustedIngressCanonicalSignedCommandPayload, verifiedAt: Date, digest: String) -> Self { .init(payload: payload, verifiedAt: verifiedAt, digest: digest) }
#endif
    func matches(envelope: TrustedIngressEnvelope, source: TrustedIngressSourceConfiguration, now: Date) -> Bool { guard verifiedAt <= now, now < expiresAt, let expected = TrustedIngressCanonicalSignedCommandPayload.make(envelope: envelope, source: source, algorithm: payload.algorithm, dataClass: payload.dataClass, issuedAt: payload.issuedAt, expiresAt: payload.expiresAt), let digest = expected.digest() else { return false }; return expected == payload && digest == canonicalPayloadDigest }
}

/// Fixture-only CryptoKit verifier. Production has no signer registration bridge.
#if DEBUG
struct TrustedIngressLocalCryptoVerifier {
    static let algorithm = "ed25519"
    private let fixturePublicKeys: [TrustedIngressID: Curve25519.Signing.PublicKey]
    private var usedNonces: Set<TrustedIngressID> = []
    init(fixturePublicKeys: [TrustedIngressID: Data]) { self.fixturePublicKeys = fixturePublicKeys.reduce(into: [:]) { result, item in if let key = try? Curve25519.Signing.PublicKey(rawRepresentation: item.value) { result[item.key] = key } } }
    mutating func verifyFixture(expected: TrustedIngressCanonicalSignedCommandPayload, signed: TrustedIngressSignedCommandFixture, now: Date) -> Result<TrustedIngressLocalCryptoVerificationReceipt, TrustedIngressCryptoVerificationFailure> {
        guard expected.algorithm == Self.algorithm else { return .failure(.unsupportedAlgorithm) }
        guard expected.schemaVersion == TrustedIngressEnvelope.schemaVersion, expected.authorityVersion == 1, expected.capabilityVersion == 1 else { return .failure(.unsupportedSchema) }
        guard expected.issuedAt <= now, now < expected.expiresAt else { return .failure(.invalidTime) }
        guard !usedNonces.contains(expected.nonce) else { return .failure(.replay) }
        guard let canonical = expected.encoded(), canonical == signed.encodedPayload, let decoded = try? JSONDecoder().decode(TrustedIngressCanonicalSignedCommandPayload.self, from: signed.encodedPayload), decoded == expected else { return .failure(.invalidPayload) }
        guard let key = fixturePublicKeys[expected.keyReferenceID] else { return .failure(.unknownKey) }
        guard key.isValidSignature(signed.signature, for: canonical) else { return .failure(.invalidSignature) }
        usedNonces.insert(expected.nonce)
        return .success(.issueFixture(payload: expected, verifiedAt: now, digest: expected.digest()!))
    }
}
#endif

/// Production has no trusted signer/key registry yet. It cannot mint receipts.
enum TrustedIngressRuntimeCryptoAuthority {
    static func verify() -> Result<TrustedIngressLocalCryptoVerificationReceipt, TrustedIngressCryptoVerificationFailure> { .failure(.runtimeAuthorityUnavailable) }
}
