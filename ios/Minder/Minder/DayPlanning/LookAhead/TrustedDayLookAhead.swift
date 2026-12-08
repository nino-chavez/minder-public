import CryptoKit
import Foundation

/// TD-53 is a bounded read of the same trusted-day graph.  It never schedules
/// a second timeline, writes a source, or changes the selected day implicitly.
enum TrustedDayLookAheadHorizon: String, Codable, Sendable { case tomorrow, week, trip }
enum TrustedDayLookAheadReadiness: Equatable, Sendable { case ready, unavailable, stale, partial, unknown }
enum TrustedDayLookAheadError: Error, Equatable, Sendable { case unavailable, invalidHorizon, staleAuthority, replay, collision, capacity }

struct TrustedDayLookAheadSource: Equatable, Sendable {
    let snapshot: SourceSnapshot
    let expiresAt: Date

    fileprivate func valid(at now: Date) -> Bool {
        snapshot.adapterKind == snapshot.configuredScope.adapterKind
            && snapshot.contractVersion == .current
            && snapshot.configuredScope.contractVersion == .current
            && snapshot.permissionState == .authorized
            && snapshot.refreshState == .current
            && snapshot.completeness == .complete
            && snapshot.retainedEvidencePolicy == .doNotDisplay
            && snapshot.issueReason == nil
            && snapshot.lastSuccessfulObservationAt != nil
            && snapshot.observedAt <= now
            && snapshot.lastSuccessfulObservationAt! <= snapshot.observedAt
            && now < expiresAt
    }
}

struct TrustedDayLookAheadTrip: Equatable, Sendable {
    let identity: String
    let timeZoneIdentifier: String
    let startsAt: Date
    let readiness: TrustedDayLookAheadReadiness
    let sourceScopeID: ConfiguredSourceScopeID
    let sourceVersion: String
}

/// TD-50 output is accepted only through this exact, expiring binding.  TD-53
/// has no production issuer while the TD-50 adapter is absent.
private struct TrustedDayLookAheadCapacityBinding: Equatable, Sendable { let snapshotID: UUID; let scopeID: ConfiguredSourceScopeID; let sourceVersion: String }
struct TrustedDayLookAheadCapacityAuthority: Equatable, Sendable {
    fileprivate let assessment: TrustedDayCapacityAssessment; fileprivate let bindings: [TrustedDayLookAheadCapacityBinding]; fileprivate let evidenceDigest: String; fileprivate let generation: Int; fileprivate let expiresAt: Date
    fileprivate func valid(for sources: [TrustedDayLookAheadSource], horizon: TrustedDayLookAheadHorizon, selectedDay: Date, timeZoneIdentifier: String, generatedAt: Date, at now: Date) -> Bool {
        let expected = sources.map { TrustedDayLookAheadCapacityBinding(snapshotID: $0.snapshot.id, scopeID: $0.snapshot.configuredScope.id, sourceVersion: $0.snapshot.sourceVersion) }.sorted { $0.snapshotID.uuidString < $1.snapshotID.uuidString }
        return expiresAt > now
            && bindings == expected
            && evidenceDigest == capacityAuthorityDigest(assessment: assessment, sources: sources, horizon: horizon, selectedDay: selectedDay, timeZoneIdentifier: timeZoneIdentifier, generatedAt: generatedAt, generation: generation, expiresAt: expiresAt)
            && generation >= 0
            && assessment.state != .indeterminate
    }
}
/// TD-52 input is reduced to an exact reviewed occurrence receipt.  It carries
/// no scheduling command and cannot be fabricated by TD-53 callers.
struct TrustedDayLookAheadFlexibleReceipt: Equatable, Sendable {
    fileprivate let operationID: UUID; fileprivate let sourceSnapshotID: UUID; fileprivate let sourceScopeID: ConfiguredSourceScopeID; fileprivate let sourceVersion: String; fileprivate let tripIdentity: String?; fileprivate let evidenceSignature: String; fileprivate let intentDigest: String; fileprivate let receiptDigest: String; fileprivate let journalID: UUID; fileprivate let generation: Int; fileprivate let lineageSequence: Int; fileprivate let expiresAt: Date
    fileprivate func valid(for sources: [TrustedDayLookAheadSource], trips: [TrustedDayLookAheadTrip], at now: Date) -> Bool {
        expiresAt > now && generation >= 0 && lineageSequence >= 0 && lookAheadDigest(evidenceSignature) && lookAheadDigest(intentDigest) && lookAheadDigest(receiptDigest) && sources.contains(where: { $0.snapshot.id == sourceSnapshotID && $0.snapshot.configuredScope.id == sourceScopeID && $0.snapshot.sourceVersion == sourceVersion }) && (tripIdentity == nil || trips.contains(where: { $0.identity == tripIdentity && $0.sourceScopeID == sourceScopeID && $0.sourceVersion == sourceVersion }))
    }
}
private func lookAheadDigest(_ value: String) -> Bool { value.utf8.count == 64 && value.utf8.allSatisfy { ($0 >= 48 && $0 <= 57) || ($0 >= 97 && $0 <= 102) } }

