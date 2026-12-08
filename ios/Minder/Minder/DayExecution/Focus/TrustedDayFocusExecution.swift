import CryptoKit
import Foundation

/// TD-57 is a local execution aid.  It projects one exact, already-reviewed
/// TD-51 placement or TD-52 flexible-time decision.  It never creates review
/// authority and it never writes a provider or source.
enum TrustedDayFocusAction: String, Codable, CaseIterable, Sendable { case pauseSuggestion, skipSuggestion, completeSuggestion, undoSuggestion }
enum TrustedDayFocusStatus: String, Codable, Equatable, Sendable { case currentComplete, stale, partial, unknown }
enum TrustedDayFocusWhy: String, Codable, Equatable, Sendable { case reviewedPlacement, reviewedFlexibleTime }
enum TrustedDayFocusError: Error, Equatable, Sendable { case unavailable, conflict, reviewRequired, replay, collision, expired, capacity, corrupt, featureDisabled, undoUnavailable }

/// The capability is deliberately opaque.  Callers can retain it only after
/// the ledger binds it to an exact focus input, and cannot construct one.
struct TrustedDayFocusOperation: Equatable, Sendable {
    let id: UUID
    fileprivate let generation: Int
    fileprivate let expiresAt: Date
    fileprivate let intent: Data
    fileprivate let tag: Data
}

struct TrustedDayFocusPlacementLineage: Equatable, Sendable {
    let reviewID: UUID
    let operationID: UUID
    let epoch: Int
    let sequence: Int
    let targetID: UUID
    let authorityDigest: Data
    let action: String
    let resultDigest: Data
}

struct TrustedDayFocusFlexibleLineage: Equatable, Sendable {
    let operationID: TrustedDayFlexibleTimeOperationID
    let occurrenceID: TrustedDayFlexibleTimeOccurrenceID
    let journalID: UUID
    let generation: Int
    let sequence: Int
    let action: TrustedDayFlexibleTimeAction
    let result: TrustedDayFlexibleTimeReviewState
    let evidenceSignature: String
    let planSignature: String
    let evaluatedAt: Date
}

