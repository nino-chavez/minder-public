import Foundation
import CryptoKit

struct SelectedCommunicationHostedPreflight: Sendable, Equatable { let providerID, providerDisplayName, modelID, keyReferenceID, dataAuthorityID, businessEntitlementID, allowanceID, costReceiptID, circuitID, sourceDigest, contentDigest, scopeID, targetID, purpose, fields, retention: String; let issuedAt, expiresAt: Date
    var digest: String { SHA256.hash(data: Data([providerID,modelID,keyReferenceID,dataAuthorityID,businessEntitlementID,allowanceID,costReceiptID,circuitID,sourceDigest,contentDigest,scopeID,targetID,purpose,fields,retention].joined(separator: "|").utf8)).map { String(format:"%02x",$0) }.joined() }
}

/// A sealed result from the business/provider owner. Its initializer is private
/// to this file; Release installs no registry, so no caller can assemble an
/// authority from copied IDs.
struct SelectedCommunicationHostedAuthorityBundle: Sendable, Equatable {
    let providerID, providerDisplayName, modelID, keyReferenceID, dataAuthorityID, businessEntitlementID, allowanceID, costReceiptID, circuitID, consentID: String
    let consentVersion: Int; let preflightDigest, consentDigest, contentDigest, sourceDigest, scopeID, targetID, purpose, fields, retention: String
    let issuedAt, expiresAt: Date
    fileprivate init(providerID: String, providerDisplayName: String, modelID: String, keyReferenceID: String, dataAuthorityID: String, businessEntitlementID: String, allowanceID: String, costReceiptID: String, circuitID: String, consentID: String, consentVersion: Int, preflightDigest: String, consentDigest: String, contentDigest: String, sourceDigest: String, scopeID: String, targetID: String, purpose: String, fields: String, retention: String, issuedAt: Date, expiresAt: Date) { self.providerID = providerID; self.providerDisplayName = providerDisplayName; self.modelID = modelID; self.keyReferenceID = keyReferenceID; self.dataAuthorityID = dataAuthorityID; self.businessEntitlementID = businessEntitlementID; self.allowanceID = allowanceID; self.costReceiptID = costReceiptID; self.circuitID = circuitID; self.consentID = consentID; self.consentVersion = consentVersion; self.preflightDigest = preflightDigest; self.consentDigest = consentDigest; self.contentDigest = contentDigest; self.sourceDigest = sourceDigest; self.scopeID = scopeID; self.targetID = targetID; self.purpose = purpose; self.fields = fields; self.retention = retention; self.issuedAt = issuedAt; self.expiresAt = expiresAt }
}
#if DEBUG
enum SelectedCommunicationHostedFixtureIssuer {
    static func issue(draft: SelectedCommunicationDraft, consentID: String, version: Int, preflight: SelectedCommunicationHostedPreflight? = nil, now: Date = .now) -> SelectedCommunicationHostedAuthorityBundle {
        let p = preflight ?? .init(providerID: "provider", providerDisplayName: "Fixture provider", modelID: "model", keyReferenceID: "key", dataAuthorityID: "data", businessEntitlementID: "business", allowanceID: "allowance", costReceiptID: "cost", circuitID: "circuit", sourceDigest: "source", contentDigest: draft.contentDigest, scopeID: "scope", targetID: draft.operationID.rawValue, purpose: "review", fields: "selected text", retention: "24h", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60))
        let consentDigest = SelectedCommunicationHostedConsentCoordinator.consentDigest(preflight: p, consentID: consentID, version: version)
        return .init(providerID: p.providerID, providerDisplayName: p.providerDisplayName, modelID: p.modelID, keyReferenceID: p.keyReferenceID, dataAuthorityID: p.dataAuthorityID, businessEntitlementID: p.businessEntitlementID, allowanceID: p.allowanceID, costReceiptID: p.costReceiptID, circuitID: p.circuitID, consentID: consentID, consentVersion: version, preflightDigest: p.digest, consentDigest: consentDigest, contentDigest: p.contentDigest, sourceDigest: p.sourceDigest, scopeID: p.scopeID, targetID: p.targetID, purpose: p.purpose, fields: p.fields, retention: p.retention, issuedAt: p.issuedAt, expiresAt: p.expiresAt)
    }
}
#endif

protocol SelectedCommunicationHostedRegistry: Sendable { func authority(for draft: SelectedCommunicationDraft, consentID: String, consentVersion: Int, now: Date) -> SelectedCommunicationHostedAuthorityBundle? }
protocol SelectedCommunicationHostedPreflightRegistry: Sendable { func preflight(for draft: SelectedCommunicationDraft, now: Date) -> SelectedCommunicationHostedPreflight? }
protocol SelectedCommunicationHostedTransport: Sendable { func request(bundle: SelectedCommunicationHostedAuthorityBundle, draft: SelectedCommunicationDraft) async -> Result<String, Error> }
extension SelectedCommunicationHostedTransport {
    func cancelRequest() async -> Bool { false }
    /// Providers must delete request content and any result under their own
    /// retention policy.  The default is intentionally a no-op because Release
    /// installs no provider transport until that contract exists.
    func purge(operationID: String) async -> Bool { false }
}

