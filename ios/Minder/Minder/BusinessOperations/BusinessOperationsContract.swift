import CryptoKit
import Foundation

/// Local, feature-off policy values. No StoreKit, price, network, telemetry,
/// persistence, remote logging, or UI authority exists in this file.
enum BusinessOperationsContract {
    static let version = "v1"
    static let maximumDiagnosticEvents = 50

    struct ID: Codable, Hashable, Sendable { let opaqueValue: String }
    struct Digest: Codable, Hashable, Sendable { let value: String }
    enum Capability: String, Codable, CaseIterable, Sendable { case coreTrustAndManualSafety, onDeviceEligibility, hostedAIAllowance, liveDataEntitlement, personalSync, household, paidExperiment }
    enum Package: String, Codable, CaseIterable, Sendable {
        case trial, hostedAI, liveData, personalSync, household, experiment
        func permits(_ capability: Capability) -> Bool {
            switch self {
            case .trial: capability != .coreTrustAndManualSafety && capability != .onDeviceEligibility
            case .hostedAI: capability == .hostedAIAllowance
            case .liveData: capability == .liveDataEntitlement
            case .personalSync: capability == .personalSync
            case .household: capability == .household
            case .experiment: capability == .paidExperiment
            }
        }
    }
    enum EntitlementState: String, Codable, Sendable { case active, downgraded, outage, restoring, restoreFailed, unknown }
    enum OnDeviceEligibility: String, Codable, Sendable { case eligible, ineligible, unknown }
    enum CircuitBreaker: Codable, Equatable, Sendable { case closed, open(until: Date), unknown }
    enum Reason: String, Codable, Sendable {
        case unsupportedVersion, invalidIdentifier, unknownPackage, unknownEntitlement, unknownEligibility, futureDate, invalidDates, staleEntitlement, expired, downgraded, outage, restoreUnavailable, alteredReplay, circuitOpen, circuitUnknown, allowanceInvalid, invalidCost, invalidCostLedger, invalidEntitlementLedger, invalidMeasurement, invalidMeasurementLedger, overCap, missingConsent, authorityMismatch, incidentAccessDenied, invalidDiagnosticRequest
    }
    enum Access: Equatable, Sendable { case available, unavailable(Reason) }
    enum DayIntegrity: String, Codable, Sendable { case complete, incomplete, unknown }
    enum CoreTrustSurface: String, Codable, CaseIterable, Sendable { case sourceExplanation, manualReview, manualCorrection, reset, recovery }

    struct Entitlement: Codable, Equatable, Sendable {
        let version: String; let replayID: ID; let capability: Capability; let package: String; let state: EntitlementState
        let issuedAt: Date; let checkedAt: Date; let freshnessExpiresAt: Date; let packageExpiresAt: Date
    }
    struct EntitlementLedger: Codable, Equatable, Sendable { var digests: [ID: Digest] = [:] }
    enum EntitlementResult: Equatable, Sendable { case current(EntitlementLedger), replay(EntitlementLedger), invalidLedger, denied(Reason) }

    enum WorkDisposition: String, Codable, Sendable { case acceptedUseful, rejectedOrFallback }
    struct CostOperation: Codable, Equatable, Sendable { let version: String; let replayID: ID; let capability: Capability; let contentDigest: Digest; let disposition: WorkDisposition; let units: Int; let occurredAt: Date }
    struct CapabilityCircuit: Codable, Equatable, Sendable { let version: String; let capability: Capability; let breaker: CircuitBreaker }
    struct CostReservation: Codable, Equatable, Sendable { let operationDigest: Digest; let units: Int }
    struct CostReceipt: Codable, Equatable, Sendable { let version: String; let replayID: ID; let operationDigest: Digest; let disposition: WorkDisposition; let reservedUnits: Int; let consumedUnits: Int; let releasedUnits: Int; let occurredAt: Date }
    struct CostLedger: Codable, Equatable, Sendable {
        let version: String; let capability: Capability; let maximumUnits: Int; var reservedUnits = 0; var consumedUnits = 0; var releasedUnits = 0
        var reservations: [ID: CostReservation] = [:]; var operationDigests: [ID: Digest] = [:]; var receipts: [ID: CostReceipt] = [:]; var circuit: CapabilityCircuit
    }
    enum CostResult: Equatable, Sendable { case reserved(CostLedger), replay(CostLedger, CostReceipt), settled(CostLedger, CostReceipt), invalidLedger, denied(Reason) }