/// This is intentionally local to the unmounted TD-50 bridge.  A future
/// production bridge must construct this material from TD-50's sealed output;
/// no caller can supply a digest-shaped substitute.
private func capacityAuthorityDigest(assessment: TrustedDayCapacityAssessment, sources: [TrustedDayLookAheadSource], horizon: TrustedDayLookAheadHorizon, selectedDay: Date, timeZoneIdentifier: String, generatedAt: Date, generation: Int, expiresAt: Date) -> String {
    let sourceMaterial = sources.sorted { $0.snapshot.id.uuidString < $1.snapshot.id.uuidString }.map { source in
        [source.snapshot.id.uuidString, source.snapshot.configuredScope.id.rawValue, source.snapshot.sourceVersion,
         String(source.snapshot.observedAt.timeIntervalSinceReferenceDate),
         source.snapshot.lastSuccessfulObservationAt.map { String($0.timeIntervalSinceReferenceDate) } ?? "none",
         source.snapshot.evidenceIDs.map { $0.rawValue.uuidString }.sorted().map(lookAheadFrame).joined(),
         String(source.expiresAt.timeIntervalSinceReferenceDate)].map(lookAheadFrame).joined()
    }.map(lookAheadFrame).joined()
    let evidence = [assessment.evidence.taskIdentities, assessment.evidence.commitmentIdentities, assessment.evidence.reservationIdentities, assessment.evidence.sourceIdentities]
        .map { $0.map(lookAheadCanonicalIdentity).map(lookAheadFrame).joined() }.map(lookAheadFrame).joined()
    let reports = assessment.taskReports.map { report in
        let task = report.task
        let taskMaterial = [lookAheadCanonicalIdentity(task.identity), task.dueAt.map { String($0.timeIntervalSinceReferenceDate) } ?? "none", task.doAt.map { String($0.timeIntervalSinceReferenceDate) } ?? "none", task.hardDeadline.map { String($0.timeIntervalSinceReferenceDate) } ?? "none", task.estimate.map { String($0.duration) } ?? "none", task.priority?.rawValue ?? "none", task.dependencies.map(lookAheadCanonicalIdentity).map(lookAheadFrame).joined(), task.project ?? "none", task.context ?? "none", task.assignee ?? "none", task.completionAuthority.rawValue].map(lookAheadFrame).joined()
        return [taskMaterial, report.risks.map(lookAheadCanonicalRisk).map(lookAheadFrame).joined()].map(lookAheadFrame).joined()
    }.map(lookAheadFrame).joined()
    let material = ["TD53-capacity-authority-v3", horizon.rawValue, String(selectedDay.timeIntervalSinceReferenceDate), timeZoneIdentifier, String(generatedAt.timeIntervalSinceReferenceDate), assessment.state == .feasible ? "feasible" : assessment.state == .overloaded ? "overloaded" : "indeterminate", String(assessment.availableDuration), String(assessment.estimatedWorkDuration), reports, assessment.risks.map(lookAheadCanonicalRisk).map(lookAheadFrame).joined(), evidence, sourceMaterial, String(generation), String(expiresAt.timeIntervalSinceReferenceDate)].map(lookAheadFrame).joined()
    return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
}

