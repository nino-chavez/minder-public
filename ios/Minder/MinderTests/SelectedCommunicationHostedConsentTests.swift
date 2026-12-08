import Foundation
import Testing
@testable import Minder

struct SelectedCommunicationHostedConsentTests {
    @Test @MainActor func localAndCancelledFlowsNeverCallTransport() async {
        let transport = RecordingTransport()
        let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: nil, transport: transport)
        #expect(coordinator.state == .local)
        coordinator.ask(); coordinator.cancel()
        #expect(coordinator.state == .local)
        await coordinator.continueAfterConsent(draft: draft(), consentID: "consent", version: 1)
        #expect(coordinator.state == .unavailable)
        #expect(transport.calls == 0)
    }

    @Test @MainActor func exactAuthorizedRequestIsSentOnceAndRecordedCompleted() async throws {
        let now = Date.now; let value = draft()
        let preflight = preflight(for: value, now: now)
        let bundle = SelectedCommunicationHostedFixtureIssuer.issue(draft: value, consentID: "consent", version: 7, preflight: preflight, now: now)
        let transport = RecordingTransport(result: .success("review-only result"))
        let receipts = SelectedCommunicationHostedReceiptStore(url: temporaryURL(), key: Data(repeating: 1, count: 32))
        let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(bundle), preflightRegistry: FixedPreflightRegistry(preflight), transport: transport, receipts: receipts)
        coordinator.ask(for: value)
        await coordinator.continueAfterConsent(draft: value, consentID: "consent", version: 7, now: now)
        #expect(coordinator.state == .completed)
        #expect(transport.calls == 1)
        #expect(transport.requestedBundle == bundle)
        #expect(transport.requestedDraft == value)
        #expect(try receipts.load(now: now)?.status == .completed)
        #expect(try receipts.load(now: now)?.operationID == value.operationID.rawValue)
    }

    @Test @MainActor func unauthorizedRegistryNeverCallsTransportAndKeepsLocalFallback() async {
        let value = draft(); let transport = RecordingTransport()
        let validPreflight = preflight(for: value, now: .now)
        let expiredPreflight = preflight(for: value, now: .distantPast)
        let expired = SelectedCommunicationHostedFixtureIssuer.issue(draft: value, consentID: "consent", version: 1, preflight: expiredPreflight, now: .distantPast)
        let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(expired), preflightRegistry: FixedPreflightRegistry(validPreflight), transport: transport)
        coordinator.ask(for: value)
        await coordinator.continueAfterConsent(draft: value, consentID: "consent", version: 1)
        guard case let .fallback(copy) = coordinator.state else { Issue.record("Expected local fallback"); return }
        #expect(copy.contains("Nothing was sent"))
        #expect(transport.calls == 0)
    }

    @Test @MainActor func failedRequestBecomesUncertainAndRelaunchNeverRetries() async throws {
        let now = Date.now; let value = draft()
        let preflight = preflight(for: value, now: now)
        let bundle = SelectedCommunicationHostedFixtureIssuer.issue(draft: value, consentID: "consent", version: 1, preflight: preflight, now: now)
        let receipts = SelectedCommunicationHostedReceiptStore(url: temporaryURL(), key: Data(repeating: 2, count: 32))
        let transport = RecordingTransport(result: .failure(TestFailure.failed))
        let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(bundle), preflightRegistry: FixedPreflightRegistry(preflight), transport: transport, receipts: receipts)
        coordinator.ask(for: value)
        await coordinator.continueAfterConsent(draft: value, consentID: "consent", version: 1, now: now)
        #expect(transport.calls == 1)
        #expect(try receipts.load(now: now)?.status == .uncertain)
        let relaunched = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(bundle), preflightRegistry: FixedPreflightRegistry(preflight), transport: transport, receipts: receipts)
        guard case let .fallback(copy) = relaunched.state else { Issue.record("Expected uncertain crash-recovery fallback"); return }
        #expect(copy.contains("uncertain"))
        #expect(transport.calls == 1)
    }

    @Test func receiptExpiryAndPurgeRemoveTheOnlyDurableHostedRecord() throws {
        let store = SelectedCommunicationHostedReceiptStore(url: temporaryURL(), key: Data(repeating: 3, count: 32))
        try store.replace(.init(operationID: "op", consentID: "c", bundleID: "b", expiresAt: .distantPast, status: .pending))
        #expect(try store.load() == nil)
        try store.replace(.init(operationID: "op", consentID: "c", bundleID: "b", expiresAt: .distantFuture, status: .completed))
        try store.purge()
        #expect(try store.load() == nil)
    }

    @Test @MainActor func cancelledTerminalReceiptsRestoreHonestNoRetryCopy() throws {
        let store = SelectedCommunicationHostedReceiptStore(url: temporaryURL(), key: Data(repeating: 4, count: 32))
        try store.replace(.init(operationID: "op", consentID: "consent", bundleID: "provider:model", expiresAt: .distantFuture, status: .cancelledConfirmed))
        let confirmed = SelectedCommunicationHostedConsentCoordinator(receipts: store)
        guard case let .fallback(copy) = confirmed.state else { Issue.record("Expected restored cancellation copy"); return }
        #expect(copy.contains("cancelled"))
        try store.replace(.init(operationID: "op", consentID: "consent", bundleID: "provider:model", expiresAt: .distantFuture, status: .cancelledUncertain))
        let uncertain = SelectedCommunicationHostedConsentCoordinator(receipts: store)
        guard case let .fallback(uncertainCopy) = uncertain.state else { Issue.record("Expected restored uncertain copy"); return }
        #expect(uncertainCopy.contains("uncertain"))
    }

    @Test @MainActor func everyAuthorityFieldMustMatchTheDisplayedPreflightBeforeSend() async {
        let now = Date.now; let value = draft(); let base = preflight(for: value, now: now)
        for index in 0..<16 {
            let changed = replacing(base, field: index)
            let bundle = SelectedCommunicationHostedFixtureIssuer.issue(draft: value, consentID: "consent", version: 1, preflight: base, now: now)
            let transport = RecordingTransport()
            let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(bundle), preflightRegistry: FixedPreflightRegistry(changed), transport: transport)
            coordinator.ask(for: value)
            await coordinator.continueAfterConsent(draft: value, consentID: "consent", version: 1, now: now)
            #expect(transport.calls == 0, "Field \(index) substitution must not send")
        }
    }

    @Test @MainActor func deleteFencesLateProviderSuccessAndRelaunchHasNoReceipt() async throws {
        let now = Date.now; let value = draft(); let preflight = preflight(for: value, now: now)
        let bundle = SelectedCommunicationHostedFixtureIssuer.issue(draft: value, consentID: "consent", version: 1, preflight: preflight, now: now)
        let transport = DelayedTransport()
        let receipts = SelectedCommunicationHostedReceiptStore(url: temporaryURL(), key: Data(repeating: 5, count: 32))
        let coordinator = SelectedCommunicationHostedConsentCoordinator(registry: FixedRegistry(bundle), preflightRegistry: FixedPreflightRegistry(preflight), transport: transport, receipts: receipts)
        coordinator.ask(for: value)
        let send = Task { await coordinator.continueAfterConsent(draft: value, consentID: "consent", version: 1, now: now) }
        while !transport.isWaiting { await Task.yield() }
        coordinator.endLifecycle(operationID: value.operationID.rawValue, reason: .deleted)
        await Task.yield()
        transport.finish(.success("late result"))
        await send.value
        #expect(try receipts.load(now: now) == nil)
        let relaunched = SelectedCommunicationHostedConsentCoordinator(receipts: receipts)
        #expect(relaunched.state == .local)
    }

    private func draft() -> SelectedCommunicationDraft { .init(operationID: .init(rawValue: "op"), pointer: .init(sourceAppID: .init(rawValue: "app"), accountID: .init(rawValue: "account"), conversationID: .init(rawValue: "thread"), itemID: .init(rawValue: "item")), boundary: nil, linkBack: .init(opaqueRouteID: .init(rawValue: "route")), contentDigest: String(repeating: "a", count: 64), retentionExpiresAt: .distantFuture, status: .saved, correctionText: nil) }
    private func preflight(for draft: SelectedCommunicationDraft, now: Date) -> SelectedCommunicationHostedPreflight { .init(providerID: "provider", providerDisplayName: "Fixture provider", modelID: "model", keyReferenceID: "key-v1", dataAuthorityID: "data-authority", businessEntitlementID: "business-entitlement", allowanceID: "allowance", costReceiptID: "cost", circuitID: "circuit", sourceDigest: "source", contentDigest: draft.contentDigest, scopeID: "exact-selected-item", targetID: draft.operationID.rawValue, purpose: "review-only suggestion", fields: "selected text", retention: "24h", issuedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60)) }
    private func replacing(_ value: SelectedCommunicationHostedPreflight, field: Int) -> SelectedCommunicationHostedPreflight {
        .init(providerID: field == 0 ? "other-provider" : value.providerID, providerDisplayName: field == 1 ? "Other provider" : value.providerDisplayName, modelID: field == 2 ? "other-model" : value.modelID, keyReferenceID: field == 3 ? "other-key" : value.keyReferenceID, dataAuthorityID: field == 4 ? "other-authority" : value.dataAuthorityID, businessEntitlementID: field == 5 ? "other-business" : value.businessEntitlementID, allowanceID: field == 6 ? "other-allowance" : value.allowanceID, costReceiptID: field == 7 ? "other-cost" : value.costReceiptID, circuitID: field == 8 ? "other-circuit" : value.circuitID, sourceDigest: field == 9 ? "other-source" : value.sourceDigest, contentDigest: field == 10 ? "other-content" : value.contentDigest, scopeID: field == 11 ? "other-scope" : value.scopeID, targetID: field == 12 ? "other-target" : value.targetID, purpose: field == 13 ? "other-purpose" : value.purpose, fields: field == 14 ? "other-fields" : value.fields, retention: field == 15 ? "other-retention" : value.retention, issuedAt: value.issuedAt, expiresAt: value.expiresAt)
    }
    private func temporaryURL() -> URL { FileManager.default.temporaryDirectory.appending(path: UUID().uuidString).appendingPathExtension("receipt") }
}