    enum SupportReason: String, Codable, CaseIterable, Sendable { case accessUnavailable, staleDay, sourceExplanationNeeded, manualRecoveryNeeded, restoreNeeded, billingStateUnknown }
    enum DataClass: String, Codable, CaseIterable, Sendable { case contentFreeDiagnostic, contentBearingPreview, localMinderOwnedData, sourceLinkedMetadata }
    enum DataOperation: String, Codable, Sendable { case reset, export, incidentAccess }
    struct LocalAuthority: Codable, Equatable, Sendable { let version: String; let actorID: ID; let dataClasses: Set<DataClass>; let operations: Set<DataOperation> }
    struct PreviewConsent: Codable, Equatable, Sendable {
        let version: String; let consentID: ID; let requesterID: ID; let recipientID: ID; let reason: SupportReason; let purpose: String; let payloadDigest: Digest; let dataClass: DataClass; let operation: DataOperation; let affirmative: Bool; let grantedAt: Date; let expiresAt: Date; let revokedAt: Date?
    }
    struct IncidentAuthority: Codable, Equatable, Sendable {
        let version: String; let authorityID: ID; let requesterID: ID; let approverID: ID; let incidentID: ID; let reason: SupportReason; let dataClasses: Set<DataClass>; let operations: Set<DataOperation>; let recipientID: ID; let purpose: String; let payloadDigest: Digest; let grantedAt: Date; let expiresAt: Date; let revokedAt: Date?
    }
    struct IncidentAuditReceipt: Codable, Equatable, Sendable { let version: String; let authorityID: ID; let requesterID: ID; let approverID: ID; let incidentID: ID; let recipientID: ID; let purpose: String; let payloadDigest: Digest; let accessedAt: Date }
    enum SupportRequest: Codable, Equatable, Sendable {
        case boundedDiagnostic(reason: SupportReason, maximumEvents: Int, authority: LocalAuthority)
        case preview(payloadDigest: Digest, recipientID: ID, reason: SupportReason, purpose: String, authority: LocalAuthority, consent: PreviewConsent?)
        case dataOperation(operation: DataOperation, dataClass: DataClass, authority: LocalAuthority)
        case incident(authority: IncidentAuthority, consent: PreviewConsent?)
    }
    enum SupportAccess: Equatable, Sendable { case allowedDiagnostic(Int), allowedLocalOperation, allowedPreview, allowedIncident(IncidentAuditReceipt), denied(Reason) }

    enum MeasurementKind: String, Codable, CaseIterable, Sendable { case activation, repeatedMixedSourceUse, acceptedUsefulAction, correction, reversal, trustFailure, retentionObservation, willingnessToPayResponse, experimentAssignment, experimentOutcome }
    enum MeasurementObservation: String, Codable, Sendable { case observed, affirmativeResponse, negativeResponse, noResponse }
    struct BusinessMeasurement: Codable, Equatable, Sendable {
        let version: String; let replayID: ID; let kind: MeasurementKind; let subjectDigest: Digest; let observation: MeasurementObservation; let experimentID: ID?; let assignmentDigest: Digest?; let observedAt: Date
    }
    struct BusinessMeasurementReceipt: Codable, Equatable, Sendable { let version: String; let replayID: ID; let measurementDigest: Digest; let kind: MeasurementKind; let subjectDigest: Digest; let observation: MeasurementObservation; let experimentID: ID?; let assignmentDigest: Digest?; let recordedAt: Date }
    struct BusinessMeasurementLedger: Codable, Equatable, Sendable { var measurements: [ID: BusinessMeasurement] = [:]; var digests: [ID: Digest] = [:]; var receipts: [ID: BusinessMeasurementReceipt] = [:] }
    enum MeasurementResult: Equatable, Sendable { case recorded(BusinessMeasurementLedger, BusinessMeasurementReceipt), replay(BusinessMeasurementLedger, BusinessMeasurementReceipt), invalidLedger, denied(Reason) }

    static func coreAccess(for _: CoreTrustSurface, observedDayIntegrity: DayIntegrity) -> (Access, DayIntegrity) { (.available, observedDayIntegrity) }