private func lookAheadCanonicalIdentity(_ identity: TrustedDayCapacityExternalIdentity) -> String { [identity.sourceID, identity.objectID, identity.revision].map(lookAheadFrame).joined() }
private func lookAheadCanonicalRisk(_ risk: TrustedDayCapacityRisk) -> String {
    switch risk {
    case let .missingEstimate(identity): return ["missingEstimate", lookAheadCanonicalIdentity(identity)].map(lookAheadFrame).joined()
    case let .unavailableSource(identity): return ["unavailableSource", lookAheadCanonicalIdentity(identity)].map(lookAheadFrame).joined()
    case let .partialSource(identity): return ["partialSource", lookAheadCanonicalIdentity(identity)].map(lookAheadFrame).joined()
    case let .staleSource(identity): return ["staleSource", lookAheadCanonicalIdentity(identity)].map(lookAheadFrame).joined()
    case let .unknownPredecessor(task, predecessor): return ["unknownPredecessor", lookAheadCanonicalIdentity(task), lookAheadCanonicalIdentity(predecessor)].map(lookAheadFrame).joined()
    case let .dependencyCycle(identity): return ["dependencyCycle", lookAheadCanonicalIdentity(identity)].map(lookAheadFrame).joined()
    case let .overloaded(required, available): return ["overloaded", String(required), String(available)].map(lookAheadFrame).joined()
    case let .unknown(unknown):
        switch unknown {
        case let .source(value): return ["unknownSource", value].map(lookAheadFrame).joined()
        case let .calendarWindow(value): return ["unknownCalendarWindow", value].map(lookAheadFrame).joined()
        case let .taskField(identity, field): return ["unknownTaskField", lookAheadCanonicalIdentity(identity), field].map(lookAheadFrame).joined()
        }
    }
}
private func lookAheadFrame(_ value: String) -> String { "\(value.utf8.count):\(value)" }

struct TrustedDayLookAheadAuthority: Equatable, Sendable {
    let horizon: TrustedDayLookAheadHorizon
    let selectedDay: Date
    let timeZoneIdentifier: String
    let generatedAt: Date
    let expiresAt: Date
    let sources: [TrustedDayLookAheadSource]
    let capacity: TrustedDayLookAheadCapacityAuthority
    let flexibleReceipts: [TrustedDayLookAheadFlexibleReceipt]
    let trips: [TrustedDayLookAheadTrip]

    fileprivate init(horizon: TrustedDayLookAheadHorizon, selectedDay: Date, timeZoneIdentifier: String, generatedAt: Date, expiresAt: Date, sources: [TrustedDayLookAheadSource], capacity: TrustedDayLookAheadCapacityAuthority, flexibleReceipts: [TrustedDayLookAheadFlexibleReceipt], trips: [TrustedDayLookAheadTrip]) throws {
        guard TimeZone(identifier: timeZoneIdentifier)?.identifier == timeZoneIdentifier,
              selectedDay.timeIntervalSinceReferenceDate.isFinite,
              generatedAt.timeIntervalSinceReferenceDate.isFinite,
              expiresAt.timeIntervalSinceReferenceDate.isFinite,
              generatedAt < expiresAt,
              !sources.isEmpty,
              sources.count == Set(sources.map { $0.snapshot.configuredScope.id }).count,
              sources.count == Set(sources.map { $0.snapshot.id }).count,
              sources.allSatisfy({ $0.expiresAt >= generatedAt && $0.expiresAt <= expiresAt }),
              trips.count == Set(trips.map(\.identity)).count,
              trips.allSatisfy({ trip in
                  trip.startsAt.timeIntervalSinceReferenceDate.isFinite
                      && TimeZone(identifier: trip.timeZoneIdentifier)?.identifier == trip.timeZoneIdentifier
                      && !trip.identity.isEmpty
                      && sources.contains(where: { source in
                          source.snapshot.configuredScope.id == trip.sourceScopeID
                              && source.snapshot.sourceVersion == trip.sourceVersion
                      })
              }),
              capacity.valid(for: sources, horizon: horizon, selectedDay: selectedDay, timeZoneIdentifier: timeZoneIdentifier, generatedAt: generatedAt, at: generatedAt),
              Set(flexibleReceipts.map(\.operationID)).count == flexibleReceipts.count,
              flexibleReceipts.allSatisfy({ $0.valid(for: sources, trips: trips, at: generatedAt) }),
              Self.horizonIsBound(horizon, selectedDay: selectedDay, generatedAt: generatedAt, timeZoneIdentifier: timeZoneIdentifier, trips: trips)
        else { throw TrustedDayLookAheadError.unavailable }
        self.horizon = horizon; self.selectedDay = selectedDay; self.timeZoneIdentifier = timeZoneIdentifier
        self.generatedAt = generatedAt; self.expiresAt = expiresAt; self.sources = sources
        self.capacity = capacity; self.flexibleReceipts = flexibleReceipts; self.trips = trips
    }

