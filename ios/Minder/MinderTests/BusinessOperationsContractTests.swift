import Foundation
import Testing
@testable import Minder

struct BusinessOperationsContractTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let digest = BusinessOperationsContract.Digest(value: String(repeating: "a", count: 64))

    @Test func coreSafetyAndOnDeviceEligibilityStaySeparate() {
        #expect(BusinessOperationsContract.coreAccess(for: .recovery, observedDayIntegrity: .incomplete) == (.available, .incomplete))
        #expect(BusinessOperationsContract.access(capability: .coreTrustAndManualSafety, entitlement: nil, now: now) == .available)
        #expect(BusinessOperationsContract.access(capability: .onDeviceEligibility, entitlement: nil, onDeviceEligibility: .eligible, now: now) == .available)
        #expect(BusinessOperationsContract.access(capability: .onDeviceEligibility, entitlement: nil, onDeviceEligibility: .unknown, now: now) == .unavailable(.unknownEligibility))
    }

    @Test func entitlementFreshnessPackageAndContentBoundReplayFailClosed() {
        let current = entitlement()
        guard case let .current(ledger) = BusinessOperationsContract.reconcile(current, into: .init(), now: now) else { Issue.record("Expected current entitlement"); return }
        #expect(BusinessOperationsContract.reconcile(current, into: ledger, now: now) == .replay(ledger))
        let altered = BusinessOperationsContract.Entitlement(version: "v1", replayID: current.replayID, capability: .personalSync, package: "personalSync", state: .active, issuedAt: current.issuedAt, checkedAt: current.checkedAt, freshnessExpiresAt: current.freshnessExpiresAt, packageExpiresAt: now.addingTimeInterval(2))
        #expect(BusinessOperationsContract.reconcile(altered, into: ledger, now: now) == .denied(.alteredReplay))
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(checkedAt: now.addingTimeInterval(-10), freshness: now.addingTimeInterval(-1)), now: now) == .unavailable(.staleEntitlement))
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(checkedAt: now.addingTimeInterval(1)), now: now) == .unavailable(.futureDate))
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(package: "liveData"), now: now) == .unavailable(.unknownPackage))
        let expired = BusinessOperationsContract.Entitlement(version: "v1", replayID: id("expired"), capability: .personalSync, package: "personalSync", state: .active, issuedAt: now.addingTimeInterval(-2), checkedAt: now.addingTimeInterval(-1), freshnessExpiresAt: now.addingTimeInterval(60), packageExpiresAt: now)
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: expired, now: now) == .unavailable(.expired))
        let hosted = BusinessOperationsContract.Entitlement(version: "v1", replayID: id("hosted"), capability: .hostedAIAllowance, package: "hostedAI", state: .active, issuedAt: now.addingTimeInterval(-2), checkedAt: now.addingTimeInterval(-1), freshnessExpiresAt: now.addingTimeInterval(60), packageExpiresAt: now.addingTimeInterval(60))
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: hosted, now: now) == .unavailable(.authorityMismatch))
    }

    @Test func costLedgerReservesSettlesReplaysAndReleasesFallback() {
        let accepted = cost(.acceptedUseful, id: "cost")
        guard case let .reserved(reserved) = BusinessOperationsContract.reserve(accepted, into: ledger(), now: now), case let .settled(settled, receipt) = BusinessOperationsContract.settle(accepted, into: reserved, now: now) else { Issue.record("Expected accepted settlement"); return }
        #expect(receipt.consumedUnits == 2)
        #expect(BusinessOperationsContract.settle(accepted, into: settled, now: now) == .replay(settled, receipt))
        #expect(BusinessOperationsContract.settle(cost(.acceptedUseful, id: "cost", units: 3), into: settled, now: now) == .denied(.alteredReplay))
        guard case let .settled(fallbackLedger, fallback) = BusinessOperationsContract.settle(cost(.rejectedOrFallback, id: "fallback"), into: ledger(), now: now) else { Issue.record("Expected fallback release"); return }
        #expect(fallback.consumedUnits == 0)
        #expect(fallback.releasedUnits == 2)
        #expect(fallbackLedger.releasedUnits == 2)
        #expect(BusinessOperationsContract.settle(cost(.acceptedUseful, id: "over", units: 6), into: ledger(), now: now) == .denied(.overCap))
    }

    @Test func costCircuitAndInvalidUnitsFailClosed() {
        var open = ledger(); open.circuit = circuit(.open(until: now.addingTimeInterval(60)))
        #expect(BusinessOperationsContract.reserve(cost(.acceptedUseful, id: "open"), into: open, now: now) == .denied(.circuitOpen))
        #expect(BusinessOperationsContract.reserve(cost(.acceptedUseful, id: "bad", units: -1), into: ledger(), now: now) == .denied(.invalidCost))
    }

    @Test func corruptCostAndEntitlementLedgersFailClosedBeforeArithmetic() {
        var corruptCost = ledger(); corruptCost.reservedUnits = 2
        #expect(BusinessOperationsContract.reserve(cost(.acceptedUseful, id: "corrupt"), into: corruptCost, now: now) == .invalidLedger)
        var corruptEntitlements = BusinessOperationsContract.EntitlementLedger(); corruptEntitlements.digests[id("bad")] = .init(value: "bad")
        #expect(BusinessOperationsContract.reconcile(entitlement(), into: corruptEntitlements, now: now) == .invalidLedger)
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(), ledger: corruptEntitlements, costLedger: ledger(capability: .personalSync), now: now) == .unavailable(.invalidEntitlementLedger))
    }

    @Test func capabilityCircuitBindsAccessAndCostPath() {
        let entitlementAccess = BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(), costLedger: ledger(capability: .personalSync), now: now)
        #expect(entitlementAccess == .available)
        var open = ledger(capability: .personalSync); open.circuit = circuit(.open(until: now.addingTimeInterval(60)), capability: .personalSync)
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(), costLedger: open, now: now) == .unavailable(.circuitOpen))
        #expect(BusinessOperationsContract.access(capability: .personalSync, entitlement: entitlement(), costLedger: ledger(), now: now) == .unavailable(.invalidCostLedger))
        #expect(BusinessOperationsContract.reserve(cost(.acceptedUseful, id: "wrong-capability"), into: ledger(capability: .personalSync), now: now) == .denied(.invalidCost))
    }

    @Test func previewConsentBindsExactRequestAndCannotBeReused() {
        let authority = localAuthority(classes: [.contentBearingPreview], operations: [.export])
        let consent = previewConsent(requester: authority.actorID, recipient: id("support"), reason: .staleDay, purpose: "diagnose", payload: digest, operation: .export)
        #expect(BusinessOperationsContract.authorizeSupport(.preview(payloadDigest: digest, recipientID: id("support"), reason: .staleDay, purpose: "diagnose", authority: authority, consent: consent), now: now) == .allowedPreview)
        #expect(BusinessOperationsContract.authorizeSupport(.preview(payloadDigest: .init(value: String(repeating: "b", count: 64)), recipientID: id("support"), reason: .staleDay, purpose: "diagnose", authority: authority, consent: consent), now: now) == .denied(.missingConsent))
        #expect(BusinessOperationsContract.authorizeSupport(.boundedDiagnostic(reason: .staleDay, maximumEvents: 51, authority: localAuthority(classes: [.contentFreeDiagnostic], operations: [.export])), now: now) == .denied(.invalidDiagnosticRequest))
    }

    @Test func incidentAuthorityIsExactExpiringAndContentBearingNeedsConsent() {
        let authority = incidentAuthority()
        #expect(BusinessOperationsContract.authorizeSupport(.incident(authority: authority, consent: nil), now: now) == .denied(.missingConsent))
        let consent = previewConsent(requester: authority.requesterID, recipient: authority.recipientID, reason: authority.reason, purpose: authority.purpose, payload: authority.payloadDigest, operation: .incidentAccess)
        guard case .allowedIncident = BusinessOperationsContract.authorizeSupport(.incident(authority: authority, consent: consent), now: now) else { Issue.record("Expected exact incident authority"); return }
        #expect(BusinessOperationsContract.authorizeSupport(.incident(authority: incidentAuthority(expires: now), consent: consent), now: now) == .denied(.incidentAccessDenied))
        #expect(BusinessOperationsContract.authorizeSupport(.incident(authority: incidentAuthority(recipient: id("other")), consent: consent), now: now) == .denied(.missingConsent))
        #expect(BusinessOperationsContract.authorizeSupport(.incident(authority: incidentAuthority(revoked: now), consent: consent), now: now) == .denied(.incidentAccessDenied))
    }

    @Test func localDataAuthorityDoesNotImplyIncidentAuthority() {
        let authority = localAuthority(classes: [.localMinderOwnedData], operations: [.reset])
        #expect(BusinessOperationsContract.authorizeSupport(.dataOperation(operation: .reset, dataClass: .localMinderOwnedData, authority: authority), now: now) == .allowedLocalOperation)
        #expect(BusinessOperationsContract.authorizeSupport(.dataOperation(operation: .incidentAccess, dataClass: .localMinderOwnedData, authority: authority), now: now) == .denied(.authorityMismatch))
    }

    @Test func genericSupportOperationCannotBypassPreviewOrIncidentAuthority() {
        let previewAuthority = localAuthority(classes: [.contentBearingPreview], operations: [.export])
        #expect(BusinessOperationsContract.authorizeSupport(.dataOperation(operation: .export, dataClass: .contentBearingPreview, authority: previewAuthority), now: now) == .denied(.authorityMismatch))
        let incidentAuthority = localAuthority(classes: [.localMinderOwnedData], operations: [.incidentAccess])
        #expect(BusinessOperationsContract.authorizeSupport(.dataOperation(operation: .incidentAccess, dataClass: .localMinderOwnedData, authority: incidentAuthority), now: now) == .denied(.authorityMismatch))
        #expect(BusinessOperationsContract.authorizeSupport(.preview(payloadDigest: .init(value: "bad"), recipientID: id("support"), reason: .staleDay, purpose: "diagnose", authority: previewAuthority, consent: nil), now: now) == .denied(.authorityMismatch))
    }

    @Test(arguments: BusinessOperationsContract.MeasurementKind.allCases)
    func businessMeasurementsHaveContentBoundReceiptsAndExactReplay(_ kind: BusinessOperationsContract.MeasurementKind) {
        let measurement = self.measurement(kind: kind)
        guard case let .recorded(ledger, receipt) = BusinessOperationsContract.reconcile(measurement, into: .init(), now: now) else { Issue.record("Expected measurement receipt"); return }
        #expect(receipt.measurementDigest != digest)
        #expect(BusinessOperationsContract.reconcile(measurement, into: ledger, now: now) == .replay(ledger, receipt))
        let altered = BusinessOperationsContract.BusinessMeasurement(version: "v1", replayID: measurement.replayID, kind: kind, subjectDigest: .init(value: String(repeating: "b", count: 64)), observation: measurement.observation, experimentID: measurement.experimentID, assignmentDigest: measurement.assignmentDigest, observedAt: now)
        #expect(BusinessOperationsContract.reconcile(altered, into: ledger, now: now) == .denied(.alteredReplay))
    }

    @Test func malformedMeasurementStateFailsClosed() {
        let normal = measurement(kind: .activation)
        let invalidExperiment = BusinessOperationsContract.BusinessMeasurement(version: "v1", replayID: id("bad-measure"), kind: .experimentOutcome, subjectDigest: digest, observation: .observed, experimentID: nil, assignmentDigest: nil, observedAt: now)
        #expect(BusinessOperationsContract.reconcile(invalidExperiment, into: .init(), now: now) == .denied(.invalidMeasurement))
        var corrupt = BusinessOperationsContract.BusinessMeasurementLedger(); corrupt.digests[normal.replayID] = digest
        #expect(BusinessOperationsContract.reconcile(normal, into: corrupt, now: now) == .invalidLedger)
    }

    @Test func alteredDecodedMeasurementReceiptCannotReplay() {
        let normal = measurement(kind: .activation)
        guard case let .recorded(ledger, receipt) = BusinessOperationsContract.reconcile(normal, into: .init(), now: now) else { Issue.record("Expected measurement receipt"); return }
        var corrupt = ledger
        corrupt.receipts[normal.replayID] = .init(version: receipt.version, replayID: receipt.replayID, measurementDigest: receipt.measurementDigest, kind: .trustFailure, subjectDigest: .init(value: String(repeating: "b", count: 64)), observation: .negativeResponse, experimentID: id("experiment"), assignmentDigest: digest, recordedAt: receipt.recordedAt)
        #expect(BusinessOperationsContract.reconcile(normal, into: corrupt, now: now) == .invalidLedger)
    }

    private func entitlement(checkedAt: Date? = nil, freshness: Date? = nil, package: String = "personalSync") -> BusinessOperationsContract.Entitlement { .init(version: "v1", replayID: id("entitlement"), capability: .personalSync, package: package, state: .active, issuedAt: now.addingTimeInterval(-20), checkedAt: checkedAt ?? now.addingTimeInterval(-1), freshnessExpiresAt: freshness ?? now.addingTimeInterval(60), packageExpiresAt: now.addingTimeInterval(120)) }
    private func circuit(_ breaker: BusinessOperationsContract.CircuitBreaker = .closed, capability: BusinessOperationsContract.Capability = .hostedAIAllowance) -> BusinessOperationsContract.CapabilityCircuit { .init(version: "v1", capability: capability, breaker: breaker) }
    private func ledger(capability: BusinessOperationsContract.Capability = .hostedAIAllowance) -> BusinessOperationsContract.CostLedger { .init(version: "v1", capability: capability, maximumUnits: 5, circuit: circuit(.closed, capability: capability)) }
    private func cost(_ disposition: BusinessOperationsContract.WorkDisposition, id: String, units: Int = 2) -> BusinessOperationsContract.CostOperation { .init(version: "v1", replayID: self.id(id), capability: .hostedAIAllowance, contentDigest: digest, disposition: disposition, units: units, occurredAt: now) }
    private func localAuthority(classes: Set<BusinessOperationsContract.DataClass>, operations: Set<BusinessOperationsContract.DataOperation>) -> BusinessOperationsContract.LocalAuthority { .init(version: "v1", actorID: id("person"), dataClasses: classes, operations: operations) }
    private func incidentAuthority(expires: Date? = nil, recipient: BusinessOperationsContract.ID? = nil, revoked: Date? = nil) -> BusinessOperationsContract.IncidentAuthority { .init(version: "v1", authorityID: id("authority"), requesterID: id("person"), approverID: id("approver"), incidentID: id("incident"), reason: .staleDay, dataClasses: [.contentBearingPreview], operations: [.incidentAccess], recipientID: recipient ?? id("support"), purpose: "diagnose", payloadDigest: digest, grantedAt: now.addingTimeInterval(-1), expiresAt: expires ?? now.addingTimeInterval(60), revokedAt: revoked) }
    private func previewConsent(requester: BusinessOperationsContract.ID, recipient: BusinessOperationsContract.ID, reason: BusinessOperationsContract.SupportReason, purpose: String, payload: BusinessOperationsContract.Digest, operation: BusinessOperationsContract.DataOperation) -> BusinessOperationsContract.PreviewConsent { .init(version: "v1", consentID: id("consent"), requesterID: requester, recipientID: recipient, reason: reason, purpose: purpose, payloadDigest: payload, dataClass: .contentBearingPreview, operation: operation, affirmative: true, grantedAt: now.addingTimeInterval(-1), expiresAt: now.addingTimeInterval(60), revokedAt: nil) }
    private func measurement(kind: BusinessOperationsContract.MeasurementKind) -> BusinessOperationsContract.BusinessMeasurement {
        let experiment = kind == .experimentAssignment || kind == .experimentOutcome
        return .init(version: "v1", replayID: id("measurement-\(kind.rawValue)"), kind: kind, subjectDigest: digest, observation: kind == .willingnessToPayResponse ? .noResponse : .observed, experimentID: experiment ? id("experiment") : nil, assignmentDigest: experiment ? digest : nil, observedAt: now)
    }
    private func id(_ value: String) -> BusinessOperationsContract.ID { .init(opaqueValue: value) }
}