    static func reconcile(_ entitlement: Entitlement, into ledger: EntitlementLedger, now: Date) -> EntitlementResult {
        guard validEntitlementLedger(ledger) else { return .invalidLedger }
        guard entitlement.version == version else { return .denied(.unsupportedVersion) }
        guard valid(entitlement.replayID) else { return .denied(.invalidIdentifier) }
        guard [entitlement.issuedAt, entitlement.checkedAt, entitlement.freshnessExpiresAt, entitlement.packageExpiresAt, now].allSatisfy({ $0.timeIntervalSinceReferenceDate.isFinite }) else { return .denied(.invalidDates) }
        guard entitlement.checkedAt <= now else { return .denied(.futureDate) }
        guard entitlement.issuedAt <= entitlement.checkedAt, entitlement.checkedAt < entitlement.freshnessExpiresAt else { return .denied(.invalidDates) }
        guard entitlement.freshnessExpiresAt > now else { return .denied(.staleEntitlement) }
        guard entitlement.packageExpiresAt > now else { return .denied(.expired) }
        guard let package = Package(rawValue: entitlement.package), package.permits(entitlement.capability) else { return .denied(.unknownPackage) }
        let digest = digest(of: entitlement)
        if let prior = ledger.digests[entitlement.replayID] { return prior == digest ? .replay(ledger) : .denied(.alteredReplay) }
        var next = ledger; next.digests[entitlement.replayID] = digest
        return .current(next)
    }

    static func access(capability: Capability, entitlement: Entitlement?, ledger: EntitlementLedger = .init(), costLedger: CostLedger? = nil, onDeviceEligibility: OnDeviceEligibility = .unknown, now: Date) -> Access {
        if capability == .coreTrustAndManualSafety { return .available }
        if capability == .onDeviceEligibility { return onDeviceEligibility == .eligible ? .available : .unavailable(.unknownEligibility) }
        guard let entitlement else { return .unavailable(.unknownEntitlement) }
        switch reconcile(entitlement, into: ledger, now: now) { case .current, .replay: break; case .invalidLedger: return .unavailable(.invalidEntitlementLedger); case let .denied(reason): return .unavailable(reason) }
        guard entitlement.capability == capability else { return .unavailable(.authorityMismatch) }
        switch entitlement.state { case .active: break; case .downgraded: return .unavailable(.downgraded); case .outage: return .unavailable(.outage); case .restoring, .restoreFailed: return .unavailable(.restoreUnavailable); case .unknown: return .unavailable(.unknownEntitlement) }
        guard let costLedger else { return .unavailable(.circuitUnknown) }
        guard validLedger(costLedger), costLedger.capability == capability else { return .unavailable(.invalidCostLedger) }
        switch costLedger.circuit.breaker { case .closed: break; case let .open(until): return .unavailable(until > now ? .circuitOpen : .invalidDates); case .unknown: return .unavailable(.circuitUnknown) }
        return .available
    }

    static func reserve(_ operation: CostOperation, into ledger: CostLedger, now: Date) -> CostResult {
        guard validLedger(ledger) else { return .invalidLedger }
        guard validCost(operation, now: now), operation.capability == ledger.capability else { return .denied(.invalidCost) }
        switch ledger.circuit.breaker { case .closed: break; case let .open(until): return .denied(until > now ? .circuitOpen : .invalidDates); case .unknown: return .denied(.circuitUnknown) }
        let digest = digest(of: operation)
        if let prior = ledger.operationDigests[operation.replayID] {
            guard prior == digest else { return .denied(.alteredReplay) }
            return ledger.receipts[operation.replayID].map { .replay(ledger, $0) } ?? .reserved(ledger)
        }
        guard ledger.consumedUnits + ledger.reservedUnits + operation.units <= ledger.maximumUnits else { return .denied(.overCap) }
        var next = ledger; next.reservedUnits += operation.units; next.reservations[operation.replayID] = .init(operationDigest: digest, units: operation.units); next.operationDigests[operation.replayID] = digest
        return .reserved(next)
    }

    static func settle(_ operation: CostOperation, into ledger: CostLedger, now: Date) -> CostResult {
        switch reserve(operation, into: ledger, now: now) {
        case .invalidLedger: return .invalidLedger
        case let .denied(reason): return .denied(reason)
        case let .replay(current, receipt): return .replay(current, receipt)
        case let .settled(current, receipt): return .replay(current, receipt)
        case let .reserved(current):
            guard let reservation = current.reservations[operation.replayID] else { return .denied(.invalidCost) }
            var next = current; next.reservations.removeValue(forKey: operation.replayID); next.reservedUnits -= reservation.units
            let consumed = operation.disposition == .acceptedUseful ? reservation.units : 0; let released = operation.disposition == .rejectedOrFallback ? reservation.units : 0
            next.consumedUnits += consumed; next.releasedUnits += released
            let receipt = CostReceipt(version: version, replayID: operation.replayID, operationDigest: reservation.operationDigest, disposition: operation.disposition, reservedUnits: reservation.units, consumedUnits: consumed, releasedUnits: released, occurredAt: now)
            next.receipts[operation.replayID] = receipt
            return .settled(next, receipt)
        }
    }

