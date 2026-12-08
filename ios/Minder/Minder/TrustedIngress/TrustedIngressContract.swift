import CryptoKit
import Foundation

/// Feature-off, provider-neutral ingress values. They have no transport, crypto,
/// mailbox, model, notification, save, share, or source-mutation capability.
enum TrustedIngressChannel: String, Codable, CaseIterable, Sendable { case forwardedEmail, scopedMailbox, hostedAIFallback, signedAutomation }
enum TrustedIngressProviderState: String, Codable, Sendable { case available, unavailable, declined, unknown }
enum TrustedIngressVerification: String, Codable, Sendable { case verified, pending, rejected, unknown }
enum TrustedIngressRateState: String, Codable, Sendable { case permitted, rateLimited, suspectedAbuse, blocked }
enum TrustedIngressLifecycle: String, Codable, Sendable { case active, deleteRequested, deleted, disconnected, revoked }
nonisolated struct TrustedIngressID: Codable, Hashable, Sendable { let opaqueValue: String }

/// Never contains a provider folder/query. The local configuration owns exact scope;
/// inbound and durable values carry only its opaque identity and digest.
struct TrustedIngressScope: Codable, Equatable, Sendable {
    let accountID: TrustedIngressID
    let scopeID: TrustedIngressID
    let scopeDigest: String
}
struct TrustedIngressExactTarget: Codable, Equatable, Sendable { let opaqueTargetID: String; let proposalKind: String }

struct TrustedIngressSourceConfiguration: Codable, Equatable, Sendable {
    let sourceID: TrustedIngressID
    let channel: TrustedIngressChannel
    let scope: TrustedIngressScope
    var lifecycle: TrustedIngressLifecycle
    let providerState: TrustedIngressProviderState
    let senderVerification: TrustedIngressVerification
    let identityVerification: TrustedIngressVerification
}

struct TrustedIngressConsentAuthority: Codable, Equatable, Sendable {
    let version: Int; let consentID: TrustedIngressID; let affirmative: Bool
    let channel: TrustedIngressChannel; let sourceID: TrustedIngressID; let scope: TrustedIngressScope
    let target: TrustedIngressExactTarget; let contentDigest: String; let sourceDigest: String
    let grantedAt: Date; let expiresAt: Date
}

/// Opaque allowance evidence is validated by the business lane. This lane owns no
/// price, package, entitlement, balance, provider selection, or cost calculation.
struct TrustedIngressHostedAuthority: Codable, Equatable, Sendable {
    let version: Int; let authorityID: TrustedIngressID; let processorID: TrustedIngressID; let providerEvidenceID: TrustedIngressID; let dataAuthorityID: TrustedIngressID
    let allowanceEvidenceID: TrustedIngressID; let allowanceVersion: Int; let allowedDataClass: String; let purpose: String; let localInsufficiencyObserved: Bool
    let channel: TrustedIngressChannel; let sourceID: TrustedIngressID; let scope: TrustedIngressScope; let target: TrustedIngressExactTarget; let contentDigest: String; let sourceDigest: String
    let consent: TrustedIngressConsentAuthority; let grantedAt: Date; let expiresAt: Date
}

enum TrustedIngressAutomationCapability: String, Codable, CaseIterable, Sendable { case draftExactTarget, openExactReview }
struct TrustedIngressSignatureAuthority: Codable, Equatable, Sendable {
    let version: Int; let signerIdentityID: TrustedIngressID; let keyReferenceID: TrustedIngressID
    /// Material reference only; this input never asserts a verification result.
    let signatureMaterialReferenceID: TrustedIngressID
}
struct TrustedIngressSignedCommand: Codable, Equatable, Sendable { let capabilityVersion: Int; let capability: TrustedIngressAutomationCapability; let nonce: TrustedIngressID; let canonicalPayloadDigest: String; let authority: TrustedIngressSignatureAuthority }