/// A concrete adapter, not a UUID/string surrogate.  Construction revalidates
/// the exact TD-51/TD-52 receipt and its source inputs at the time Focus opens.
struct TrustedDayFocusAuthority: Equatable, Sendable {
    let why: TrustedDayFocusWhy
    let placement: TrustedDayFocusPlacementLineage?
    let flexible: TrustedDayFocusFlexibleLineage?
    let snapshots: [SourceSnapshot]
    let evidence: [SourceEvidence]
    let observedAt: Date
    let evaluatedAt: Date
    let expiresAt: Date
    let maximumEvidenceAge: TimeInterval
    let sourceDigest: Data
    fileprivate let placementCurrentness: TrustedDayTimePlacementFocusCurrentness?
    /// A file-scoped seal makes the synthesized memberwise initializer
    /// unavailable to every other Minder source file.  Source fields remain
    /// inspectable, but cannot become authority.
    fileprivate let seal: Data
    fileprivate static let authorityKey = SymmetricKey(size: .bits256)

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.why == rhs.why && lhs.placement == rhs.placement && lhs.flexible == rhs.flexible && lhs.snapshots == rhs.snapshots && lhs.evidence == rhs.evidence && lhs.observedAt == rhs.observedAt && lhs.evaluatedAt == rhs.evaluatedAt && lhs.expiresAt == rhs.expiresAt && lhs.maximumEvidenceAge == rhs.maximumEvidenceAge && lhs.sourceDigest == rhs.sourceDigest && lhs.seal == rhs.seal
    }

    fileprivate static func sealed(why: TrustedDayFocusWhy, placement: TrustedDayFocusPlacementLineage?, flexible: TrustedDayFocusFlexibleLineage?, snapshots: [SourceSnapshot], evidence: [SourceEvidence], observedAt: Date, evaluatedAt: Date, expiresAt: Date, maximumEvidenceAge: TimeInterval, sourceDigest: Data, placementCurrentness: TrustedDayTimePlacementFocusCurrentness? = nil) -> Self {
        .init(why: why, placement: placement, flexible: flexible, snapshots: snapshots, evidence: evidence, observedAt: observedAt, evaluatedAt: evaluatedAt, expiresAt: expiresAt, maximumEvidenceAge: maximumEvidenceAge, sourceDigest: sourceDigest, placementCurrentness: placementCurrentness, seal: signature(why: why, placement: placement, flexible: flexible, snapshots: snapshots, evidence: evidence, observedAt: observedAt, evaluatedAt: evaluatedAt, expiresAt: expiresAt, maximumEvidenceAge: maximumEvidenceAge, sourceDigest: sourceDigest))
    }

    fileprivate static func signature(why: TrustedDayFocusWhy, placement: TrustedDayFocusPlacementLineage?, flexible: TrustedDayFocusFlexibleLineage?, snapshots: [SourceSnapshot], evidence: [SourceEvidence], observedAt: Date, evaluatedAt: Date, expiresAt: Date, maximumEvidenceAge: TimeInterval, sourceDigest: Data) -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let sources = (try? encoder.encode(snapshots)) ?? Data()
        let records = (try? encoder.encode(evidence)) ?? Data()
        let placementBytes = placement.map { Data("\($0.reviewID.uuidString):\($0.operationID.uuidString):\($0.epoch):\($0.sequence):\($0.targetID.uuidString):\($0.action)".utf8) } ?? Data()
        let flexibleBytes = flexible.map { Data("\($0.operationID.rawValue.uuidString):\($0.occurrenceID.seriesID.rawValue.uuidString):\($0.occurrenceID.localDate):\($0.journalID.uuidString):\($0.generation):\($0.sequence):\($0.action.rawValue):\($0.result.rawValue):\($0.evidenceSignature):\($0.planSignature)".utf8) } ?? Data()
        let material = focusDigest([Data(why.rawValue.utf8), placementBytes, flexibleBytes, sources, records, Data(observedAt.timeIntervalSinceReferenceDate.description.utf8), Data(evaluatedAt.timeIntervalSinceReferenceDate.description.utf8), Data(expiresAt.timeIntervalSinceReferenceDate.description.utf8), Data(maximumEvidenceAge.description.utf8), sourceDigest])
        return Data(HMAC<SHA256>.authenticationCode(for: material, using: authorityKey))
    }

    /// Only consumes a proof issued by TD-51's sealed ledger.  Raw placement
    /// receipts are deliberately not accepted here because they are review
    /// data, not authority to enter Focus.
    static func placement(proof: TrustedDayTimePlacementFocusProof, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger, evaluatedAt: Date, maximumEvidenceAge: TimeInterval) throws -> Self {
        let currentness: TrustedDayTimePlacementFocusCurrentness
        do { currentness = try TrustedDayTimePlacementEngine().focusCurrentness(proof: proof, input: input, ledger: ledger) }
        catch { throw TrustedDayFocusError.reviewRequired }
        let receipt = proof.receipt
        guard evaluatedAt.timeIntervalSinceReferenceDate.isFinite, maximumEvidenceAge.isFinite, maximumEvidenceAge >= 0, maximumEvidenceAge <= 900,
              !receipt.undone,
              receipt.afterState == .planned else { throw TrustedDayFocusError.reviewRequired }
        let snapshots = proof.snapshots
        let observedAt = snapshots.map(\.observedAt).min() ?? .distantPast
        let expiry = snapshots.compactMap(\.lastSuccessfulObservationAt).min()?.addingTimeInterval(maximumEvidenceAge) ?? .distantPast
        let authority = Self.sealed(why: .reviewedPlacement,
                             placement: .init(reviewID: receipt.reviewID, operationID: receipt.operationID, epoch: receipt.epoch, sequence: receipt.sequence, targetID: receipt.afterID, authorityDigest: receipt.authorityDigest, action: receipt.action, resultDigest: receipt.resultDigest),
                             flexible: nil, snapshots: snapshots, evidence: [], observedAt: observedAt, evaluatedAt: evaluatedAt, expiresAt: expiry, maximumEvidenceAge: maximumEvidenceAge,
                             sourceDigest: focusDigest([receipt.authorityDigest, receipt.resultDigest, Data(receipt.afterID.uuidString.utf8)]), placementCurrentness: currentness)
        try authority.validate(at: evaluatedAt)
        return authority
    }

    static func flexible(receipt: TrustedDayFlexibleTimeReviewReceipt, evaluation: TrustedDayFlexibleTimeEvaluation) throws -> Self {
        let authority = evaluation.authority
        let now = authority.policyClock.now()
        guard receipt.action == .move,
              receipt.resultingState == .acceptedLocally,
              !receipt.sourceWasChanged,
              receipt.evidenceSignature == evaluation.evidenceSignature,
              receipt.evaluatedAt == evaluation.now,
              evaluation.snapshotID == authority.snapshot.id,
              now >= authority.evaluatedAt,
              now < authority.expiresAt else { throw TrustedDayFocusError.reviewRequired }
        let result = Self.sealed(why: .reviewedFlexibleTime,
                          placement: nil,
                          flexible: .init(operationID: receipt.operationID, occurrenceID: receipt.occurrenceID, journalID: receipt.lineage.journalID, generation: receipt.lineage.generation, sequence: receipt.lineage.sequence, action: receipt.action, result: receipt.resultingState, evidenceSignature: receipt.evidenceSignature, planSignature: receipt.planSignature, evaluatedAt: receipt.evaluatedAt),
                          snapshots: authority.snapshots, evidence: authority.evidence, observedAt: authority.snapshots.map(\.observedAt).min() ?? .distantPast,
                          evaluatedAt: evaluation.now, expiresAt: authority.expiresAt, maximumEvidenceAge: authority.maximumEvidenceAge,
                          sourceDigest: Data(receipt.evidenceSignature.utf8), placementCurrentness: nil)
        try result.validate(at: now)
        return result
    }

    fileprivate func validate(at now: Date) throws {
        guard now.timeIntervalSinceReferenceDate.isFinite, evaluatedAt.timeIntervalSinceReferenceDate.isFinite,
              seal == Self.signature(why: why, placement: placement, flexible: flexible, snapshots: snapshots, evidence: evidence, observedAt: observedAt, evaluatedAt: evaluatedAt, expiresAt: expiresAt, maximumEvidenceAge: maximumEvidenceAge, sourceDigest: sourceDigest),
              maximumEvidenceAge.isFinite, maximumEvidenceAge >= 0, maximumEvidenceAge <= 900,
              !snapshots.isEmpty, snapshots.count <= 32,
              Set(snapshots.map(\.id)).count == snapshots.count,
              now >= evaluatedAt, now < expiresAt,
              snapshots.allSatisfy({ snapshot in
                  guard let success = snapshot.lastSuccessfulObservationAt else { return false }
                  return snapshot.adapterKind == snapshot.configuredScope.adapterKind
                      && snapshot.permissionState == .authorized
                      && snapshot.refreshState == .current
                      && snapshot.completeness == .complete
                      && snapshot.retainedEvidencePolicy == .doNotDisplay
                      && snapshot.issueReason == nil
                      && snapshot.contractVersion == .current
                      && snapshot.configuredScope.contractVersion == .current
                      && snapshot.sourceVersion.isEmpty == false
                      && !snapshot.evidenceIDs.isEmpty
                      && Set(snapshot.evidenceIDs).count == snapshot.evidenceIDs.count
                      && success <= snapshot.observedAt
                      && snapshot.observedAt <= evaluatedAt
                      && evaluatedAt.timeIntervalSince(snapshot.observedAt) <= maximumEvidenceAge
                      && evaluatedAt.timeIntervalSince(success) <= maximumEvidenceAge
              }),
              (why == .reviewedPlacement ? placement != nil && flexible == nil : flexible != nil && placement == nil) else { throw TrustedDayFocusError.unavailable }
        if let placementCurrentness { do { try placementCurrentness.validate() } catch { throw TrustedDayFocusError.reviewRequired } }
        if why == .reviewedFlexibleTime {
            let evidenceIDs = Set(evidence.map(\.id))
            guard Set(evidence.map(\.id)).count == evidence.count,
                  Set(snapshots.flatMap(\.evidenceIDs)) == evidenceIDs,
                  evidence.allSatisfy({ record in
                      snapshots.contains { snapshot in
                          snapshot.configuredScope.id == record.configuredSourceScopeID
                              && snapshot.configuredScope.exactSourceIdentity == record.exactSourceIdentity
                              && snapshot.sourceVersion == record.sourceVersion
                              && snapshot.evidenceIDs.contains(record.id)
                              && record.contractVersion == .current
                      }
                  }) else { throw TrustedDayFocusError.unavailable }
        }
    }
}