    static func authorizeSupport(_ request: SupportRequest, now: Date) -> SupportAccess {
        switch request {
        case let .boundedDiagnostic(_, maximum, authority):
            guard validLocal(authority, .contentFreeDiagnostic, .export) else { return .denied(.authorityMismatch) }
            return (1...maximumDiagnosticEvents).contains(maximum) ? .allowedDiagnostic(maximum) : .denied(.invalidDiagnosticRequest)
        case let .preview(payload, recipient, reason, purpose, authority, consent):
            guard valid(payload), valid(recipient), valid(purpose), validLocal(authority, .contentBearingPreview, .export) else { return .denied(.authorityMismatch) }
            return validConsent(consent, authority.actorID, recipient, reason, purpose, payload, .contentBearingPreview, .export, now) ? .allowedPreview : .denied(.missingConsent)
        case let .dataOperation(operation, dataClass, authority):
            guard operation != .incidentAccess, dataClass != .contentBearingPreview else { return .denied(.authorityMismatch) }
            return validLocal(authority, dataClass, operation) ? .allowedLocalOperation : .denied(.authorityMismatch)
        case let .incident(authority, consent):
            guard validIncident(authority, now) else { return .denied(.incidentAccessDenied) }
            if authority.dataClasses.contains(.contentBearingPreview), !validConsent(consent, authority.requesterID, authority.recipientID, authority.reason, authority.purpose, authority.payloadDigest, .contentBearingPreview, .incidentAccess, now) { return .denied(.missingConsent) }
            return .allowedIncident(.init(version: version, authorityID: authority.authorityID, requesterID: authority.requesterID, approverID: authority.approverID, incidentID: authority.incidentID, recipientID: authority.recipientID, purpose: authority.purpose, payloadDigest: authority.payloadDigest, accessedAt: now))
        }
    }

    static func reconcile(_ measurement: BusinessMeasurement, into ledger: BusinessMeasurementLedger, now: Date) -> MeasurementResult {
        guard validMeasurementLedger(ledger, now: now) else { return .invalidLedger }
        guard validMeasurement(measurement, now: now) else { return .denied(.invalidMeasurement) }
        let measurementDigest = digest(of: measurement)
        if let prior = ledger.digests[measurement.replayID] {
            guard prior == measurementDigest, let receipt = ledger.receipts[measurement.replayID] else { return .denied(.alteredReplay) }
            return .replay(ledger, receipt)
        }
        let receipt = BusinessMeasurementReceipt(version: version, replayID: measurement.replayID, measurementDigest: measurementDigest, kind: measurement.kind, subjectDigest: measurement.subjectDigest, observation: measurement.observation, experimentID: measurement.experimentID, assignmentDigest: measurement.assignmentDigest, recordedAt: now)
        var next = ledger; next.measurements[measurement.replayID] = measurement; next.digests[measurement.replayID] = measurementDigest; next.receipts[measurement.replayID] = receipt
        return .recorded(next, receipt)
    }