struct TrustedIngressEnvelope: Codable, Equatable, Sendable {
    static let schemaVersion = 1
    let schemaVersion: Int; let envelopeID: TrustedIngressID; let operationID: TrustedIngressID
    let channel: TrustedIngressChannel; let sourceID: TrustedIngressID; let scope: TrustedIngressScope
    let senderVerification: TrustedIngressVerification; let identityVerification: TrustedIngressVerification
    let exactTarget: TrustedIngressExactTarget; let contentDigest: String; let sourceDigest: String
    let receivedAt: Date; let retentionExpiresAt: Date; let rateState: TrustedIngressRateState
    let hostedAuthorityID: TrustedIngressID?; let signedCommand: TrustedIngressSignedCommand?
    init(envelopeID: TrustedIngressID, operationID: TrustedIngressID, channel: TrustedIngressChannel, sourceID: TrustedIngressID, scope: TrustedIngressScope, senderVerification: TrustedIngressVerification, identityVerification: TrustedIngressVerification, exactTarget: TrustedIngressExactTarget, contentDigest: String, sourceDigest: String, receivedAt: Date, retentionExpiresAt: Date, rateState: TrustedIngressRateState = .permitted, hostedAuthorityID: TrustedIngressID? = nil, signedCommand: TrustedIngressSignedCommand? = nil, schemaVersion: Int = Self.schemaVersion) {
        self.schemaVersion = schemaVersion; self.envelopeID = envelopeID; self.operationID = operationID; self.channel = channel; self.sourceID = sourceID; self.scope = scope; self.senderVerification = senderVerification; self.identityVerification = identityVerification; self.exactTarget = exactTarget; self.contentDigest = contentDigest; self.sourceDigest = sourceDigest; self.receivedAt = receivedAt; self.retentionExpiresAt = retentionExpiresAt; self.rateState = rateState; self.hostedAuthorityID = hostedAuthorityID; self.signedCommand = signedCommand
    }
}

enum TrustedIngressProposalAuthority: String, Codable, Sendable { case reviewOnly }
enum TrustedIngressProposalKind: String, Codable, Sendable { case intakeReview, draftExactTarget, openExactReview }
struct TrustedIngressProposal: Codable, Equatable, Sendable { let proposalID: TrustedIngressID; let kind: TrustedIngressProposalKind; let target: TrustedIngressExactTarget; let sourceDigest: String; let contentDigest: String; let authority: TrustedIngressProposalAuthority }
enum TrustedIngressReceiptStatus: String, Codable, Sendable { case accepted, deduplicated, replay }
/// Content-free durable receipt. Scope is represented only by opaque IDs/digests.
struct TrustedIngressReceipt: Codable, Equatable, Sendable {
    let operationID: TrustedIngressID; let envelopeDigest: String; let sourceID: TrustedIngressID
    let accountID: TrustedIngressID; let scopeID: TrustedIngressID; let scopeDigest: String
    let exactTarget: TrustedIngressExactTarget; let contentDigest: String; let sourceDigest: String
    let deliveryAt: Date; let accessAt: Date; let status: TrustedIngressReceiptStatus
}