    fileprivate func isCurrent(at now: Date) -> Bool {
        now.timeIntervalSinceReferenceDate.isFinite && now >= generatedAt && now < expiresAt && capacity.valid(for: sources, horizon: horizon, selectedDay: selectedDay, timeZoneIdentifier: timeZoneIdentifier, generatedAt: generatedAt, at: now) && flexibleReceipts.allSatisfy { $0.valid(for: sources, trips: trips, at: now) } && sources.allSatisfy { $0.valid(at: now) }
    }
    private static func horizonIsBound(_ horizon: TrustedDayLookAheadHorizon, selectedDay: Date, generatedAt: Date, timeZoneIdentifier: String, trips: [TrustedDayLookAheadTrip]) -> Bool {
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .init(identifier: timeZoneIdentifier)!
        switch horizon {
        case .tomorrow: return calendar.isDate(selectedDay, inSameDayAs: calendar.date(byAdding: .day, value: 1, to: generatedAt)!)
        case .week: return selectedDay >= calendar.startOfDay(for: generatedAt) && selectedDay < calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: generatedAt))!
        case .trip: return !trips.isEmpty && trips.contains { calendar.isDate($0.startsAt, inSameDayAs: selectedDay) }
        }
    }
}

struct TrustedDayLookAheadResult: Equatable, Sendable {
    let horizon: TrustedDayLookAheadHorizon
    let selectedDay: Date
    let timeZoneIdentifier: String
    let generatedAt: Date
    let expiresAt: Date
    let sourceSnapshotIDs: [UUID]
    /// The visible provenance row for every source used in this bounded read.
    /// The UI can show the scope, version, and observation age without making a
    /// second source query or inventing a combined calendar.
    let sourceProvenance: [TrustedDayLookAheadSourceProvenance]
    let load: TrustedDayCapacityLoadState
    let risks: [TrustedDayCapacityRisk]
    let flexibleReviewReceipts: [TrustedDayLookAheadFlexibleReceipt]
    let trips: [TrustedDayLookAheadTrip]
    let returnToToday: Bool
}

struct TrustedDayLookAheadSourceProvenance: Equatable, Sendable {
    let snapshotID: UUID
    let scopeID: ConfiguredSourceScopeID
    let sourceVersion: String
    let observedAt: Date
    let lastSuccessfulObservationAt: Date
    let expiresAt: Date
}

enum TrustedDayLookAheadPlanner {
    static func prepare(_ authority: TrustedDayLookAheadAuthority, now: Date) throws -> TrustedDayLookAheadResult {
        guard authority.isCurrent(at: now) else { throw TrustedDayLookAheadError.staleAuthority }
        guard authority.capacity.assessment.state != .indeterminate else { throw TrustedDayLookAheadError.unavailable }
        guard !authority.sources.contains(where: { !$0.valid(at: now) }) else { throw TrustedDayLookAheadError.staleAuthority }
        let readiness = authority.trips.map(\.readiness)
        guard !readiness.contains(.unavailable), !readiness.contains(.stale), !readiness.contains(.partial), !readiness.contains(.unknown) else { throw TrustedDayLookAheadError.unavailable }
        let provenance = authority.sources.map { source in
            TrustedDayLookAheadSourceProvenance(snapshotID: source.snapshot.id, scopeID: source.snapshot.configuredScope.id, sourceVersion: source.snapshot.sourceVersion, observedAt: source.snapshot.observedAt, lastSuccessfulObservationAt: source.snapshot.lastSuccessfulObservationAt!, expiresAt: source.expiresAt)
        }.sorted { $0.snapshotID.uuidString < $1.snapshotID.uuidString }
        return .init(horizon: authority.horizon, selectedDay: authority.selectedDay, timeZoneIdentifier: authority.timeZoneIdentifier, generatedAt: authority.generatedAt, expiresAt: authority.expiresAt, sourceSnapshotIDs: provenance.map(\.snapshotID), sourceProvenance: provenance, load: authority.capacity.assessment.state, risks: authority.capacity.assessment.risks, flexibleReviewReceipts: authority.flexibleReceipts, trips: authority.trips.sorted { lhs, rhs in
            lhs.startsAt == rhs.startsAt ? lhs.identity < rhs.identity : lhs.startsAt < rhs.startsAt
        }, returnToToday: true)
    }
}