#if DEBUG
/// Test-only negative fixtures.  Release callers cannot mint or alter Focus
/// authority; these fixtures exist solely to prove the seal rejects tampering.
enum TrustedDayFocusFixtureAuthorityIssuer {
    static func altered(_ value: TrustedDayFocusAuthority, snapshots: [SourceSnapshot]) -> TrustedDayFocusAuthority {
        .sealed(why: value.why, placement: value.placement, flexible: value.flexible, snapshots: snapshots, evidence: value.evidence, observedAt: value.observedAt, evaluatedAt: value.evaluatedAt, expiresAt: value.expiresAt, maximumEvidenceAge: value.maximumEvidenceAge, sourceDigest: value.sourceDigest)
    }
    static func tampered(_ value: TrustedDayFocusAuthority) -> TrustedDayFocusAuthority {
        .init(why: value.why, placement: value.placement, flexible: value.flexible, snapshots: value.snapshots, evidence: value.evidence, observedAt: value.observedAt, evaluatedAt: value.evaluatedAt, expiresAt: value.expiresAt, maximumEvidenceAge: value.maximumEvidenceAge, sourceDigest: value.sourceDigest, placementCurrentness: value.placementCurrentness, seal: Data())
    }
}
#endif

struct TrustedDayFocusInput: Equatable, Sendable {
    let focusID: UUID
    let authority: TrustedDayFocusAuthority
    let reviewAccepted: Bool
    let conflicts: Bool

