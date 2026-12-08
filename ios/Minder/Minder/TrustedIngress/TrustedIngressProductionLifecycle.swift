import CryptoKit
import Foundation

/// Production bridge contracts are deliberately sealed protocols. A provider,
/// key, allowance, or data authority reconstructed by a feature caller never
/// turns an ingress request into a hosted request.
protocol TrustedIngressProductionAuthorityRegistry: Sendable {
    func verifiedHostedAuthority(for envelope: TrustedIngressEnvelope, now: Date) -> TrustedIngressHostedAuthority?
}
protocol TrustedIngressProductionKeyVerifier: Sendable {
    func verifiedReceipt(for envelope: TrustedIngressEnvelope, now: Date) -> TrustedIngressLocalCryptoVerificationReceipt?
}

enum TrustedIngressProductionLifecycle {
    enum Outcome: Equatable { case localOnly, hostedUnavailable, localFallback(TrustedIngressRejection), reviewed(TrustedIngressProposal) }

    static func process(
        _ envelope: TrustedIngressEnvelope,
        state: TrustedIngressState,
        authorityRegistry: (any TrustedIngressProductionAuthorityRegistry)? = nil,
        keyVerifier: (any TrustedIngressProductionKeyVerifier)? = nil,
        now: Date = .now
    ) -> (state: TrustedIngressState, outcome: Outcome, receipt: TrustedIngressReceipt?) {
        // The nil production dependencies are the normal shipping state until
        // the business/provider lane injects separately verified authorities.
        guard let authorityRegistry, let keyVerifier else {
            let result = TrustedIngressReconciler.reconcile(envelope, into: state, now: now)
            return (result.state, envelope.channel == .hostedAIFallback ? .hostedUnavailable : .localFallback(reason(result.status)), result.receipt)
        }
        var prepared = state
        if envelope.channel == .hostedAIFallback, let authority = authorityRegistry.verifiedHostedAuthority(for: envelope, now: now) {
            prepared.hostedAuthorities[authority.authorityID] = authority
        }
        if envelope.channel == .signedAutomation, let receipt = keyVerifier.verifiedReceipt(for: envelope, now: now) {
            prepared.signatureVerificationReceipts[receipt.operationID] = receipt
        }
        let result = TrustedIngressReconciler.reconcile(envelope, into: prepared, now: now)
        switch result.status {
        case .accepted(let proposal): return (result.state, .reviewed(proposal), result.receipt)
        case .deduplicated, .replay: return (result.state, .localOnly, result.receipt)
        case .localFallback(let rejection): return (result.state, .localFallback(rejection), result.receipt)
        }
    }

    private static func reason(_ status: TrustedIngressResult.Status) -> TrustedIngressRejection {
        if case .localFallback(let value) = status { return value }
        return .hostedAuthorityBridgeUnavailable
    }
}

/// Persistence strips process-local signature verification receipts on reload.
/// The HMAC makes state tampering fail closed; the custom TrustedIngressState
/// decoder forces every restored signed command through key verification again.
final class TrustedIngressDurableStore: @unchecked Sendable {
    enum StoreError: Error { case corrupt, invalidKey, writeFailed }
    private struct Stored: Codable { let payload: Data; let tag: Data }
    private let url: URL; private let key: SymmetricKey; private let lock = NSLock()

    init(url: URL, key: Data) throws { guard key.count == 32 else { throw StoreError.invalidKey }; self.url = url; self.key = SymmetricKey(data: key) }
    func load() throws -> TrustedIngressState {
        try lock.withLock {
            guard FileManager.default.fileExists(atPath: url.path) else { return .init() }
            guard let raw = try? Data(contentsOf: url), let stored = try? JSONDecoder().decode(Stored.self, from: raw), HMAC<SHA256>.isValidAuthenticationCode(stored.tag, authenticating: stored.payload, using: key), let state = try? JSONDecoder().decode(TrustedIngressState.self, from: stored.payload) else { throw StoreError.corrupt }
            return state
        }
    }
    func replace(_ state: TrustedIngressState) throws {
        try lock.withLock {
            guard let payload = try? JSONEncoder().encode(state), let raw = try? JSONEncoder().encode(Stored(payload: payload, tag: Data(HMAC<SHA256>.authenticationCode(for: payload, using: key))) ) else { throw StoreError.writeFailed }
            do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); try raw.write(to: url, options: .atomic) } catch { throw StoreError.writeFailed }
        }
    }
}