/// A local receipt records only an explicit review decision. It cannot execute
/// an external action; "open" is a return target, not a write instruction.
enum TrustedDayLookAheadReviewAction: String, Codable, Sendable { case openToday, dismiss }
struct TrustedDayLookAheadReviewReceipt: Codable, Equatable, Sendable {
    let operationID: UUID
    let resultDigest: String
    let action: TrustedDayLookAheadReviewAction
    let expiresAt: Date
    let undone: Bool
}

/// This is intentionally only a receipt journal.  It has no source adapter,
/// calendar writer, or task writer.  A runtime issuer must supply the sealed
/// journal key; without one, look-ahead actions are unavailable rather than
/// silently becoming an unreviewed local preference.
struct TrustedDayLookAheadReviewLedger: Sendable {
    private struct State: Codable, Sendable {
        let version: Int
        let receipts: [TrustedDayLookAheadReviewReceipt]
    }

    private var receipts: [UUID: TrustedDayLookAheadReviewReceipt]
    private let sealingKey: SymmetricKey
    private static let capacity = 256

    fileprivate init(receipts: [UUID: TrustedDayLookAheadReviewReceipt], sealingKey: SymmetricKey) {
        self.receipts = receipts
        self.sealingKey = sealingKey
    }

    mutating func review(operationID: UUID, result: TrustedDayLookAheadResult, action: TrustedDayLookAheadReviewAction, now: Date) throws -> TrustedDayLookAheadReviewReceipt {
        guard now.timeIntervalSinceReferenceDate.isFinite, now < result.expiresAt else {
            throw TrustedDayLookAheadError.staleAuthority
        }
        let digest = canonical(result)
        if let old = receipts[operationID] {
            guard old.resultDigest == digest && old.action == action else { throw TrustedDayLookAheadError.collision }
            guard now < old.expiresAt else { throw TrustedDayLookAheadError.staleAuthority }
            guard !old.undone else { throw TrustedDayLookAheadError.replay }
            return old
        }
        guard receipts.count < Self.capacity else { throw TrustedDayLookAheadError.capacity }
        let receipt = TrustedDayLookAheadReviewReceipt(operationID: operationID, resultDigest: digest, action: action, expiresAt: result.expiresAt, undone: false)
        receipts[operationID] = receipt
        return receipt
    }

    mutating func undo(operationID: UUID, now: Date) throws -> TrustedDayLookAheadReviewReceipt {
        guard var receipt = receipts[operationID] else { throw TrustedDayLookAheadError.replay }
        guard now.timeIntervalSinceReferenceDate.isFinite, now < receipt.expiresAt else { throw TrustedDayLookAheadError.staleAuthority }
        guard !receipt.undone else { throw TrustedDayLookAheadError.replay }
        receipt = .init(operationID: receipt.operationID, resultDigest: receipt.resultDigest, action: receipt.action, expiresAt: receipt.expiresAt, undone: true)
        receipts[operationID] = receipt
        return receipt
    }

    func sealedState() throws -> Data {
        let records = receipts.values.sorted { $0.operationID.uuidString < $1.operationID.uuidString }
        let payload = try JSONEncoder().encode(State(version: 1, receipts: records))
        let mac = HMAC<SHA256>.authenticationCode(for: payload, using: sealingKey)
        var framed = Data("TD53:1:".utf8)
        framed.append(payload)
        framed.append(contentsOf: mac)
        return framed
    }