    fileprivate func digest() -> Data {
        var values = [Data(focusID.uuidString.utf8), Data(authority.why.rawValue.utf8), authority.sourceDigest,
                      Data(String(authority.evaluatedAt.timeIntervalSinceReferenceDate).utf8), Data(String(authority.expiresAt.timeIntervalSinceReferenceDate).utf8)]
        if let placement = authority.placement { values += [Data(placement.reviewID.uuidString.utf8), Data(placement.operationID.uuidString.utf8), Data(placement.targetID.uuidString.utf8), placement.authorityDigest, placement.resultDigest, Data("\(placement.epoch):\(placement.sequence):\(placement.action)".utf8)] }
        if let flexible = authority.flexible { values += [Data(flexible.operationID.rawValue.uuidString.utf8), Data(flexible.occurrenceID.seriesID.rawValue.uuidString.utf8), Data(flexible.occurrenceID.localDate.utf8), Data(flexible.journalID.uuidString.utf8), Data("\(flexible.generation):\(flexible.sequence):\(flexible.action.rawValue):\(flexible.result.rawValue)".utf8), Data(flexible.evidenceSignature.utf8), Data(flexible.planSignature.utf8)] }
        return focusDigest(values)
    }

    fileprivate func validate(now: Date) throws {
        guard reviewAccepted else { throw TrustedDayFocusError.reviewRequired }
        guard !conflicts else { throw TrustedDayFocusError.conflict }
        try authority.validate(at: now)
    }
}