private enum TestFailure: Error { case failed }
private final class FixedRegistry: @unchecked Sendable, SelectedCommunicationHostedRegistry {
    let bundle: SelectedCommunicationHostedAuthorityBundle
    init(_ bundle: SelectedCommunicationHostedAuthorityBundle) { self.bundle = bundle }
    func authority(for draft: SelectedCommunicationDraft, consentID: String, consentVersion: Int, now: Date) -> SelectedCommunicationHostedAuthorityBundle? { bundle }
}
private final class FixedPreflightRegistry: @unchecked Sendable, SelectedCommunicationHostedPreflightRegistry {
    let value: SelectedCommunicationHostedPreflight
    init(_ value: SelectedCommunicationHostedPreflight) { self.value = value }
    func preflight(for draft: SelectedCommunicationDraft, now: Date) -> SelectedCommunicationHostedPreflight? { value }
}
private final class RecordingTransport: @unchecked Sendable, SelectedCommunicationHostedTransport {
    private let result: Result<String, Error>
    private(set) var calls = 0
    private(set) var requestedBundle: SelectedCommunicationHostedAuthorityBundle?
    private(set) var requestedDraft: SelectedCommunicationDraft?
    init(result: Result<String, Error> = .success("ok")) { self.result = result }
    func request(bundle: SelectedCommunicationHostedAuthorityBundle, draft: SelectedCommunicationDraft) async -> Result<String, Error> { calls += 1; requestedBundle = bundle; requestedDraft = draft; return result }
}
private final class DelayedTransport: @unchecked Sendable, SelectedCommunicationHostedTransport {
    private var continuation: CheckedContinuation<Result<String, Error>, Never>?
    var isWaiting: Bool { continuation != nil }
    func request(bundle: SelectedCommunicationHostedAuthorityBundle, draft: SelectedCommunicationDraft) async -> Result<String, Error> {
        await withCheckedContinuation { continuation = $0 }
    }
    func finish(_ result: Result<String, Error>) { continuation?.resume(returning: result); continuation = nil }
}