    private static func validIncident(_ value: IncidentAuthority, _ now: Date) -> Bool { value.version == version && valid(value.authorityID) && valid(value.requesterID) && valid(value.approverID) && value.requesterID != value.approverID && valid(value.incidentID) && valid(value.recipientID) && valid(value.purpose) && valid(value.payloadDigest) && !value.dataClasses.isEmpty && value.operations.contains(.incidentAccess) && value.grantedAt <= now && value.expiresAt > now && value.grantedAt < value.expiresAt && value.revokedAt == nil }
    private static func validLocal(_ value: LocalAuthority, _ dataClass: DataClass, _ operation: DataOperation) -> Bool { value.version == version && valid(value.actorID) && value.dataClasses.contains(dataClass) && value.operations.contains(operation) }
    private static func validConsent(_ value: PreviewConsent?, _ requester: ID, _ recipient: ID, _ reason: SupportReason, _ purpose: String, _ payload: Digest, _ dataClass: DataClass, _ operation: DataOperation, _ now: Date) -> Bool { guard let value else { return false }; return value.version == version && valid(value.consentID) && value.requesterID == requester && value.recipientID == recipient && value.reason == reason && value.purpose == purpose && value.payloadDigest == payload && value.dataClass == dataClass && value.operation == operation && value.affirmative && value.grantedAt <= now && value.expiresAt > now && value.grantedAt < value.expiresAt && value.revokedAt == nil }
    private static func validCost(_ value: CostOperation, now: Date) -> Bool { value.version == version && valid(value.replayID) && valid(value.contentDigest) && value.capability != .coreTrustAndManualSafety && value.units >= 0 && value.occurredAt.timeIntervalSinceReferenceDate.isFinite && value.occurredAt <= now }
    private static func validEntitlementLedger(_ value: EntitlementLedger) -> Bool { value.digests.allSatisfy { valid($0.key) && valid($0.value) } }
    private static func valid(_ value: CapabilityCircuit) -> Bool { value.version == version && value.capability != .coreTrustAndManualSafety && value.capability != .onDeviceEligibility }
    private static func validLedger(_ value: CostLedger) -> Bool {
        guard value.version == version, valid(value.circuit), value.circuit.capability == value.capability, value.maximumUnits >= 0, value.reservedUnits >= 0, value.consumedUnits >= 0, value.releasedUnits >= 0 else { return false }
        let pendingIDs = Set(value.reservations.keys); let receiptIDs = Set(value.receipts.keys)
        guard pendingIDs.isDisjoint(with: receiptIDs), Set(value.operationDigests.keys) == pendingIDs.union(receiptIDs), value.reservedUnits == value.reservations.values.reduce(0, { $0 + $1.units }), value.consumedUnits == value.receipts.values.reduce(0, { $0 + $1.consumedUnits }), value.releasedUnits == value.receipts.values.reduce(0, { $0 + $1.releasedUnits }), value.consumedUnits + value.reservedUnits <= value.maximumUnits else { return false }
        for (id, reservation) in value.reservations { guard valid(id), valid(reservation.operationDigest), reservation.units >= 0, value.operationDigests[id] == reservation.operationDigest else { return false } }
        for (id, receipt) in value.receipts { guard receipt.version == version, receipt.replayID == id, valid(id), valid(receipt.operationDigest), value.operationDigests[id] == receipt.operationDigest, receipt.reservedUnits >= 0, receipt.consumedUnits >= 0, receipt.releasedUnits >= 0, receipt.consumedUnits + receipt.releasedUnits == receipt.reservedUnits, receipt.occurredAt.timeIntervalSinceReferenceDate.isFinite else { return false } }
        return true
    }
    private static func validMeasurement(_ value: BusinessMeasurement, now: Date) -> Bool {
        guard value.version == version, valid(value.replayID), valid(value.subjectDigest), value.observedAt.timeIntervalSinceReferenceDate.isFinite, value.observedAt <= now else { return false }
        switch value.kind { case .experimentAssignment, .experimentOutcome: return value.experimentID.map { valid($0) } == true && value.assignmentDigest.map { valid($0) } == true; default: return value.experimentID == nil && value.assignmentDigest == nil }
    }
    private static func validMeasurementLedger(_ value: BusinessMeasurementLedger, now: Date) -> Bool {
        guard Set(value.measurements.keys) == Set(value.digests.keys), Set(value.digests.keys) == Set(value.receipts.keys) else { return false }
        return value.measurements.allSatisfy { id, measurement in
            guard valid(id), measurement.replayID == id, validMeasurement(measurement, now: now), let storedDigest = value.digests[id], storedDigest == digest(of: measurement), let receipt = value.receipts[id] else { return false }
            return receipt.version == version && receipt.replayID == id && receipt.measurementDigest == storedDigest && receipt.kind == measurement.kind && receipt.subjectDigest == measurement.subjectDigest && receipt.observation == measurement.observation && receipt.experimentID == measurement.experimentID && receipt.assignmentDigest == measurement.assignmentDigest && receipt.recordedAt.timeIntervalSinceReferenceDate.isFinite && receipt.recordedAt <= now
        }
    }
    private static func valid(_ id: ID) -> Bool { valid(id.opaqueValue) }
    private static func valid(_ digest: Digest) -> Bool { digest.value.count == 64 && digest.value.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains) }
    private static func valid(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private static func digest<T: Encodable>(of value: T) -> Digest { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; let data = (try? encoder.encode(value)) ?? Data(); return .init(value: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()) }
}