struct TrustedDayFocusSurface: Equatable, Sendable { let focusID: UUID; let why: TrustedDayFocusWhy; let sourceStatus: TrustedDayFocusStatus; let expiresAt: Date; let provenanceDigest: Data; let localOnly: Bool }
struct TrustedDayFocusReceipt: Equatable, Sendable { let operationID: UUID; let generation: Int; let sequence: Int; let action: TrustedDayFocusAction; let inputDigest: Data; let before: String; let after: String; let reversesOperationID: UUID?; let sourceWasChanged: Bool }

private struct FocusCapability: Codable, Equatable { let id: UUID; let generation: Int; let action: String; let intent: Data; let issuedAt: Double; let expiresAt: Double; let tag: Data }
private struct FocusRecord: Codable, Equatable { let id: UUID; let generation: Int; let sequence: Int; let action: String; let intent: Data; let before: String; let after: String; let reverses: UUID?; var undone: Bool; let result: Data }
private struct FocusState: Codable { var generation = 1; var nextSequence = 1; var state = "active"; var issued: [UUID: FocusCapability] = [:]; var records: [UUID: FocusRecord] = [:]; var retired: [UUID] = [] }
private struct FocusEnvelope: Codable { let schema: Int; let raw: Data; let tag: Data }

/// The raw URL/key constructor is fixture-only.  Release has no Focus ledger
/// until the sealed runtime issuer is mounted; `.unavailable()` fails closed.
final class TrustedDayFocusLedger {
    private struct Limits { let active, retired, issued: Int; static let production = Self(active: 64, retired: 512, issued: 64) }
    private static let schema = 3
    private static let lock = NSLock()
    private let url: URL; private let key: SymmetricKey; private let limits: Limits
    private init(url: URL, key: Data, limits: Limits = .production) { self.url = url; self.key = SymmetricKey(data: key); self.limits = limits }
    static func unavailable() -> TrustedDayFocusLedger? { nil }
    #if DEBUG
    static func createFixture(url: URL, key: Data) -> TrustedDayFocusLedger? { createFixture(url: url, key: key, activeCapacity: Limits.production.active, retiredCapacity: Limits.production.retired, issuedCapacity: Limits.production.issued) }
    /// Test-only small bounds exercise exact retirement without altering release limits.
    static func createFixture(url: URL, key: Data, activeCapacity: Int, retiredCapacity: Int, issuedCapacity: Int) -> TrustedDayFocusLedger? {
        guard key.count == 32, activeCapacity > 0, retiredCapacity >= activeCapacity, issuedCapacity > 0 else { return nil }; let ledger = Self(url: url, key: key, limits: .init(active: activeCapacity, retired: retiredCapacity, issued: issuedCapacity))
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard !FileManager.default.fileExists(atPath: url.path), ledger.write(.init()) else { return nil }; return ledger
    }
    static func openFixture(url: URL, key: Data) -> TrustedDayFocusLedger? { openFixture(url: url, key: key, activeCapacity: Limits.production.active, retiredCapacity: Limits.production.retired, issuedCapacity: Limits.production.issued) }
    static func openFixture(url: URL, key: Data, activeCapacity: Int, retiredCapacity: Int, issuedCapacity: Int) -> TrustedDayFocusLedger? {
        guard key.count == 32, activeCapacity > 0, retiredCapacity >= activeCapacity, issuedCapacity > 0 else { return nil }; let ledger = Self(url: url, key: key, limits: .init(active: activeCapacity, retired: retiredCapacity, issued: issuedCapacity))
        Self.lock.lock(); defer { Self.lock.unlock() }; return ledger.read() == nil ? nil : ledger
    }
    #endif
    func surface(_ input: TrustedDayFocusInput, now: Date) throws -> TrustedDayFocusSurface {
        try input.validate(now: now)
        return .init(focusID: input.focusID, why: input.authority.why, sourceStatus: .currentComplete, expiresAt: input.authority.expiresAt, provenanceDigest: input.digest(), localOnly: true)
    }
    func issue(id: UUID = UUID(), action: TrustedDayFocusAction, input: TrustedDayFocusInput, now: Date) throws -> TrustedDayFocusOperation {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard var state = read() else { throw TrustedDayFocusError.corrupt }
        try input.validate(now: now)
        let intent = intentDigest(action: action, input: input)
        if let existing = state.records[id] { guard existing.action == action.rawValue && existing.intent == intent else { throw TrustedDayFocusError.collision }; throw TrustedDayFocusError.replay }
        if let existing = state.issued[id] { guard existing.action == action.rawValue && existing.intent == intent else { throw TrustedDayFocusError.collision }; return operation(existing) }
        guard !state.retired.contains(id) else { throw TrustedDayFocusError.replay }
        guard state.issued.count < limits.issued else { throw TrustedDayFocusError.capacity }
        let expiry = min(input.authority.expiresAt, now.addingTimeInterval(300)); guard now < expiry else { throw TrustedDayFocusError.expired }
        let unsigned = FocusCapability(id: id, generation: state.generation, action: action.rawValue, intent: intent, issuedAt: now.timeIntervalSinceReferenceDate, expiresAt: expiry.timeIntervalSinceReferenceDate, tag: Data())
        let capability = sign(unsigned); state.issued[id] = capability
        guard write(state) else { throw TrustedDayFocusError.corrupt }; return operation(capability)
    }
    func apply(_ operation: TrustedDayFocusOperation, action: TrustedDayFocusAction, input: TrustedDayFocusInput, now: Date) throws -> TrustedDayFocusReceipt {
        // Classify an exact retained receipt or issued capability before asking
        // whether its source is still current.  Otherwise an expired operation
        // can be misreported as a generic unavailable day, obscuring the safe
        // retry/refresh path.  No state changes occur until input validates.
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard var state = read() else { throw TrustedDayFocusError.corrupt }; let intent = intentDigest(action: action, input: input)
        if let existing = state.records[operation.id] { guard existing.action == action.rawValue && existing.intent == intent else { throw TrustedDayFocusError.collision }; return receipt(existing) }
        guard !state.retired.contains(operation.id) else { throw TrustedDayFocusError.replay }
        guard let capability = state.issued[operation.id] else { throw TrustedDayFocusError.expired }
        guard capability.action == action.rawValue, capability.intent == intent else { throw TrustedDayFocusError.collision }
        guard capability.generation == state.generation, capability.generation == operation.generation, capability.expiresAt == operation.expiresAt.timeIntervalSinceReferenceDate, capability.tag == operation.tag, capability.issuedAt <= now.timeIntervalSinceReferenceDate, now.timeIntervalSinceReferenceDate < capability.expiresAt, capability.expiresAt - capability.issuedAt <= 300, capability.tag == sign(FocusCapability(id: capability.id, generation: capability.generation, action: capability.action, intent: capability.intent, issuedAt: capability.issuedAt, expiresAt: capability.expiresAt, tag: Data())).tag else { throw TrustedDayFocusError.expired }
        try input.validate(now: now)
        if action != .undoSuggestion, state.records.count >= limits.active {
            let staleIssued = state.issued.keys.filter { $0 != operation.id }.sorted { $0.uuidString < $1.uuidString }
            guard state.retired.count + state.records.count + staleIssued.count <= limits.retired else { throw TrustedDayFocusError.capacity }
            state.retired += state.records.keys.sorted { $0.uuidString < $1.uuidString }
            state.retired += staleIssued
            state.records.removeAll()
            for id in staleIssued { state.issued.removeValue(forKey: id) }
            state.generation += 1
        }
        let before = state.state
        let reversed: UUID?
        let after: String
        switch action {
        case .pauseSuggestion: after = "paused"; reversed = nil
        case .skipSuggestion: after = "skipSuggested"; reversed = nil
        case .completeSuggestion: after = "completionSuggested"; reversed = nil
        case .undoSuggestion:
            guard let candidate = state.records.values.filter({ !$0.undone && $0.action != TrustedDayFocusAction.undoSuggestion.rawValue && $0.after == state.state }).max(by: { $0.sequence < $1.sequence }) else { throw TrustedDayFocusError.undoUnavailable }
            guard candidate.generation == state.generation else { throw TrustedDayFocusError.undoUnavailable }
            after = candidate.before; reversed = candidate.id
            guard var target = state.records[candidate.id] else { throw TrustedDayFocusError.corrupt }; target.undone = true; state.records[candidate.id] = target
        }
        let record = FocusRecord(id: operation.id, generation: state.generation, sequence: state.nextSequence, action: action.rawValue, intent: intent, before: before, after: after, reverses: reversed, undone: false, result: focusDigest([intent, Data(before.utf8), Data(after.utf8), Data((reversed?.uuidString ?? "none").utf8)]))
        state.nextSequence += 1; state.issued.removeValue(forKey: operation.id); state.records[operation.id] = record; state.state = after
        guard write(state) else { throw TrustedDayFocusError.corrupt }; return receipt(record)
    }
    private func operation(_ value: FocusCapability) -> TrustedDayFocusOperation { .init(id: value.id, generation: value.generation, expiresAt: .init(timeIntervalSinceReferenceDate: value.expiresAt), intent: value.intent, tag: value.tag) }
    private func receipt(_ value: FocusRecord) -> TrustedDayFocusReceipt { .init(operationID: value.id, generation: value.generation, sequence: value.sequence, action: .init(rawValue: value.action)!, inputDigest: value.intent, before: value.before, after: value.after, reversesOperationID: value.reverses, sourceWasChanged: false) }
    private func sign(_ value: FocusCapability) -> FocusCapability { let raw = focusCapabilityBytes(value); return .init(id: value.id, generation: value.generation, action: value.action, intent: value.intent, issuedAt: value.issuedAt, expiresAt: value.expiresAt, tag: Data(HMAC<SHA256>.authenticationCode(for: raw, using: key))) }
    private func write(_ state: FocusState) -> Bool { guard valid(state), let raw = try? JSONEncoder().encode(state) else { return false }; let envelope = FocusEnvelope(schema: Self.schema, raw: raw, tag: Data(HMAC<SHA256>.authenticationCode(for: raw, using: key))); guard let data = try? JSONEncoder().encode(envelope) else { return false }; return (try? data.write(to: url, options: .atomic)) != nil }
    private func read() -> FocusState? { guard let data = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(FocusEnvelope.self, from: data), envelope.schema == Self.schema, HMAC<SHA256>.isValidAuthenticationCode(envelope.tag, authenticating: envelope.raw, using: key), let state = try? JSONDecoder().decode(FocusState.self, from: envelope.raw), valid(state) else { return nil }; return state }
    private func valid(_ state: FocusState) -> Bool { state.generation > 0 && state.nextSequence > 0 && state.issued.count <= limits.issued && state.records.count <= limits.active && state.retired.count <= limits.retired && Set(state.retired).count == state.retired.count && Set(state.issued.keys).isDisjoint(with: Set(state.records.keys)) && Set(state.issued.keys).isDisjoint(with: Set(state.retired)) && Set(state.records.keys).isDisjoint(with: Set(state.retired)) && state.records.values.allSatisfy { $0.generation == state.generation && $0.sequence > 0 && $0.sequence < state.nextSequence && ($0.reverses == nil || $0.action == TrustedDayFocusAction.undoSuggestion.rawValue) } }
}

private func focusDigest(_ values: [Data]) -> Data { var data = Data(); for value in values { var length = UInt64(value.count).bigEndian; data.append(Data(bytes: &length, count: MemoryLayout<UInt64>.size)); data.append(value) }; return Data(SHA256.hash(data: data)) }
private func intentDigest(action: TrustedDayFocusAction, input: TrustedDayFocusInput) -> Data { focusDigest([Data(action.rawValue.utf8), input.digest()]) }
private func focusCapabilityBytes(_ value: FocusCapability) -> Data { focusDigest([Data(value.id.uuidString.utf8), Data(value.generation.description.utf8), Data(value.action.utf8), value.intent, Data(value.issuedAt.description.utf8), Data(value.expiresAt.description.utf8)]) }