@MainActor @Observable final class SelectedCommunicationHostedConsentCoordinator {
    enum State: Equatable { case local, asking, unavailable, sending, cancellationRequested, fallback(String), completed }
    private(set) var state: State = .local
    private let registry: (any SelectedCommunicationHostedRegistry)?
    private let transport: (any SelectedCommunicationHostedTransport)?
    private let receipts: SelectedCommunicationHostedReceiptStore?
    private let preflightRegistry: (any SelectedCommunicationHostedPreflightRegistry)?
    private var preflight: SelectedCommunicationHostedPreflight?
    private var cancelledOperations: Set<String> = []
    private var terminalOperations: Set<String> = []
    init(registry: (any SelectedCommunicationHostedRegistry)? = nil, preflightRegistry: (any SelectedCommunicationHostedPreflightRegistry)? = nil, transport: (any SelectedCommunicationHostedTransport)? = nil, receipts: SelectedCommunicationHostedReceiptStore? = nil) { self.registry = registry; self.preflightRegistry = preflightRegistry; self.transport = transport; self.receipts = receipts; if let pending = try? receipts?.load() { switch pending.status { case .pending, .cancellationRequested, .cancelledUncertain, .uncertain: state = .fallback("A prior online-help result is uncertain. Nothing was retried."); case .cancelledConfirmed: state = .fallback("A prior online-help request was cancelled. Nothing was retried."); default: break } } }
    var displayedPreflight: SelectedCommunicationHostedPreflight? { preflight }
    func ask(for draft: SelectedCommunicationDraft? = nil) { guard let draft, let p = preflightRegistry?.preflight(for: draft, now: .now), validPreflight(p, draft: draft, now: .now) else { state = .unavailable; return }; preflight = p; state = .asking }
    func cancel() {
        guard state == .sending else { state = .local; return }
        state = .cancellationRequested
        if let draftOperation = activeOperationID { cancelledOperations.insert(draftOperation) }
        if let receipt = try? receipts?.load(), receipt.status == .pending { try? receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: .cancellationRequested)) }
        let transport = transport
        Task { [weak self] in
            let confirmed = await transport?.cancelRequest() ?? false
            guard let self, self.state == .cancellationRequested, let receipt = try? self.receipts?.load(), !self.terminalOperations.contains(receipt.operationID) else { return }
            try? self.receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: confirmed ? .cancelledConfirmed : .cancelledUncertain))
            self.state = .fallback(confirmed ? "Online-help cancellation was confirmed. The result is unavailable." : "Online-help cancellation was requested. The result is unknown.")
        }
    }
    /// Delete, source revocation, and account change all fence the active
    /// request first.  A late provider success can only become uncertain; it
    /// never returns a result to the review screen or starts a retry.
    func endLifecycle(operationID: String? = nil, reason: SelectedCommunicationHostedReceipt.Status) {
        guard [.deleted, .revoked].contains(reason) else { return }
        if let activeOperationID, operationID == nil || operationID == activeOperationID {
            cancelledOperations.insert(activeOperationID)
            terminalOperations.insert(activeOperationID)
            state = .cancellationRequested
        }
        if let receipt = try? receipts?.load(), operationID == nil || receipt.operationID == operationID {
            try? receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: reason))
            let transport = transport
            Task { [weak self] in
                let cancelled = await transport?.cancelRequest() ?? false
                _ = await transport?.purge(operationID: receipt.operationID)
                guard let self else { return }
                // The durable local receipt is removed even when the provider
                // cannot confirm deletion.  Its terminal UI state is honest.
                try? self.receipts?.purge()
                self.state = .fallback(cancelled ? "Online-help request was cancelled and local receipt removed." : "Online-help request may still be in flight. Local receipt was removed; no retry will occur.")
            }
        }
    }
    private var activeOperationID: String?
    func continueAfterConsent(draft: SelectedCommunicationDraft, consentID: String, version: Int, now: Date = .now) async {
        guard state == .asking, let registry, let transport else { state = .unavailable; return }
        guard let preflight, let bundle = registry.authority(for: draft, consentID: consentID, consentVersion: version, now: now), matches(bundle, preflight: preflight), valid(bundle, draft: draft, consentID: consentID, version: version, now: now) else { state = .fallback("Online help is not authorized. Nothing was sent; your item remains local."); return }
        let receipt = SelectedCommunicationHostedReceipt(operationID: draft.operationID.rawValue, consentID: consentID, bundleID: bundle.providerID + ":" + bundle.modelID, preflightDigest: preflight.digest, consentDigest: Self.consentDigest(preflight: preflight, consentID: consentID, version: version), expiresAt: min(draft.retentionExpiresAt, bundle.expiresAt), status: .pending)
        guard (try? receipts?.replace(receipt)) != nil || receipts == nil else { state = .fallback("Online help could not be recorded. Nothing was sent."); return }
        activeOperationID = draft.operationID.rawValue; state = .sending
        // Revalidate at the final boundary; no retry follows an uncertain result.
        guard valid(bundle, draft: draft, consentID: consentID, version: version, now: Date.now) else { try? receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: .denied)); state = .fallback("Online help authorization expired. Nothing was sent."); return }
        // A lifecycle terminalization may have purged the receipt while this
        // await was suspended.  Drop late success/failure before *any* state
        // or receipt write so revoked/deleted data cannot reappear.
        guard !terminalOperations.contains(receipt.operationID) else { activeOperationID = nil; return }
        switch await transport.request(bundle: bundle, draft: draft) { case .success: guard !terminalOperations.contains(receipt.operationID) else { activeOperationID = nil; return }; try? receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: cancelledOperations.contains(receipt.operationID) ? .uncertain : .completed)); if !cancelledOperations.contains(receipt.operationID) { state = .completed }; case .failure: guard !terminalOperations.contains(receipt.operationID) else { activeOperationID = nil; return }; try? receipts?.replace(.init(operationID: receipt.operationID, consentID: receipt.consentID, bundleID: receipt.bundleID, preflightDigest: receipt.preflightDigest, consentDigest: receipt.consentDigest, expiresAt: receipt.expiresAt, status: .uncertain)); if !cancelledOperations.contains(receipt.operationID) { state = .fallback("Online help did not complete. Nothing was changed.") } }
        activeOperationID = nil
    }
    private func valid(_ b: SelectedCommunicationHostedAuthorityBundle, draft: SelectedCommunicationDraft, consentID: String, version: Int, now: Date) -> Bool { guard let preflight else { return false }; return b.consentID == consentID && b.consentVersion == version && b.preflightDigest == preflight.digest && b.consentDigest == Self.consentDigest(preflight: preflight, consentID: consentID, version: version) && b.contentDigest == draft.contentDigest && b.targetID == draft.operationID.rawValue && b.issuedAt <= now && now < b.expiresAt && b.expiresAt <= draft.retentionExpiresAt && ![b.providerID,b.providerDisplayName,b.modelID,b.keyReferenceID,b.dataAuthorityID,b.businessEntitlementID,b.allowanceID,b.costReceiptID,b.circuitID,b.sourceDigest,b.scopeID,b.purpose,b.fields,b.retention].contains(where: { $0.isEmpty }) }
    private func validPreflight(_ b: SelectedCommunicationHostedPreflight, draft: SelectedCommunicationDraft, now: Date) -> Bool { b.contentDigest == draft.contentDigest && b.targetID == draft.operationID.rawValue && b.issuedAt <= now && now < b.expiresAt && ![b.providerID,b.providerDisplayName,b.modelID,b.keyReferenceID,b.dataAuthorityID,b.businessEntitlementID,b.allowanceID,b.costReceiptID,b.circuitID,b.sourceDigest,b.scopeID,b.purpose,b.fields,b.retention].contains(where: { $0.isEmpty }) }
    private func matches(_ b: SelectedCommunicationHostedAuthorityBundle, preflight p: SelectedCommunicationHostedPreflight) -> Bool { b.preflightDigest == p.digest && b.providerID == p.providerID && b.providerDisplayName == p.providerDisplayName && b.modelID == p.modelID && b.keyReferenceID == p.keyReferenceID && b.dataAuthorityID == p.dataAuthorityID && b.businessEntitlementID == p.businessEntitlementID && b.allowanceID == p.allowanceID && b.costReceiptID == p.costReceiptID && b.circuitID == p.circuitID && b.sourceDigest == p.sourceDigest && b.contentDigest == p.contentDigest && b.scopeID == p.scopeID && b.targetID == p.targetID && b.purpose == p.purpose && b.fields == p.fields && b.retention == p.retention && b.issuedAt == p.issuedAt && b.expiresAt == p.expiresAt }
    static func consentDigest(preflight: SelectedCommunicationHostedPreflight, consentID: String, version: Int) -> String { SHA256.hash(data: Data((preflight.digest + "|" + consentID + "|" + String(version)).utf8)).map { String(format: "%02x", $0) }.joined() }
}