    fileprivate static func open(sealedState: Data, sealingKey: SymmetricKey) throws -> Self {
        let prefix = Data("TD53:1:".utf8)
        let macLength = 32
        guard sealedState.starts(with: prefix), sealedState.count > prefix.count + macLength else { throw TrustedDayLookAheadError.unavailable }
        let payload = sealedState.dropFirst(prefix.count).dropLast(macLength)
        let mac = sealedState.suffix(macLength)
        guard HMAC<SHA256>.isValidAuthenticationCode(mac, authenticating: payload, using: sealingKey) else { throw TrustedDayLookAheadError.unavailable }
        let state = try JSONDecoder().decode(State.self, from: payload)
        guard state.version == 1, state.receipts.count <= capacity,
              state.receipts.count == Set(state.receipts.map(\.operationID)).count
        else { throw TrustedDayLookAheadError.unavailable }
        return .init(receipts: Dictionary(uniqueKeysWithValues: state.receipts.map { ($0.operationID, $0) }), sealingKey: sealingKey)
    }

    private func canonical(_ result: TrustedDayLookAheadResult) -> String {
        let sourceIDs = result.sourceSnapshotIDs.map(\.uuidString).sorted().map(frame).joined()
        let provenance = result.sourceProvenance.sorted { $0.snapshotID.uuidString < $1.snapshotID.uuidString }.map { source in
            [source.snapshotID.uuidString, source.scopeID.rawValue, source.sourceVersion, source.observedAt.timeIntervalSinceReferenceDate.description, source.lastSuccessfulObservationAt.timeIntervalSinceReferenceDate.description, source.expiresAt.timeIntervalSinceReferenceDate.description]
                .map(frame).joined()
        }.map(frame).joined()
        let trips = result.trips.map { trip in
            [trip.identity, trip.timeZoneIdentifier, trip.startsAt.timeIntervalSinceReferenceDate.description, String(describing: trip.readiness), trip.sourceScopeID.rawValue, trip.sourceVersion]
                .map(frame).joined()
        }.map(frame).joined()
        let flexible = result.flexibleReviewReceipts.sorted { $0.operationID.uuidString < $1.operationID.uuidString }.map { receipt in
            [receipt.operationID.uuidString, receipt.sourceSnapshotID.uuidString, receipt.sourceScopeID.rawValue, receipt.sourceVersion, receipt.tripIdentity ?? "none", receipt.evidenceSignature, receipt.intentDigest, receipt.receiptDigest, receipt.journalID.uuidString, String(receipt.generation), String(receipt.lineageSequence), receipt.expiresAt.timeIntervalSinceReferenceDate.description]
                .map(frame).joined()
        }.map(frame).joined()
        let risks = result.risks.map(canonicalRisk).sorted().map(frame).joined()
        let value = [result.horizon.rawValue, result.selectedDay.timeIntervalSinceReferenceDate.description, result.timeZoneIdentifier, result.generatedAt.timeIntervalSinceReferenceDate.description, result.expiresAt.timeIntervalSinceReferenceDate.description, String(describing: result.load), risks, sourceIDs, provenance, flexible, trips, result.returnToToday.description].map(frame).joined()
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func canonicalRisk(_ risk: TrustedDayCapacityRisk) -> String {
        switch risk {
        case let .missingEstimate(identity): return ["missingEstimate", canonical(identity)].map(frame).joined()
        case let .unavailableSource(identity): return ["unavailableSource", canonical(identity)].map(frame).joined()
        case let .partialSource(identity): return ["partialSource", canonical(identity)].map(frame).joined()
        case let .staleSource(identity): return ["staleSource", canonical(identity)].map(frame).joined()
        case let .unknownPredecessor(task, predecessor): return ["unknownPredecessor", canonical(task), canonical(predecessor)].map(frame).joined()
        case let .dependencyCycle(identity): return ["dependencyCycle", canonical(identity)].map(frame).joined()
        case let .overloaded(required, available): return ["overloaded", String(required), String(available)].map(frame).joined()
        case let .unknown(unknown):
            switch unknown {
            case let .source(value): return ["unknownSource", value].map(frame).joined()
            case let .calendarWindow(value): return ["unknownCalendarWindow", value].map(frame).joined()
            case let .taskField(identity, field): return ["unknownTaskField", canonical(identity), field].map(frame).joined()
            }
        }
    }

    private func canonical(_ identity: TrustedDayCapacityExternalIdentity) -> String {
        [identity.sourceID, identity.objectID, identity.revision].map(frame).joined()
    }

    private func frame(_ value: String) -> String { "\(value.utf8.count):\(value)" }
}

#if DEBUG
extension TrustedDayLookAheadCapacityAuthority {
    /// Test-only observation; no production issuer or mutable capability escapes.
    var debugAssessment: TrustedDayCapacityAssessment { assessment }
}

enum TrustedDayLookAheadDebugAuthority {
    static func issue(horizon: TrustedDayLookAheadHorizon, selectedDay: Date, timeZoneIdentifier: String, generatedAt: Date, expiresAt: Date, sources: [TrustedDayLookAheadSource], capacity: TrustedDayCapacityAssessment, flexibleReceipts: [TrustedDayLookAheadFlexibleReceipt] = [], trips: [TrustedDayLookAheadTrip] = [], generation: Int = 0, evidenceDigestOverride: String? = nil) throws -> TrustedDayLookAheadAuthority {
        let bindings = sources.map { TrustedDayLookAheadCapacityBinding(snapshotID: $0.snapshot.id, scopeID: $0.snapshot.configuredScope.id, sourceVersion: $0.snapshot.sourceVersion) }.sorted { $0.snapshotID.uuidString < $1.snapshotID.uuidString }
        let evidenceDigest = evidenceDigestOverride ?? capacityAuthorityDigest(assessment: capacity, sources: sources, horizon: horizon, selectedDay: selectedDay, timeZoneIdentifier: timeZoneIdentifier, generatedAt: generatedAt, generation: generation, expiresAt: expiresAt)
        let capacityAuthority = TrustedDayLookAheadCapacityAuthority(assessment: capacity, bindings: bindings, evidenceDigest: evidenceDigest, generation: generation, expiresAt: expiresAt)
        return try .init(horizon: horizon, selectedDay: selectedDay, timeZoneIdentifier: timeZoneIdentifier, generatedAt: generatedAt, expiresAt: expiresAt, sources: sources, capacity: capacityAuthority, flexibleReceipts: flexibleReceipts, trips: trips)
    }
    static func capacityProof(in authority: TrustedDayLookAheadAuthority) -> String { authority.capacity.evidenceDigest }
    static func flexibleReceipt(operationID: UUID = UUID(), source: TrustedDayLookAheadSource, tripIdentity: String? = nil, generation: Int = 0, lineageSequence: Int = 0, expiresAt: Date, evidenceSeed: String = "fixture", intentSeed: String = "fixture", journalID: UUID = UUID()) -> TrustedDayLookAheadFlexibleReceipt {
        func digest(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
        let evidence = digest("evidence:\(evidenceSeed)")
        let intent = digest("intent:\(intentSeed)")
        let receipt = digest([operationID.uuidString, source.snapshot.id.uuidString, source.snapshot.configuredScope.id.rawValue, source.snapshot.sourceVersion, tripIdentity ?? "none", evidence, intent, journalID.uuidString, String(generation), String(lineageSequence), String(expiresAt.timeIntervalSinceReferenceDate)].map(lookAheadFrame).joined())
        return .init(operationID: operationID, sourceSnapshotID: source.snapshot.id, sourceScopeID: source.snapshot.configuredScope.id, sourceVersion: source.snapshot.sourceVersion, tripIdentity: tripIdentity, evidenceSignature: evidence, intentDigest: intent, receiptDigest: receipt, journalID: journalID, generation: generation, lineageSequence: lineageSequence, expiresAt: expiresAt)
    }
}

enum TrustedDayLookAheadDebugReviewLedger {
    static func create(key: Data) throws -> TrustedDayLookAheadReviewLedger {
        guard key.count == 32 else { throw TrustedDayLookAheadError.unavailable }
        return .init(receipts: [:], sealingKey: .init(data: key))
    }

    static func open(_ data: Data, key: Data) throws -> TrustedDayLookAheadReviewLedger {
        guard key.count == 32 else { throw TrustedDayLookAheadError.unavailable }
        return try .open(sealedState: data, sealingKey: .init(data: key))
    }
}
#endif