/// Legacy caller assertion is retained only as an explicitly rejected input.
enum TrustedIngressLifecycleAuthority: Codable, Equatable, Sendable { case localUserConfirmed(sourceID: TrustedIngressID, commandID: TrustedIngressID) }
/// Opaque transition authority, issued by the local fixture issuer and bound to
/// the exact source, prior/new states, command and operation. Runtime issuance is absent.
struct TrustedIngressLifecycleTransitionReceipt: Equatable, Sendable {
    let version: Int; let issuerID: TrustedIngressID; let sourceID: TrustedIngressID; let prior: TrustedIngressLifecycle; let next: TrustedIngressLifecycle; let commandID: TrustedIngressID; let operationID: TrustedIngressID; let issuedAt: Date; let expiresAt: Date
    fileprivate init(sourceID: TrustedIngressID, prior: TrustedIngressLifecycle, next: TrustedIngressLifecycle, commandID: TrustedIngressID, operationID: TrustedIngressID, issuedAt: Date, expiresAt: Date) { version = 1; issuerID = .init(opaqueValue: "local-fixture-transition-issuer-v1"); self.sourceID = sourceID; self.prior = prior; self.next = next; self.commandID = commandID; self.operationID = operationID; self.issuedAt = issuedAt; self.expiresAt = expiresAt }
}
/// Fixture construction is excluded from production builds; it is never runtime authority.
#if DEBUG
enum TrustedIngressLifecycleTransitionFixtureIssuer {
    static func issueFixture(sourceID: TrustedIngressID, prior: TrustedIngressLifecycle, next: TrustedIngressLifecycle, commandID: TrustedIngressID, operationID: TrustedIngressID, issuedAt: Date, expiresAt: Date) -> TrustedIngressLifecycleTransitionReceipt { .init(sourceID: sourceID, prior: prior, next: next, commandID: commandID, operationID: operationID, issuedAt: issuedAt, expiresAt: expiresAt) }
}
#endif
struct TrustedIngressState: Codable, Equatable, Sendable {
    var sources: [TrustedIngressID: TrustedIngressSourceConfiguration] = [:]
    var receipts: [TrustedIngressID: TrustedIngressReceipt] = [:]
    var dedupeKeys: [String: TrustedIngressID] = [:]
    var usedNonces: [TrustedIngressID: TrustedIngressID] = [:]
    var hostedAuthorities: [TrustedIngressID: TrustedIngressHostedAuthority] = [:]
    var signatureVerificationReceipts: [TrustedIngressID: TrustedIngressLocalCryptoVerificationReceipt] = [:]
    var usedLifecycleOperations: [String: TrustedIngressID] = [:]

    init(sources: [TrustedIngressID: TrustedIngressSourceConfiguration] = [:], receipts: [TrustedIngressID: TrustedIngressReceipt] = [:], dedupeKeys: [String: TrustedIngressID] = [:], usedNonces: [TrustedIngressID: TrustedIngressID] = [:], hostedAuthorities: [TrustedIngressID: TrustedIngressHostedAuthority] = [:], signatureVerificationReceipts: [TrustedIngressID: TrustedIngressLocalCryptoVerificationReceipt] = [:], usedLifecycleOperations: [String: TrustedIngressID] = [:]) {
        self.sources = sources; self.receipts = receipts; self.dedupeKeys = dedupeKeys; self.usedNonces = usedNonces; self.hostedAuthorities = hostedAuthorities; self.signatureVerificationReceipts = signatureVerificationReceipts; self.usedLifecycleOperations = usedLifecycleOperations
    }

    /// Verification receipts are process-local proof. A restored state starts
    /// without them, so a signed command cannot become trusted via durable JSON.
    private enum CodingKeys: String, CodingKey { case sources, receipts, dedupeKeys, usedNonces, hostedAuthorities, usedLifecycleOperations }
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        sources = try values.decodeIfPresent([TrustedIngressID: TrustedIngressSourceConfiguration].self, forKey: .sources) ?? [:]
        receipts = try values.decodeIfPresent([TrustedIngressID: TrustedIngressReceipt].self, forKey: .receipts) ?? [:]
        dedupeKeys = try values.decodeIfPresent([String: TrustedIngressID].self, forKey: .dedupeKeys) ?? [:]
        usedNonces = try values.decodeIfPresent([TrustedIngressID: TrustedIngressID].self, forKey: .usedNonces) ?? [:]
        hostedAuthorities = try values.decodeIfPresent([TrustedIngressID: TrustedIngressHostedAuthority].self, forKey: .hostedAuthorities) ?? [:]
        signatureVerificationReceipts = [:]
        usedLifecycleOperations = try values.decodeIfPresent([String: TrustedIngressID].self, forKey: .usedLifecycleOperations) ?? [:]
    }
    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(sources, forKey: .sources)
        try values.encode(receipts, forKey: .receipts)
        try values.encode(dedupeKeys, forKey: .dedupeKeys)
        try values.encode(usedNonces, forKey: .usedNonces)
        try values.encode(hostedAuthorities, forKey: .hostedAuthorities)
        try values.encode(usedLifecycleOperations, forKey: .usedLifecycleOperations)
    }
}
enum TrustedIngressRejection: Error, Equatable, Sendable {
    case unsupportedSchema(Int), unknownOrUnconfiguredSource, inactiveLifecycle, invalidIdentifier, invalidScope, invalidDigest
    case verificationIncomplete, providerUnavailable, rateLimited, abuseBlocked, staleChronology, unboundedRetention
    case missingOrChangedConsent, hostedLocalPathSufficient, hostedAuthorityInvalid, hostedAuthorityBridgeUnavailable, invalidSignedCommand, signatureVerificationBridgeUnavailable, duplicateNonce, replayCollision, corruptState
    case invalidLifecycleAuthority, invalidLifecycleTransition
}
struct TrustedIngressResult: Equatable, Sendable {
    enum Status: Equatable, Sendable { case accepted(TrustedIngressProposal), deduplicated, replay, localFallback(TrustedIngressRejection) }
    let state: TrustedIngressState; let status: Status; let receipt: TrustedIngressReceipt?
}

enum TrustedIngressReconciler {
    static let maximumReceivedAtSkew: TimeInterval = 300
    static func reconcile(_ envelope: TrustedIngressEnvelope, into state: TrustedIngressState, now: Date) -> TrustedIngressResult {
        guard valid(state) else { return fallback(.corruptState, state) }
        guard envelope.schemaVersion == TrustedIngressEnvelope.schemaVersion else { return fallback(.unsupportedSchema(envelope.schemaVersion), state) }
        guard validEnvelope(envelope) else { return fallback(.invalidIdentifier, state) }
        guard let source = state.sources[envelope.sourceID] else { return fallback(.unknownOrUnconfiguredSource, state) }
        guard source.lifecycle == .active else { return fallback(.inactiveLifecycle, state) }
        guard source.channel == envelope.channel, source.scope == envelope.scope else { return fallback(.unknownOrUnconfiguredSource, state) }
        guard source.providerState == .available else { return fallback(.providerUnavailable, state) }
        guard source.senderVerification == .verified, source.identityVerification == .verified, envelope.senderVerification == .verified, envelope.identityVerification == .verified else { return fallback(.verificationIncomplete, state) }
        guard let digest = envelopeDigest(envelope) else { return fallback(.invalidDigest, state) }
        if let receipt = state.receipts[envelope.operationID] { return receipt.envelopeDigest == digest ? .init(state: state, status: .replay, receipt: receipt) : fallback(.replayCollision, state) }
        guard envelope.receivedAt <= now.addingTimeInterval(maximumReceivedAtSkew), envelope.retentionExpiresAt > envelope.receivedAt, envelope.retentionExpiresAt > now, envelope.retentionExpiresAt <= envelope.receivedAt.addingTimeInterval(30 * 86_400) else { return fallback(envelope.receivedAt > now.addingTimeInterval(maximumReceivedAtSkew) ? .staleChronology : .unboundedRetention, state) }
        switch envelope.rateState { case .permitted: break; case .rateLimited: return fallback(.rateLimited, state); case .suspectedAbuse, .blocked: return fallback(.abuseBlocked, state) }
        guard channelAuthorityValid(envelope, now: now, state: state) else { return fallback(channelAuthorityFailure(envelope, now: now, state: state), state) }
        let key = dedupeKey(envelope); let status: TrustedIngressReceiptStatus = state.dedupeKeys[key] == nil ? .accepted : .deduplicated
        let receipt = TrustedIngressReceipt(operationID: envelope.operationID, envelopeDigest: digest, sourceID: envelope.sourceID, accountID: envelope.scope.accountID, scopeID: envelope.scope.scopeID, scopeDigest: envelope.scope.scopeDigest, exactTarget: envelope.exactTarget, contentDigest: envelope.contentDigest, sourceDigest: envelope.sourceDigest, deliveryAt: now, accessAt: now, status: status)
        var next = state; next.receipts[envelope.operationID] = receipt; next.dedupeKeys[key] = envelope.operationID
        if let nonce = envelope.signedCommand?.nonce { next.usedNonces[nonce] = envelope.sourceID }
        if status == .deduplicated { return .init(state: next, status: .deduplicated, receipt: receipt) }
        return .init(state: next, status: .accepted(.init(proposalID: envelope.envelopeID, kind: proposalKind(for: envelope), target: envelope.exactTarget, sourceDigest: envelope.sourceDigest, contentDigest: envelope.contentDigest, authority: .reviewOnly)), receipt: receipt)
    }
    static func transition(_ target: TrustedIngressLifecycle, sourceID: TrustedIngressID, authority: TrustedIngressLifecycleAuthority, in state: TrustedIngressState) -> TrustedIngressResult {
        fallback(.invalidLifecycleAuthority, state)
    }
    static func transition(_ target: TrustedIngressLifecycle, sourceID: TrustedIngressID, receipt: TrustedIngressLifecycleTransitionReceipt, in state: TrustedIngressState, now: Date) -> TrustedIngressResult {
        guard valid(state) else { return fallback(.corruptState, state) }
        guard validID(sourceID), receipt.version == 1, receipt.issuerID == .init(opaqueValue: "local-fixture-transition-issuer-v1"), receipt.sourceID == sourceID, receipt.next == target, validID(receipt.commandID), validID(receipt.operationID), receipt.issuedAt <= now, now < receipt.expiresAt, receipt.issuedAt <= receipt.expiresAt else { return fallback(.invalidLifecycleAuthority, state) }
        let replayKey = "\(receipt.commandID.opaqueValue):\(receipt.operationID.opaqueValue)"
        guard state.usedLifecycleOperations[replayKey] == nil else { return fallback(.replayCollision, state) }
        guard var source = state.sources[sourceID] else { return fallback(.unknownOrUnconfiguredSource, state) }
        guard source.lifecycle == receipt.prior, allowed(source.lifecycle, target) else { return fallback(.invalidLifecycleTransition, state) }
        source.lifecycle = target; var next = state; next.sources[sourceID] = source; next.usedLifecycleOperations[replayKey] = sourceID
        if target == .deleted || target == .disconnected || target == .revoked { purge(sourceID: sourceID, from: &next) }
        return .init(state: next, status: .deduplicated, receipt: nil)
    }
    private static func channelAuthorityValid(_ envelope: TrustedIngressEnvelope, now: Date, state: TrustedIngressState) -> Bool {
        switch envelope.channel {
        case .forwardedEmail, .scopedMailbox: return envelope.hostedAuthorityID == nil && envelope.signedCommand == nil
        case .hostedAIFallback:
            return false
        case .signedAutomation:
            return false
        }
    }
    private static func channelAuthorityFailure(_ envelope: TrustedIngressEnvelope, now: Date, state: TrustedIngressState) -> TrustedIngressRejection {
        if envelope.channel == .hostedAIFallback {
            guard let authorityID = envelope.hostedAuthorityID, let authority = state.hostedAuthorities[authorityID] else { return .hostedAuthorityInvalid }
            guard hostedInputIsWellFormed(authority, authorityID: authorityID, envelope: envelope, now: now) else { return authority.localInsufficiencyObserved ? .hostedAuthorityInvalid : .hostedLocalPathSufficient }
            return .hostedAuthorityBridgeUnavailable
        }
        if envelope.channel == .signedAutomation {
            guard signedInputIsWellFormed(envelope, now: now, state: state) else { return envelope.signedCommand.map { state.usedNonces[$0.nonce] != nil } == true ? .duplicateNonce : .invalidSignedCommand }
            return .signatureVerificationBridgeUnavailable
        }
        return .invalidSignedCommand
    }
    private static func hostedInputIsWellFormed(_ hosted: TrustedIngressHostedAuthority, authorityID: TrustedIngressID, envelope: TrustedIngressEnvelope, now: Date) -> Bool {
        hosted.version == 1 && hosted.authorityID == authorityID && hosted.localInsufficiencyObserved && hosted.grantedAt <= now && hosted.expiresAt > now && validID(hosted.processorID) && validID(hosted.providerEvidenceID) && validID(hosted.dataAuthorityID) && validID(hosted.allowanceEvidenceID) && hosted.allowanceVersion == 1 && valid(hosted.allowedDataClass) && valid(hosted.purpose) && hosted.channel == envelope.channel && hosted.sourceID == envelope.sourceID && hosted.scope == envelope.scope && hosted.target == envelope.exactTarget && hosted.contentDigest == envelope.contentDigest && hosted.sourceDigest == envelope.sourceDigest && consentMatches(hosted.consent, envelope: envelope) && envelope.signedCommand == nil
    }
    private static func signedInputIsWellFormed(_ envelope: TrustedIngressEnvelope, now: Date, state: TrustedIngressState) -> Bool {
        guard let command = envelope.signedCommand, let receipt = state.signatureVerificationReceipts[envelope.operationID], let source = state.sources[envelope.sourceID] else { return false }
        return command.capabilityVersion == 1 && command.authority.version == 1 && receipt.operationID == envelope.operationID && receipt.signerIdentityID == command.authority.signerIdentityID && receipt.keyReferenceID == command.authority.keyReferenceID && receipt.nonce == command.nonce && receipt.canonicalPayloadDigest == command.canonicalPayloadDigest && receipt.matches(envelope: envelope, source: source, now: now) && validID(command.authority.signerIdentityID) && validID(command.authority.keyReferenceID) && validID(command.authority.signatureMaterialReferenceID) && validID(command.nonce) && !state.usedNonces.keys.contains(command.nonce) && envelope.hostedAuthorityID == nil
    }
    private static func consentMatches(_ consent: TrustedIngressConsentAuthority, envelope: TrustedIngressEnvelope) -> Bool { consent.version == 1 && consent.affirmative && consent.grantedAt <= envelope.receivedAt && consent.expiresAt > envelope.receivedAt && consent.channel == envelope.channel && consent.sourceID == envelope.sourceID && consent.scope == envelope.scope && consent.target == envelope.exactTarget && consent.contentDigest == envelope.contentDigest && consent.sourceDigest == envelope.sourceDigest && validID(consent.consentID) }
    private static func proposalKind(for envelope: TrustedIngressEnvelope) -> TrustedIngressProposalKind { guard envelope.channel == .signedAutomation, let command = envelope.signedCommand else { return .intakeReview }; return command.capability == .draftExactTarget ? .draftExactTarget : .openExactReview }
    private static func allowed(_ from: TrustedIngressLifecycle, _ to: TrustedIngressLifecycle) -> Bool { switch (from, to) { case (.active, .deleteRequested), (.active, .disconnected), (.active, .revoked), (.deleteRequested, .deleted): true; default: false } }
    private static func purge(sourceID: TrustedIngressID, from state: inout TrustedIngressState) { let operations = state.receipts.values.filter { $0.sourceID == sourceID }.map(\.operationID); operations.forEach { state.receipts.removeValue(forKey: $0); state.signatureVerificationReceipts.removeValue(forKey: $0) }; state.dedupeKeys = state.dedupeKeys.filter { _, operationID in !operations.contains(operationID) }; state.usedNonces = state.usedNonces.filter { _, nonceSourceID in nonceSourceID != sourceID }; state.hostedAuthorities = state.hostedAuthorities.filter { _, authority in authority.sourceID != sourceID }; state.signatureVerificationReceipts = state.signatureVerificationReceipts.filter { _, receipt in receipt.sourceID != sourceID } }
    private static func validEnvelope(_ value: TrustedIngressEnvelope) -> Bool { [value.envelopeID, value.operationID, value.sourceID, value.scope.accountID, value.scope.scopeID].allSatisfy(validID) && value.hostedAuthorityID.map(validID) ?? true && validDigest(value.scope.scopeDigest) && validDigest(value.contentDigest) && validDigest(value.sourceDigest) && !value.exactTarget.opaqueTargetID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !value.exactTarget.proposalKind.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private static func valid(_ state: TrustedIngressState) -> Bool {
        state.sources.allSatisfy { id, source in id == source.sourceID && validID(id) && validID(source.scope.accountID) && validID(source.scope.scopeID) && validDigest(source.scope.scopeDigest) }
            && state.receipts.allSatisfy { operationID, receipt in operationID == receipt.operationID && validID(receipt.sourceID) && validID(receipt.accountID) && validID(receipt.scopeID) && validDigest(receipt.envelopeDigest) && validDigest(receipt.scopeDigest) && validDigest(receipt.contentDigest) && validDigest(receipt.sourceDigest) && state.sources[receipt.sourceID]?.scope.accountID == receipt.accountID && state.sources[receipt.sourceID]?.scope.scopeID == receipt.scopeID && state.sources[receipt.sourceID]?.scope.scopeDigest == receipt.scopeDigest }
            && state.dedupeKeys.allSatisfy { key, operationID in state.receipts[operationID].map { dedupeKey($0) == key } ?? false }
            && state.usedNonces.allSatisfy { validID($0.key) && state.sources[$0.value] != nil }
            && state.hostedAuthorities.allSatisfy { id, authority in id == authority.authorityID && validID(id) && state.sources[authority.sourceID]?.scope == authority.scope && validID(authority.processorID) && validID(authority.providerEvidenceID) && validID(authority.dataAuthorityID) && validID(authority.allowanceEvidenceID) && validDigest(authority.contentDigest) && validDigest(authority.sourceDigest) }
            && state.signatureVerificationReceipts.allSatisfy { operationID, receipt in operationID == receipt.operationID && state.sources[receipt.sourceID] != nil && validID(receipt.signerIdentityID) && validID(receipt.keyReferenceID) && validID(receipt.nonce) && validDigest(receipt.canonicalPayloadDigest) }
            && state.usedLifecycleOperations.allSatisfy { !$0.key.isEmpty && state.sources[$0.value] != nil }
    }
    private static func dedupeKey(_ envelope: TrustedIngressEnvelope) -> String { "\(envelope.sourceID.opaqueValue):\(envelope.scope.accountID.opaqueValue):\(envelope.scope.scopeID.opaqueValue):\(envelope.scope.scopeDigest):\(envelope.exactTarget.opaqueTargetID):\(envelope.exactTarget.proposalKind):\(envelope.contentDigest):\(envelope.sourceDigest)" }
    private static func dedupeKey(_ receipt: TrustedIngressReceipt) -> String { "\(receipt.sourceID.opaqueValue):\(receipt.accountID.opaqueValue):\(receipt.scopeID.opaqueValue):\(receipt.scopeDigest):\(receipt.exactTarget.opaqueTargetID):\(receipt.exactTarget.proposalKind):\(receipt.contentDigest):\(receipt.sourceDigest)" }
    private nonisolated static func validID(_ id: TrustedIngressID) -> Bool { !id.opaqueValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private static func valid(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private static func validDigest(_ value: String) -> Bool { value.utf8.count == 64 && value.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains) }
    private static func envelopeDigest(_ value: TrustedIngressEnvelope) -> String? { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return (try? encoder.encode(value)).map { SHA256.hash(data: $0).map { String(format: "%02x", $0) }.joined() } }
    private static func fallback(_ reason: TrustedIngressRejection, _ state: TrustedIngressState) -> TrustedIngressResult { .init(state: state, status: .localFallback(reason), receipt: nil) }
}
