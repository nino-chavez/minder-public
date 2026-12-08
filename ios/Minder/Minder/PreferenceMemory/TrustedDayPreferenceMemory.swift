import CryptoKit
import Foundation
#if DEBUG
import Security
#endif
#if canImport(Darwin)
import Darwin
#endif

/// Local, review-bound preference state. It deliberately has no provider, sync,
/// sharing, learning, inference, persistence side effect, or Calendar write.
struct TrustedDayPreferenceMemory: Sendable {
    private let registry: AuthorityRegistry
    init() { registry = .unavailable }
    private init(_ registry: AuthorityRegistry) { self.registry = registry }

    func activeRecordCount() throws -> Int { try registry.read { $0.records.count } }

    /// Validation and staging happen before consumption. A failed operation leaves
    /// both records and the global replay authority untouched, so a corrected
    /// separately-issued operation can be applied without residue.
    mutating func apply(_ operation: TrustedDayPreferenceOperation, now: Date) throws {
        try registry.apply(operation, callerNow: now)
    }

    func resolve(_ request: TrustedDayPreferenceRequest, now: Date) throws -> TrustedDayPreferenceResolution {
        try request.validate()
        if let fact = request.sourceFact, try registry.matches(fact, request: request, callerNow: now) { return .init(value: fact.value, kind: .sourceFact, why: "Exact current source fact", scope: fact.scope.redacted, evidence: fact.evidence.redacted, currentness: .current) }
        return try registry.read { journal in
            let authoritativeNow = try registry.policyNow(checking: now)
            let matches = journal.records.filter { $0.value.key == request.key && $0.value.scope.matches(request) && $0.value.active(authoritativeNow) && $0.status != .suggested }
            guard let record = matches.sorted(by: Record.preferred).first else { return .none(request) }
            return .init(value: record.value.value, kind: record.status.kind, why: "Stored reviewed preference", scope: record.value.scope.redacted, evidence: record.value.evidence.redacted, currentness: .stored)
        }
    }

    /// Codable durable state. The audit is redacted; active typed preference values
    /// are preserved so a restored local day behaves exactly like the saved one.
    func persistenceData() throws -> Data { try registry.read { try JSONEncoder().encode(try Persistence(journal: $0, registry: registry)) } }
    static func restoringPersistence(_ data: Data) throws -> Self { throw TrustedDayPreferenceError.featureUnavailable }
#if DEBUG
    static func createFixture(journalURL: URL, key: Data, clock: Date = Date()) -> Self? { AuthorityRegistry.createFixture(journalURL, key: key, clock: clock).map(Self.init) }
    static func openFixture(journalURL: URL, key: Data, clock: Date = Date()) -> Self? { AuthorityRegistry.openFixture(journalURL, key: key, clock: clock).map(Self.init) }
    /// Verifies that an export is the exact current snapshot of this same journal,
    /// then records one replay-protected verification receipt. It never imports data.
    static func fixtureVerifyExactSnapshot(_ data: Data, journalURL: URL, key: Data, clock: Date, now: Date) throws -> Self? {
        guard let registry = AuthorityRegistry.openFixture(journalURL, key: key, clock: clock) else { return nil }
        let persistence: Persistence
        do { persistence = try JSONDecoder().decode(Persistence.self, from: data) } catch { throw TrustedDayPreferenceError.corruptPersistence }
        try registry.verifyExactSnapshot(persistence, callerNow: now)
        return Self(registry)
    }
    static func debugSignedMalformedPersistence(journalURL: URL, key: Data, now: Date) -> Data? {
        guard let registry = AuthorityRegistry.openFixture(journalURL, key: key, clock: now) else { return nil }
        return try? Persistence.debugMalformed(using: registry, now: now)
    }
    static func debugFailNextFixtureWrite(journalURL: URL) { AuthorityRegistry.failNextFixtureWrite(journalURL) }
    func fixtureOperation(_ action: TrustedDayPreferenceOperation.Action, id: String, reviewID: String = "review", issuedAt: Date, expiresAt: Date, authorityKey: Data) throws -> TrustedDayPreferenceOperation { try registry.fixtureOperation(action, id: id, reviewID: reviewID, issuedAt: issuedAt, expiresAt: expiresAt, authorityKey: authorityKey) }
    mutating func debugSeedFixtureRecordCapacity(_ value: TrustedDayPreferenceValue, now: Date) throws { try registry.debugSeedFixtureRecordCapacity(value, now: now) }
    mutating func debugSeedFixtureOperationReceiptCapacity(_ scope: TrustedDayPreferenceScope, now: Date) throws { try registry.debugSeedFixtureOperationReceiptCapacity(scope, now: now) }
    mutating func debugFixtureCheckpointGeneration() throws { try registry.debugCheckpointGeneration() }
    mutating func debugFillRetiredOperationCapacity() throws { try registry.debugFillRetiredOperationCapacity() }
    static func debugSignedCurrentStateSubstitution(journalURL: URL, key: Data, now: Date) -> Data? {
        guard let registry = AuthorityRegistry.openFixture(journalURL, key: key, clock: now) else { return nil }
        return try? registry.debugSignedCurrentStateSubstitution()
    }
    static func debugSignedGenerationCheckpointSubstitution(journalURL: URL, key: Data, now: Date) -> Data? {
        guard let registry = AuthorityRegistry.openFixture(journalURL, key: key, clock: now) else { return nil }
        return try? registry.debugSignedGenerationCheckpointSubstitution()
    }
    static func debugSignedRetiredLineageSubstitution(journalURL: URL, key: Data, now: Date) -> Data? {
        guard let registry = AuthorityRegistry.openFixture(journalURL, key: key, clock: now) else { return nil }
        return try? registry.debugSignedRetiredLineageSubstitution()
    }
#endif
    func exportContentMinimized() throws -> [TrustedDayPreferenceExport] {
        try registry.read { journal in
            var result: [TrustedDayPreferenceExport] = []
            for record in journal.records {
                result.append(TrustedDayPreferenceExport(record))
            }
            return result.sorted { $0.historyDigest < $1.historyDigest }
        }
    }
    func inspectableHistory() throws -> [TrustedDayPreferenceSafeHistory] {
        try registry.history()
    }
}

enum TrustedDayPreferenceKey: String, CaseIterable, Sendable, Codable { case workingHours, boundary, buffer, defaultDuration, transportMode, routeAllowance, airportAllowance, routineWindow, noticeChoice, language, timeZone, mobilityAccessibility, vehicleConstraint, parkingAssumption, terminalTransferAssumption, planningInput }
enum TrustedDayPreferencePayload: Equatable, Sendable, Codable { case minutes(Int), text(String), timeZone(String), window(DateInterval), enabled(Bool), transportMode(TrustedDayTransportMode), mobility(TrustedDayMobilityConstraint), vehicle(TrustedDayVehicleConstraint), parking(TrustedDayParkingAssumption), terminalTransfer(TrustedDayTerminalTransferAssumption) }
enum TrustedDayTransportMode: String, CaseIterable, Sendable, Codable { case walk, bicycle, transit, rideshare, drive, airportShuttle, accessibleTransit }
enum TrustedDayMobilityConstraint: String, CaseIterable, Sendable, Codable { case none, stepFree, wheelchair, limitedWalking, extraTransferTime }
enum TrustedDayVehicleConstraint: String, CaseIterable, Sendable, Codable { case none, requiresCar, avoidDriving, electricCharging, rentalPickup }
enum TrustedDayParkingAssumption: String, CaseIterable, Sendable, Codable { case none, reserveAhead, onSite, remoteLot, valet, accessible }
enum TrustedDayTerminalTransferAssumption: String, CaseIterable, Sendable, Codable { case none, sameTerminal, shuttle, walk, train, accessibilityAssist }

struct TrustedDayPreferenceScope: Equatable, Sendable, Codable { let accountID: String; let sourceID: String?; let viewID: String?; let itemID: String?; let tripID: String?; let date: Date?; let timeZoneID: String?
    nonisolated var specificity: Int { [sourceID, viewID, itemID, tripID, timeZoneID].compactMap { $0 }.count + (date == nil ? 0 : 1) }
    var isExactOverrideScope: Bool { sourceID != nil && viewID != nil && itemID != nil && date != nil && timeZoneID != nil }
    var redacted: TrustedDayPreferenceSafeScope { .init(hasSource: sourceID != nil, hasView: viewID != nil, hasItem: itemID != nil, hasTrip: tripID != nil, date: date, timeZoneID: timeZoneID) }
    func matches(_ request: TrustedDayPreferenceRequest) -> Bool { accountID == request.accountID && (sourceID == nil || sourceID == request.sourceID) && (viewID == nil || viewID == request.viewID) && (itemID == nil || itemID == request.itemID) && (tripID == nil || tripID == request.tripID) && (date == nil || date == request.date) && (timeZoneID == nil || timeZoneID == request.timeZoneID) }
    func contains(_ narrower: TrustedDayPreferenceScope) -> Bool { accountID == narrower.accountID && (sourceID == nil || sourceID == narrower.sourceID) && (viewID == nil || viewID == narrower.viewID) && (itemID == nil || itemID == narrower.itemID) && (tripID == nil || tripID == narrower.tripID) && (date == nil || date == narrower.date) && (timeZoneID == nil || timeZoneID == narrower.timeZoneID) }
    func exact(_ request: TrustedDayPreferenceRequest) -> Bool { accountID == request.accountID && sourceID == request.sourceID && viewID == request.viewID && itemID == request.itemID && tripID == request.tripID && date == request.date && timeZoneID == request.timeZoneID }
    func validate() throws {
        let identifiers = [sourceID, viewID, itemID, tripID]
        let validIdentifiers = identifiers.allSatisfy { $0.map(Self.validID) ?? true }
        let validZone = timeZoneID.map { TimeZone(identifier: $0)?.identifier == $0 && $0.utf8.count <= 128 } ?? true
        guard Self.validID(accountID), validIdentifiers, validZone, date.map({ $0.timeIntervalSince1970.isFinite }) ?? true else { throw TrustedDayPreferenceError.malformedValue }
    }
    private nonisolated static func validID(_ id: String) -> Bool { !id.isEmpty && id.utf8.count <= 128 && id.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 && $0.properties.generalCategory != .format } }
}
struct TrustedDayPreferenceSafeScope: Equatable, Sendable, Codable { let hasSource: Bool; let hasView: Bool; let hasItem: Bool; let hasTrip: Bool; let date: Date?; let timeZoneID: String? }
struct TrustedDayPreferenceEvidence: Equatable, Sendable, Codable { let accountID: String; let sourceID: String?; let timeZoneID: String?; let sourceRevision: String; let observedAt: Date; let route: String; let snapshotDigest: String
    var redacted: TrustedDayPreferenceSafeEvidence { .init(observedAt: observedAt, revisionDigest: Digest.hash(sourceRevision), routeDigest: Digest.hash(route), snapshotDigest: snapshotDigest) }
    func validateStructural(scope: TrustedDayPreferenceScope) throws {
        let validSource = sourceID.map { validText($0, 128) } ?? true
        let validZone = timeZoneID.map { TimeZone(identifier: $0)?.identifier == $0 } ?? true
        guard accountID == scope.accountID, sourceID == scope.sourceID, timeZoneID == scope.timeZoneID, validSource, validZone, validText(sourceRevision, 256), validText(route, 256), Digest.isHex(snapshotDigest), observedAt.timeIntervalSince1970.isFinite else { throw TrustedDayPreferenceError.malformedAuthority }
    }
    func validateFresh(now: Date, scope: TrustedDayPreferenceScope) throws {
        try validateStructural(scope: scope)
        guard observedAt <= now, now.timeIntervalSince(observedAt) <= Limits.authorityTTL else { throw TrustedDayPreferenceError.malformedAuthority }
    }
}
struct TrustedDayPreferenceSafeEvidence: Equatable, Sendable, Codable { let observedAt: Date; let revisionDigest: String; let routeDigest: String; let snapshotDigest: String }
struct TrustedDayPreferenceValue: Equatable, Sendable, Codable { let key: TrustedDayPreferenceKey; let value: TrustedDayPreferencePayload; let scope: TrustedDayPreferenceScope; let evidence: TrustedDayPreferenceEvidence; let expiresAt: Date?
    func active(_ now: Date) -> Bool { expiresAt.map { now < $0 } ?? true }
    func validate(now: Date) throws { try validateFresh(now: now, allowExpired: false) }
    func validateFresh(now: Date, allowExpired: Bool) throws { try validateStructural(); try evidence.validateFresh(now: now, scope: scope); if let expiry = expiresAt, (!expiry.timeIntervalSince1970.isFinite || (!allowExpired && now >= expiry)) { throw TrustedDayPreferenceError.expired } }
    func validateStructural() throws { try scope.validate(); try evidence.validateStructural(scope: scope); guard key.accepts(value) else { throw TrustedDayPreferenceError.malformedValue }; if let expiry = expiresAt, !expiry.timeIntervalSince1970.isFinite { throw TrustedDayPreferenceError.expired }; if case let .minutes(value) = value, !(0...1_440).contains(value) { throw TrustedDayPreferenceError.malformedValue }; if case let .text(text) = value, !validText(text, 512) { throw TrustedDayPreferenceError.malformedValue }; if case let .window(window) = value, !window.start.timeIntervalSince1970.isFinite || !window.duration.isFinite || !(0 < window.duration && window.duration <= 86_400) { throw TrustedDayPreferenceError.malformedValue } }
}
struct TrustedDayPreferenceRequest: Sendable { let key: TrustedDayPreferenceKey; let accountID: String; let sourceID: String?; let viewID: String?; let itemID: String?; let tripID: String?; let date: Date?; let timeZoneID: String?; let sourceFact: TrustedDayPreferenceSourceFact?
    func validate() throws { try TrustedDayPreferenceScope(accountID: accountID, sourceID: sourceID, viewID: viewID, itemID: itemID, tripID: tripID, date: date, timeZoneID: timeZoneID).validate() }
}
struct TrustedDayPreferenceSourceFact: Sendable { fileprivate let key: TrustedDayPreferenceKey; fileprivate let value: TrustedDayPreferencePayload; fileprivate let scope: TrustedDayPreferenceScope; fileprivate let evidence: TrustedDayPreferenceEvidence; fileprivate let issuedAt: Date; fileprivate let expiresAt: Date; fileprivate let seal: String
    fileprivate var canonical: String { ["minder.td60.sourcefact.v2", key.rawValue, value.canonical, scope.identity, evidence.identity, "\(issuedAt.timeIntervalSince1970)", "\(expiresAt.timeIntervalSince1970)"].packed }
#if DEBUG
    static func fixture(key: TrustedDayPreferenceKey, value: TrustedDayPreferencePayload, scope: TrustedDayPreferenceScope, evidence: TrustedDayPreferenceEvidence, issuedAt: Date, expiresAt: Date, authorityKey: Data) -> Self { let fact = Self(key: key, value: value, scope: scope, evidence: evidence, issuedAt: issuedAt, expiresAt: expiresAt, seal: ""); return .init(key: key, value: value, scope: scope, evidence: evidence, issuedAt: issuedAt, expiresAt: expiresAt, seal: Digest.hmac(fact.canonical, key: authorityKey)) }
#endif
}
enum TrustedDayPreferenceInvalidation: Sendable, Codable, Equatable { case evidenceChanged(scope: TrustedDayPreferenceScope, prior: TrustedDayPreferenceEvidence, current: TrustedDayPreferenceEvidence), accountChanged(accountID: String), timeZoneChanged(accountID: String, timeZoneID: String), permissionRevoked(scope: TrustedDayPreferenceScope), retentionExpired(scope: TrustedDayPreferenceScope)
    fileprivate func matches(_ value: TrustedDayPreferenceValue) -> Bool { switch self { case let .evidenceChanged(scope, prior, _): scope.contains(value.scope) && value.evidence == prior; case let .accountChanged(account): value.scope.accountID == account; case let .timeZoneChanged(account, zone): value.scope.accountID == account && value.scope.timeZoneID == zone; case let .permissionRevoked(scope), let .retentionExpired(scope): scope.contains(value.scope) } }
    fileprivate func validate(now: Date) throws { switch self { case let .evidenceChanged(scope, prior, current): guard prior != current else { throw TrustedDayPreferenceError.malformedAuthority }; try scope.validate(); try prior.validateFresh(now: now, scope: scope); try current.validateFresh(now: now, scope: scope); case let .accountChanged(account): guard validText(account, 128) else { throw TrustedDayPreferenceError.malformedAuthority }; case let .timeZoneChanged(account, zone): guard validText(account, 128), TimeZone(identifier: zone)?.identifier == zone else { throw TrustedDayPreferenceError.malformedAuthority }; case let .permissionRevoked(scope), let .retentionExpired(scope): try scope.validate() } }
}
enum TrustedDayPreferenceValueKind: String, Sendable, Codable { case none, sourceFact, override, setting, acceptedSuggestion }
enum TrustedDayPreferenceCurrentness: Sendable, Equatable { case current, stored, unknown }
struct TrustedDayPreferenceResolution: Sendable { let value: TrustedDayPreferencePayload?; let kind: TrustedDayPreferenceValueKind; let why: String; let scope: TrustedDayPreferenceSafeScope; let evidence: TrustedDayPreferenceSafeEvidence?; let currentness: TrustedDayPreferenceCurrentness
    static func none(_ request: TrustedDayPreferenceRequest) -> Self { .init(value: nil, kind: .none, why: "No active reviewed preference", scope: TrustedDayPreferenceScope(accountID: request.accountID, sourceID: request.sourceID, viewID: request.viewID, itemID: request.itemID, tripID: request.tripID, date: request.date, timeZoneID: request.timeZoneID).redacted, evidence: nil, currentness: .unknown) }
}
struct TrustedDayPreferenceExport: Sendable, Codable { let effect: TrustedDayPreferenceValueKind; let key: TrustedDayPreferenceKey; let value: TrustedDayPreferencePayload; let safeScope: TrustedDayPreferenceSafeScope; let safeEvidence: TrustedDayPreferenceSafeEvidence; let expiresAt: Date?; let historyDigest: String
    fileprivate init(_ record: Record) { effect = record.status.kind; key = record.value.key; value = record.value.value; safeScope = record.value.scope.redacted; safeEvidence = record.value.evidence.redacted; expiresAt = record.value.expiresAt; historyDigest = record.digest }
}
enum TrustedDayPreferenceSafeHistoryEffect: String, Sendable, Codable { case set, override, suggested, accepted, edited, rejected, forgotten, replaced, reset, invalidated }
struct TrustedDayPreferenceSafeHistory: Sendable, Codable { let effect: TrustedDayPreferenceSafeHistoryEffect; let digest: String
    fileprivate init(effect: TrustedDayPreferenceSafeHistoryEffect, digest: String) { self.effect = effect; self.digest = digest }
    fileprivate init(_ audit: Audit) { effect = TrustedDayPreferenceSafeHistoryEffect(rawValue: audit.effect) ?? .invalidated; digest = audit.digest }
}
enum TrustedDayPreferenceError: Error, Equatable { case featureUnavailable, replayedOperation, replayedRestore, invalidTransition, unknownRecord, malformedValue, malformedAuthority, expired, editWouldBroadenAuthority, corruptPersistence }

struct TrustedDayPreferenceOperation: Sendable { enum Action: Sendable, Codable, Equatable { case set(TrustedDayPreferenceValue), override(TrustedDayPreferenceValue), suggest(TrustedDayPreferenceValue), edit(String, TrustedDayPreferenceValue), acceptSuggestion(String), rejectSuggestion(String), forget(String), reset(TrustedDayPreferenceScope), invalidate(TrustedDayPreferenceInvalidation)
    fileprivate func validate(_ now: Date) throws { switch self { case let .set(v), let .override(v), let .suggest(v), let .edit(_, v): try v.validate(now: now); case let .reset(s): try s.validate(); case let .invalidate(i): try i.validate(now: now); case let .acceptSuggestion(id), let .rejectSuggestion(id), let .forget(id): guard Digest.isHex(id) else { throw TrustedDayPreferenceError.malformedAuthority } } }
    fileprivate var identity: String { switch self { case let .set(v): ["set", v.identity].packed; case let .override(v): ["override", v.identity].packed; case let .suggest(v): ["suggest", v.identity].packed; case let .edit(id, v): ["edit", id, v.identity].packed; case let .acceptSuggestion(id): ["accept", id].packed; case let .rejectSuggestion(id): ["reject", id].packed; case let .forget(id): ["forget", id].packed; case let .reset(s): ["reset", s.identity].packed; case let .invalidate(i): ["invalidate", i.identity].packed } } }
    fileprivate let action: Action; fileprivate let digest: String; fileprivate let reviewDigest: String; fileprivate let journalInstanceID: String; fileprivate let generation: Int; fileprivate let issuedAt: Date; fileprivate let expiresAt: Date; fileprivate let seal: String
    fileprivate var canonical: String { ["minder.td60.operation.v3", digest, reviewDigest, journalInstanceID, "\(generation)", action.identity, "\(issuedAt.timeIntervalSince1970)", "\(expiresAt.timeIntervalSince1970)"].packed }
#if DEBUG
    static func fixture(_ action: Action, id: String, reviewID: String = "review", journalInstanceID: String, generation: Int, issuedAt: Date, expiresAt: Date, authorityKey: Data) -> Self { let digest = Digest.hash(id); let review = Digest.hash(reviewID); let operation = Self(action: action, digest: digest, reviewDigest: review, journalInstanceID: journalInstanceID, generation: generation, issuedAt: issuedAt, expiresAt: expiresAt, seal: ""); return .init(action: action, digest: digest, reviewDigest: review, journalInstanceID: journalInstanceID, generation: generation, issuedAt: issuedAt, expiresAt: expiresAt, seal: Digest.hmac(operation.canonical, key: authorityKey)) }
    /// Legacy fixture shape deliberately mints no usable authority. Tests that
    /// expect acceptance must issue through an opened memory instance.
    static func fixture(_ action: Action, id: String, reviewID: String = "review", issuedAt: Date, expiresAt: Date, authorityKey: Data) -> Self { fixture(action, id: id, reviewID: reviewID, journalInstanceID: "", generation: 0, issuedAt: issuedAt, expiresAt: expiresAt, authorityKey: authorityKey) }
#endif
}
private extension TrustedDayPreferenceOperation.Action { var kind: String { switch self { case .set: "set"; case .override: "override"; case .suggest: "suggest"; case .edit: "edit"; case .acceptSuggestion: "accept"; case .rejectSuggestion: "reject"; case .forget: "forget"; case .reset: "reset"; case .invalidate: "invalidate" } }; var effect: String { switch self { case .set: "set"; case .override: "override"; case .suggest: "suggested"; case .edit: "edited"; case .acceptSuggestion: "accepted"; case .rejectSuggestion: "rejected"; case .forget: "forgotten"; case .reset: "reset"; case .invalidate: "invalidated" } } }

private func stage(_ action: TrustedDayPreferenceOperation.Action, records: inout [Record], audit: inout [Audit], now: Date, reviewDigest: String, identity: String, retainsUntil: Date) throws {
    switch action {
    case let .set(value):
        let removed = records.filter { $0.status == .setting && $0.value.key == value.key && $0.value.scope == value.scope }
        audit.append(contentsOf: removed.map { .init(effect: "replaced", digest: $0.digest, operationDigest: identity, retainsUntil: retainsUntil) })
        records.removeAll { $0.status == .setting && $0.value.key == value.key && $0.value.scope == value.scope }
        records.append(.init(identity: identity, value: value, status: .setting, reviewDigest: reviewDigest, history: ["set"]))
    case let .override(value):
        guard value.scope.isExactOverrideScope else { throw TrustedDayPreferenceError.malformedAuthority }
        let removed = records.filter { $0.status == .override && $0.value.key == value.key && $0.value.scope == value.scope }
        audit.append(contentsOf: removed.map { .init(effect: "replaced", digest: $0.digest, operationDigest: identity, retainsUntil: retainsUntil) })
        records.removeAll { $0.status == .override && $0.value.key == value.key && $0.value.scope == value.scope }
        records.append(.init(identity: identity, value: value, status: .override, reviewDigest: reviewDigest, history: ["override"]))
    case let .suggest(value): records.append(.init(identity: identity, value: value, status: .suggested, reviewDigest: reviewDigest, history: ["suggested"]))
    case let .acceptSuggestion(id):
        guard let index = records.firstIndex(where: { $0.identity == id && $0.status == .suggested }) else { throw TrustedDayPreferenceError.invalidTransition }
        let candidate = records[index]; guard !records.contains(where: { $0.status == .accepted && $0.value.key == candidate.value.key && $0.value.scope == candidate.value.scope }) else { throw TrustedDayPreferenceError.invalidTransition }
        records[index].status = .accepted; records[index].history.append("accepted")
    case let .rejectSuggestion(id):
        guard let record = records.first(where: { $0.identity == id && $0.status == .suggested }) else { throw TrustedDayPreferenceError.invalidTransition }
        audit.append(.init(effect: "rejected", digest: record.digest, operationDigest: identity, retainsUntil: retainsUntil)); records.removeAll { $0.identity == id }
    case let .forget(id):
        guard let record = records.first(where: { $0.identity == id }) else { throw TrustedDayPreferenceError.unknownRecord }
        audit.append(.init(effect: "forgotten", digest: record.digest, operationDigest: identity, retainsUntil: retainsUntil)); records.removeAll { $0.identity == id }
    case let .edit(id, value):
        guard let index = records.firstIndex(where: { $0.identity == id }) else { throw TrustedDayPreferenceError.unknownRecord }
        guard records[index].status != .suggested, records[index].value.key == value.key, records[index].value.scope == value.scope, records[index].value.evidence == value.evidence, records[index].reviewDigest == reviewDigest else { throw TrustedDayPreferenceError.editWouldBroadenAuthority }
        records[index].value = value; records[index].history.append("edited")
        // History is explanatory state, not an unbounded operation log. Preserve
        // the required origin and current edited state without ever bricking a
        // long-lived setting or accepted suggestion.
        if records[index].history.count > 3 { records[index].history = records[index].status == .accepted ? ["suggested", "accepted", "edited"] : [records[index].history[0], "edited"] }
    case let .reset(scope):
        let removed = records.filter { scope.contains($0.value.scope) }; audit.append(contentsOf: removed.map { .init(effect: "reset", digest: $0.digest, operationDigest: identity, retainsUntil: retainsUntil) }); records.removeAll { scope.contains($0.value.scope) }
    case let .invalidate(invalidation):
        let removed = records.filter { invalidation.matches($0.value) }; audit.append(contentsOf: removed.map { .init(effect: "invalidated", digest: $0.digest, operationDigest: identity, retainsUntil: retainsUntil) }); records.removeAll { invalidation.matches($0.value) }
    }
    if audit.count > Limits.audit {
        let current = audit.filter { $0.operationDigest == identity }
        let prior = audit.filter { $0.operationDigest != identity }.sorted { $0.identity < $1.identity }
        audit = current + Array(prior.prefix(max(0, Limits.audit - current.count)))
    }
    guard records.count <= Limits.records, audit.count <= Limits.audit, records.allSatisfy({ $0.history.count <= Limits.history }) else { throw TrustedDayPreferenceError.malformedValue }
}

private final class AuthorityRegistry: @unchecked Sendable {
    static let unavailable = AuthorityRegistry()
    private static let processLock = NSLock()
#if DEBUG
    private static var failedWrites = Set<String>()
#endif
    private let journalURL: URL?
    private let key: SymmetricKey?
    private let fixtureClock: Date?
    private init() { journalURL = nil; key = nil; fixtureClock = nil }
    private init(journalURL: URL, key: SymmetricKey, clock: Date) { self.journalURL = journalURL; self.key = key; fixtureClock = clock }

#if DEBUG
    static func failNextFixtureWrite(_ journalURL: URL) { processLock.lock(); defer { processLock.unlock() }; failedWrites.insert(journalURL.path) }
    static func createFixture(_ journalURL: URL, key data: Data, clock: Date) -> AuthorityRegistry? {
        guard data.count == 32, clock.timeIntervalSince1970.isFinite, FileManager.default.fileExists(atPath: journalURL.deletingLastPathComponent().path) else { return nil }
        let registry = AuthorityRegistry(journalURL: journalURL, key: SymmetricKey(data: data), clock: clock)
        return (try? registry.withFileLock { guard !FileManager.default.fileExists(atPath: journalURL.path), registry.writeJournal(Journal()) else { return false }; return true }) == true ? registry : nil
    }
    static func openFixture(_ journalURL: URL, key data: Data, clock: Date) -> AuthorityRegistry? {
        guard data.count == 32, clock.timeIntervalSince1970.isFinite, FileManager.default.fileExists(atPath: journalURL.path) else { return nil }
        let registry = AuthorityRegistry(journalURL: journalURL, key: SymmetricKey(data: data), clock: clock)
        return (try? registry.withFileLock { registry.readJournal() != nil }) == true ? registry : nil
    }
    func fixtureOperation(_ action: TrustedDayPreferenceOperation.Action, id: String, reviewID: String, issuedAt: Date, expiresAt: Date, authorityKey: Data) throws -> TrustedDayPreferenceOperation {
        var issued: TrustedDayPreferenceOperation?
        try mutate { journal in
            try journal.compact(now: fixtureClock ?? issuedAt)
            if journal.operationReceipts.count >= Limits.operations { journal.checkpointGeneration() }
            issued = .fixture(action, id: id, reviewID: reviewID, journalInstanceID: journal.instanceID, generation: journal.generation, issuedAt: issuedAt, expiresAt: expiresAt, authorityKey: authorityKey)
        }
        guard let issued else { throw TrustedDayPreferenceError.corruptPersistence }; return issued
    }
    func debugSeedFixtureRecordCapacity(_ value: TrustedDayPreferenceValue, now: Date) throws {
        try mutate { journal in
            try self.requireEmptyFixtureJournal(journal)
            for index in 0..<Limits.records {
                try self.appendFixtureSeed(.suggest(value), id: "minder.td60.fixture.record-capacity.\(index)", to: &journal, now: now)
            }
        }
    }
    func debugSeedFixtureOperationReceiptCapacity(_ scope: TrustedDayPreferenceScope, now: Date) throws {
        try mutate { journal in
            try self.requireEmptyFixtureJournal(journal)
            for index in 0..<Limits.operations {
                try self.appendFixtureSeed(.reset(scope), id: "minder.td60.fixture.operation-capacity.\(index)", to: &journal, now: now)
            }
        }
    }
    func debugCheckpointGeneration() throws { try mutate { $0.checkpointGeneration() } }
    func debugFillRetiredOperationCapacity() throws {
        try mutate { journal in
            guard journal.retiredOperationLineages.isEmpty else { throw TrustedDayPreferenceError.corruptPersistence }
            for index in 0..<Limits.retiredOperations {
                journal.retiredOperationLineages[Digest.hash("minder.td60.debug.retired.\(index)")] = Digest.hash("minder.td60.debug.lineage.\(index)")
            }
        }
    }
#endif

    func read<T>(_ body: (Journal) throws -> T) throws -> T { try withFileLock { guard let journal = readJournal() else { throw TrustedDayPreferenceError.corruptPersistence }; return try body(journal) } }
    func history() throws -> [TrustedDayPreferenceSafeHistory] {
        try read { journal in
            var result = [TrustedDayPreferenceSafeHistory]()
            for record in journal.records {
                for rawEffect in record.history {
                    if let effect = TrustedDayPreferenceSafeHistoryEffect(rawValue: rawEffect) { result.append(TrustedDayPreferenceSafeHistory(effect: effect, digest: record.digest)) }
                }
            }
            for audit in journal.audit {
                result.append(TrustedDayPreferenceSafeHistory(audit))
            }
            return result
        }
    }
    func policyNow(checking callerNow: Date) throws -> Date {
        guard callerNow.timeIntervalSince1970.isFinite, let fixtureClock else { throw TrustedDayPreferenceError.featureUnavailable }
        guard abs(callerNow.timeIntervalSince(fixtureClock)) <= Limits.clockSkew else { throw TrustedDayPreferenceError.malformedAuthority }
        return fixtureClock
    }
    func apply(_ operation: TrustedDayPreferenceOperation, callerNow: Date) throws {
        let now = try policyNow(checking: callerNow)
        try mutate { journal in
            try journal.compact(now: now)
            guard journal.operationReceipts.count < Limits.operations else { throw TrustedDayPreferenceError.malformedAuthority }
            try validate(operation, journal: journal, now: now)
            guard journal.operationReceipts[operation.digest] == nil, journal.retiredOperationLineages[operation.digest] == nil else { throw TrustedDayPreferenceError.replayedOperation }
            let beforeRecords = journal.recordFingerprints
            let beforeAudit = journal.auditFingerprints
            let recordsBefore = journal.records
            let auditBefore = journal.audit
            var records = journal.records; var audit = journal.audit
            try stage(operation.action, records: &records, audit: &audit, now: now, reviewDigest: operation.reviewDigest, identity: operation.digest, retainsUntil: now.addingTimeInterval(Limits.auditRetention))
            journal.records = records.sorted { $0.identity < $1.identity }
            journal.audit = audit.sorted { $0.identity < $1.identity }
            let result = Digest.hash([journal.recordFingerprints.packed, journal.auditFingerprints.packed].packed)
            let typed = try TypedReceipt(sequence: journal.nextReceiptSequence, operation: operation, appliedAt: now, retainsUntil: now.addingTimeInterval(Limits.auditRetention), beforeRecordState: recordsBefore, beforeAuditState: auditBefore, afterRecordState: journal.records, afterAuditState: journal.audit, beforeRecords: beforeRecords, beforeAudit: beforeAudit, afterRecords: journal.recordFingerprints, afterAudit: journal.auditFingerprints, resultDigest: result, registry: self)
            // The generic replay receipt is also bound to the independently signed
            // transition receipt.  A valid operation seal can never be paired with
            // a transition from another record or review.
            let lineage = typed.identity
            journal.operationLineages[operation.digest] = lineage
            journal.operationReceipts[operation.digest] = try receipt("operation", operation.digest, lineage: lineage)
            journal.operationExpiry[operation.digest] = operation.expiresAt
            journal.typedReceipts[operation.digest] = typed
            journal.nextReceiptSequence += 1
            journal.version += 1
        }
    }
    func matches(_ fact: TrustedDayPreferenceSourceFact, request: TrustedDayPreferenceRequest, callerNow: Date) throws -> Bool {
        let now = try policyNow(checking: callerNow)
        guard fact.key == request.key, fact.key.accepts(fact.value), fact.issuedAt.timeIntervalSince1970.isFinite, fact.expiresAt.timeIntervalSince1970.isFinite, fact.issuedAt <= now, now < fact.expiresAt, fact.expiresAt.timeIntervalSince(fact.issuedAt) <= Limits.authorityTTL, fact.scope.exact(request) else { return false }
        guard fact.scope.sourceID != nil, fact.scope.timeZoneID != nil, fact.evidence.sourceID != nil, fact.evidence.timeZoneID != nil, verifies(fact.seal, fact.canonical) else { throw TrustedDayPreferenceError.malformedAuthority }
        try TrustedDayPreferenceValue(key: fact.key, value: fact.value, scope: fact.scope, evidence: fact.evidence, expiresAt: fact.expiresAt).validate(now: now)
        return true
    }
    func verifyExactSnapshot(_ persistence: Persistence, callerNow: Date) throws {
        _ = try policyNow(checking: callerNow)
        guard persistence.valid(using: self) else { throw TrustedDayPreferenceError.corruptPersistence }
        try mutate { journal in
            let digest = persistence.stateDigest
            guard journal.lastRestoreDigest != digest else { throw TrustedDayPreferenceError.replayedRestore }
            guard persistence.matches(journal), persistence.journalInstanceID == journal.instanceID else { throw TrustedDayPreferenceError.corruptPersistence }
            // Exact-state restore is single-use.  Version changes on every restore,
            // so an old export can never be revived after this marker is replaced.
            journal.lastRestoreDigest = digest
            journal.lastRestoreReceipt = try receipt("restore", digest)
            journal.version += 1
        }
    }
    func seal(_ value: String) -> String? { key.map { HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: $0).map { String(format: "%02x", $0) }.joined() } }
    func verifies(_ seal: String, _ value: String) -> Bool { guard let expected = self.seal(value), Digest.isHex(seal) else { return false }; return expected == seal }
    fileprivate func receipt(_ kind: String, _ digest: String, lineage: String = "") throws -> String { guard let sealed = seal(["minder.td60.receipt.v2", kind, digest, lineage].packed) else { throw TrustedDayPreferenceError.featureUnavailable }; return sealed }
    private func validate(_ operation: TrustedDayPreferenceOperation, journal: Journal, now: Date) throws {
        try operation.action.validate(now)
        guard operation.journalInstanceID == journal.instanceID, operation.generation == journal.generation, Digest.isHex(operation.digest), Digest.isHex(operation.reviewDigest), operation.issuedAt.timeIntervalSince1970.isFinite, operation.expiresAt.timeIntervalSince1970.isFinite, operation.issuedAt <= now, now < operation.expiresAt, operation.expiresAt.timeIntervalSince(operation.issuedAt) <= Limits.authorityTTL, verifies(operation.seal, operation.canonical) else { throw TrustedDayPreferenceError.malformedAuthority }
    }
    #if DEBUG
    private func requireEmptyFixtureJournal(_ journal: Journal) throws {
        guard journal.records.isEmpty, journal.audit.isEmpty, journal.operationReceipts.isEmpty,
              journal.operationLineages.isEmpty, journal.operationExpiry.isEmpty,
              journal.typedReceipts.isEmpty, journal.retiredOperationLineages.isEmpty,
              journal.baseStateDigest == nil, journal.lastRestoreDigest == nil,
              journal.lastRestoreReceipt == nil, journal.generation == 1,
              journal.version == 1, journal.nextReceiptSequence == 1 else {
            throw TrustedDayPreferenceError.corruptPersistence
        }
    }
    private func appendFixtureSeed(_ action: TrustedDayPreferenceOperation.Action, id: String, to journal: inout Journal, now: Date) throws {
        guard journal.operationReceipts.count < Limits.operations else { throw TrustedDayPreferenceError.malformedAuthority }
        let issuedAt = now.addingTimeInterval(-1)
        let expiresAt = now.addingTimeInterval(120)
        let digest = Digest.hash(id)
        let reviewDigest = Digest.hash("minder.td60.fixture.seed.review")
        let unsigned = TrustedDayPreferenceOperation(action: action, digest: digest, reviewDigest: reviewDigest, journalInstanceID: journal.instanceID, generation: journal.generation, issuedAt: issuedAt, expiresAt: expiresAt, seal: "")
        guard let seal = self.seal(unsigned.canonical) else { throw TrustedDayPreferenceError.featureUnavailable }
        let operation = TrustedDayPreferenceOperation(action: action, digest: digest, reviewDigest: reviewDigest, journalInstanceID: journal.instanceID, generation: journal.generation, issuedAt: issuedAt, expiresAt: expiresAt, seal: seal)
        try validate(operation, journal: journal, now: now)
        let beforeRecords = journal.recordFingerprints
        let beforeAudit = journal.auditFingerprints
        let recordsBefore = journal.records
        let auditBefore = journal.audit
        var records = journal.records
        var audit = journal.audit
        try stage(operation.action, records: &records, audit: &audit, now: now, reviewDigest: operation.reviewDigest, identity: operation.digest, retainsUntil: now.addingTimeInterval(Limits.auditRetention))
        journal.records = records.sorted { $0.identity < $1.identity }
        journal.audit = audit.sorted { $0.identity < $1.identity }
        let result = Digest.hash([journal.recordFingerprints.packed, journal.auditFingerprints.packed].packed)
        let typed = try TypedReceipt(sequence: journal.nextReceiptSequence, operation: operation, appliedAt: now, retainsUntil: now.addingTimeInterval(Limits.auditRetention), beforeRecordState: recordsBefore, beforeAuditState: auditBefore, afterRecordState: journal.records, afterAuditState: journal.audit, beforeRecords: beforeRecords, beforeAudit: beforeAudit, afterRecords: journal.recordFingerprints, afterAudit: journal.auditFingerprints, resultDigest: result, registry: self)
        journal.operationLineages[operation.digest] = typed.identity
        journal.operationReceipts[operation.digest] = try receipt("operation", operation.digest, lineage: typed.identity)
        journal.operationExpiry[operation.digest] = operation.expiresAt
        journal.typedReceipts[operation.digest] = typed
        journal.nextReceiptSequence += 1
        journal.version += 1
    }
    #endif
    private func mutate(_ body: (inout Journal) throws -> Void) throws {
        try withFileLock {
            guard var journal = readJournal() else { throw TrustedDayPreferenceError.corruptPersistence }
            try body(&journal)
            // Mutations invalidate the journal's previous HMAC. Validate the exact
            // prospective state only after resealing it, then persist that state.
            guard let sealed = journal.sealed(using: self), sealed.valid(using: self) else { throw TrustedDayPreferenceError.corruptPersistence }
            journal = sealed
            guard writeJournal(journal) else { throw TrustedDayPreferenceError.corruptPersistence }
        }
    }
    private func withFileLock<T>(_ body: () throws -> T) throws -> T {
        Self.processLock.lock(); defer { Self.processLock.unlock() }
        guard let journalURL else { throw TrustedDayPreferenceError.featureUnavailable }
#if canImport(Darwin)
        let descriptor = open(journalURL.appendingPathExtension("lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0, flock(descriptor, LOCK_EX) == 0 else { if descriptor >= 0 { close(descriptor) }; throw TrustedDayPreferenceError.corruptPersistence }
        defer { _ = flock(descriptor, LOCK_UN); close(descriptor) }
#endif
        return try body()
    }
    private func readJournal() -> Journal? { guard let journalURL, let data = try? Data(contentsOf: journalURL), let journal = try? JSONDecoder().decode(Journal.self, from: data), journal.valid(using: self) else { return nil }; return journal }
    private func writeJournal(_ journal: Journal) -> Bool {
        guard let journalURL, let sealed = journal.sealed(using: self), let data = try? JSONEncoder().encode(sealed) else { return false }
#if DEBUG
        if Self.failedWrites.remove(journalURL.path) != nil { return false }
#endif
        do { try data.write(to: journalURL, options: .atomic); return true } catch { return false }
    }
#if DEBUG
    fileprivate func debugSignedCurrentStateSubstitution() throws -> Data {
        try read { journal in
            guard var replacement = journal.records.first else { throw TrustedDayPreferenceError.corruptPersistence }
            replacement.value = TrustedDayPreferenceValue(key: replacement.value.key, value: replacement.value.value, scope: replacement.value.scope, evidence: replacement.value.evidence, expiresAt: replacement.value.expiresAt)
            // A new identity is deliberately impossible: this is a signed snapshot whose
            // receipt still names the old exact record state.
            var altered = journal
            altered.records[0] = Record(identity: replacement.identity, value: replacement.value, status: replacement.status, reviewDigest: Digest.hash("substituted-review"), history: replacement.history)
            return try JSONEncoder().encode(Persistence(journal: altered, registry: self))
        }
    }
    fileprivate func debugSignedGenerationCheckpointSubstitution() throws -> Data {
        try read { journal in
            var altered = journal
            altered.generation += 1
            return try JSONEncoder().encode(Persistence(journal: altered, registry: self))
        }
    }
    fileprivate func debugSignedRetiredLineageSubstitution() throws -> Data {
        try read { journal in
            guard let identity = journal.retiredOperationLineages.keys.sorted().first else { throw TrustedDayPreferenceError.corruptPersistence }
            var altered = journal
            altered.retiredOperationLineages[identity] = Digest.hash("minder.td60.debug.substituted.retired.lineage")
            return try JSONEncoder().encode(Persistence(journal: altered, registry: self))
        }
    }
#endif
}

private enum Limits {
    static let records = 128
    static let audit = 256
    static let operations = 512
    /// Retired IDs are an exact same-generation denial set. Once this sealed
    /// bound is full, expiring another operation fails closed rather than
    /// forgetting an old lineage and allowing it to be reissued.
    static let retiredOperations = 4_096
    static let history = 8
    static let authorityTTL: TimeInterval = 300
    static let auditRetention: TimeInterval = 30 * 86_400
    static let clockSkew: TimeInterval = 300
}
private struct TypedReceipt: Codable, Equatable, Sendable {
    let sequence: Int; let generation: Int; let operationDigest: String; let reviewDigest: String; let kind: String; let action: String; let typedAction: TrustedDayPreferenceOperation.Action; let appliedAt: Date; let retainsUntil: Date; let effect: String; let beforeRecordState: [Record]; let beforeAuditState: [Audit]; let afterRecordState: [Record]; let afterAuditState: [Audit]; let beforeRecords: [String]; let beforeAudit: [String]; let afterRecords: [String]; let afterAudit: [String]; let resultDigest: String; let expiresAt: Date; let seal: String
    init(sequence: Int, operation: TrustedDayPreferenceOperation, appliedAt: Date, retainsUntil: Date, beforeRecordState: [Record], beforeAuditState: [Audit], afterRecordState: [Record], afterAuditState: [Audit], beforeRecords: [String], beforeAudit: [String], afterRecords: [String], afterAudit: [String], resultDigest: String, registry: AuthorityRegistry) throws {
        self.sequence = sequence; generation = operation.generation; operationDigest = operation.digest; reviewDigest = operation.reviewDigest; kind = operation.action.kind; action = operation.action.identity; typedAction = operation.action; self.appliedAt = appliedAt; self.retainsUntil = retainsUntil; effect = operation.action.effect; self.beforeRecordState = beforeRecordState; self.beforeAuditState = beforeAuditState; self.afterRecordState = afterRecordState; self.afterAuditState = afterAuditState; self.beforeRecords = beforeRecords; self.beforeAudit = beforeAudit; self.afterRecords = afterRecords; self.afterAudit = afterAudit; self.resultDigest = resultDigest; expiresAt = operation.expiresAt
        let material = Self.canonical(sequence: sequence, generation: operation.generation, operationDigest: operation.digest, reviewDigest: operation.reviewDigest, kind: operation.action.kind, action: operation.action.identity, typedAction: operation.action, appliedAt: appliedAt, retainsUntil: retainsUntil, effect: operation.action.effect, beforeRecordState: beforeRecordState, beforeAuditState: beforeAuditState, afterRecordState: afterRecordState, afterAuditState: afterAuditState, beforeRecords: beforeRecords, beforeAudit: beforeAudit, afterRecords: afterRecords, afterAudit: afterAudit, resultDigest: resultDigest, expiresAt: operation.expiresAt)
        guard let seal = registry.seal(material) else { throw TrustedDayPreferenceError.featureUnavailable }; self.seal = seal
    }
    var identity: String { Digest.hash(canonical) }
    var canonical: String { Self.canonical(sequence: sequence, generation: generation, operationDigest: operationDigest, reviewDigest: reviewDigest, kind: kind, action: action, typedAction: typedAction, appliedAt: appliedAt, retainsUntil: retainsUntil, effect: effect, beforeRecordState: beforeRecordState, beforeAuditState: beforeAuditState, afterRecordState: afterRecordState, afterAuditState: afterAuditState, beforeRecords: beforeRecords, beforeAudit: beforeAudit, afterRecords: afterRecords, afterAudit: afterAudit, resultDigest: resultDigest, expiresAt: expiresAt) }
    private static func canonical(sequence: Int, generation: Int, operationDigest: String, reviewDigest: String, kind: String, action: String, typedAction: TrustedDayPreferenceOperation.Action, appliedAt: Date, retainsUntil: Date, effect: String, beforeRecordState: [Record], beforeAuditState: [Audit], afterRecordState: [Record], afterAuditState: [Audit], beforeRecords: [String], beforeAudit: [String], afterRecords: [String], afterAudit: [String], resultDigest: String, expiresAt: Date) -> String { ["minder.td60.typed-receipt.v5", "\(sequence)", "\(generation)", operationDigest, reviewDigest, kind, action, typedAction.identity, "\(appliedAt.timeIntervalSince1970)", "\(retainsUntil.timeIntervalSince1970)", effect, beforeRecordState.map(\.digest).sorted().packed, beforeAuditState.map(\.identity).sorted().packed, afterRecordState.map(\.digest).sorted().packed, afterAuditState.map(\.identity).sorted().packed, beforeRecords.packed, beforeAudit.packed, afterRecords.packed, afterAudit.packed, resultDigest, "\(expiresAt.timeIntervalSince1970)"].packed }
    func valid(using registry: AuthorityRegistry) -> Bool {
        let expected = ["set": "set", "override": "override", "suggest": "suggested", "edit": "edited", "accept": "accepted", "reject": "rejected", "forget": "forgotten", "reset": "reset", "invalidate": "invalidated"]
        let different = beforeRecords != afterRecords || beforeAudit != afterAudit
        let mayBeNoop = kind == "reset" || kind == "invalidate"
        return sequence > 0 && generation > 0 && Digest.isHex(operationDigest) && Digest.isHex(reviewDigest) && kind == typedAction.kind && action == typedAction.identity && expected[kind] == effect && appliedAt.timeIntervalSince1970.isFinite && retainsUntil.timeIntervalSince1970.isFinite && beforeRecordState.map(\.receiptFingerprint).sorted() == beforeRecords && beforeAuditState.map(\.receiptFingerprint).sorted() == beforeAudit && afterRecordState.map(\.receiptFingerprint).sorted() == afterRecords && afterAuditState.map(\.receiptFingerprint).sorted() == afterAudit && beforeRecordState.allSatisfy(\.valid) && afterRecordState.allSatisfy(\.valid) && beforeAuditState.allSatisfy(\.valid) && afterAuditState.allSatisfy(\.valid) && semanticTransitionValid() && (different || mayBeNoop) && Digest.isHex(resultDigest) && expiresAt.timeIntervalSince1970.isFinite && resultDigest == Digest.hash([afterRecords.packed, afterAudit.packed].packed) && registry.verifies(seal, canonical)
    }
    private func semanticTransitionValid() -> Bool {
        let before = Dictionary(uniqueKeysWithValues: beforeRecordState.map { ($0.identity, $0) }); let after = Dictionary(uniqueKeysWithValues: afterRecordState.map { ($0.identity, $0) })
        let removed = Set(before.keys).subtracting(after.keys); let added = Set(after.keys).subtracting(before.keys); let changed = Set(before.keys).intersection(after.keys).filter { before[$0] != after[$0] }
        let newAudit = Set(afterAuditState.map(\.identity)).subtracting(beforeAuditState.map(\.identity))
        let auditMatches = afterAuditState.filter { newAudit.contains($0.identity) }.allSatisfy { $0.operationDigest == operationDigest }
        guard auditMatches else { return false }
        var replayRecords = beforeRecordState; var replayAudit = beforeAuditState
        guard (try? stage(typedAction, records: &replayRecords, audit: &replayAudit, now: appliedAt, reviewDigest: reviewDigest, identity: operationDigest, retainsUntil: retainsUntil)) != nil, replayRecords.sorted(by: { $0.identity < $1.identity }) == afterRecordState, replayAudit.sorted(by: { $0.identity < $1.identity }) == afterAuditState else { return false }
        switch kind {
        case "set", "override", "suggest": return added == [operationDigest] && changed.isEmpty && (kind != "suggest" || after[operationDigest]?.status == .suggested)
        case "accept": return added.isEmpty && removed.isEmpty && changed.count == 1 && changed.allSatisfy { before[$0]?.status == .suggested && after[$0]?.status == .accepted }
        case "edit": return added.isEmpty && removed.isEmpty && changed.count == 1 && changed.allSatisfy { before[$0]?.value != after[$0]?.value && after[$0]?.history.last == "edited" }
        case "reject", "forget": return added.isEmpty && changed.isEmpty && removed.count == 1 && newAudit.count == 1
        case "reset", "invalidate": return added.isEmpty && changed.isEmpty && removed.count == newAudit.count
        default: return false
        }
    }
}
private struct Journal: Codable {
    var instanceID = Digest.hash(UUID().uuidString)
    var generation = 1
    var baseStateDigest: String? = nil
    var summarizedAuditLossCount = 0
    var version = 1
    var records = [Record]()
    var audit = [Audit]()
    var operationReceipts = [String: String]()
    var operationLineages = [String: String]()
    var operationExpiry = [String: Date]()
    var typedReceipts = [String: TypedReceipt]()
    /// Exact retired operation lineages prevent a newly signed capability from
    /// reusing an expired, compacted operation ID in this generation.
    var retiredOperationLineages = [String: String]()
    var lastRestoreDigest: String? = nil
    var lastRestoreReceipt: String? = nil
    var nextReceiptSequence = 1
    var seal = ""
    var stateDigest: String { Digest.hash(stateCanonical()) }
    var recordFingerprints: [String] { records.map(\.receiptFingerprint).sorted() }
    var auditFingerprints: [String] { audit.map(\.receiptFingerprint).sorted() }
    func stateCanonical() -> String { ["generation", "\(generation)", "records", records.map(\.digest).sorted().packed, "audit", audit.map(\.identity).sorted().packed, "operations", operationReceipts.keys.sorted().packed, "operationExpiry", operationExpiry.sortedDatePairs.packed, "typedReceipts", typedReceipts.keys.sorted().compactMap { typedReceipts[$0]?.identity }.packed, "operationLineages", operationLineages.sortedPairs.packed, "retiredOperationLineages", retiredOperationLineages.sortedPairs.packed, "operationReceipts", operationReceipts.sortedPairs.packed, "base", baseStateDigest ?? "", "auditLoss", "\(summarizedAuditLossCount)", "lastRestoreDigest", lastRestoreDigest ?? "", "lastRestoreReceipt", lastRestoreReceipt ?? "", "nextReceiptSequence", "\(nextReceiptSequence)"].packed }
    func canonical() -> String { ["minder.td60.journal.v9", "instance", instanceID, "version", "\(version)", "state", stateCanonical()].packed }
    func sealed(using registry: AuthorityRegistry) -> Journal? { guard let seal = registry.seal(canonical()) else { return nil }; var copy = self; copy.seal = seal; return copy }
    mutating func compact(now: Date) throws {
        audit.removeAll { $0.retainsUntil <= now }
        // Keep every receipt that can reconstruct the current state or the retained
        // audit.  Authority expiry ends replay authority; it does not erase history.
        let protectedAudit = Set(audit.map(\.operationDigest))
        let currentRecords = recordFingerprints; let currentAudit = auditFingerprints
        let currentWitness = typedReceipts.values.filter { $0.afterRecords == currentRecords && $0.afterAudit == currentAudit }.max { $0.sequence < $1.sequence }
        let protected = Set(currentWitness.map { [$0.operationDigest] } ?? []).union(protectedAudit)
        let expired = operationReceipts.keys.filter { !protected.contains($0) && (operationExpiry[$0] ?? .distantFuture) <= now }
        guard retiredOperationLineages.count + expired.count <= Limits.retiredOperations else { throw TrustedDayPreferenceError.malformedAuthority }
        for identity in expired {
            guard let lineage = operationLineages[identity], retiredOperationLineages[identity] == nil else { throw TrustedDayPreferenceError.corruptPersistence }
            retiredOperationLineages[identity] = lineage
            operationReceipts.removeValue(forKey: identity); operationLineages.removeValue(forKey: identity); operationExpiry.removeValue(forKey: identity); typedReceipts.removeValue(forKey: identity)
        }
    }
    mutating func checkpointGeneration() {
        summarizedAuditLossCount += audit.count
        audit.removeAll(); operationReceipts.removeAll(); operationLineages.removeAll(); operationExpiry.removeAll(); typedReceipts.removeAll(); retiredOperationLineages.removeAll()
        generation += 1
        baseStateDigest = checkpointDigest
        nextReceiptSequence = 1; version += 1
    }
    var checkpointDigest: String { Digest.hash(["minder.td60.generation-checkpoint.v1", "\(generation)", recordFingerprints.packed, auditFingerprints.packed].packed) }
    func valid(using registry: AuthorityRegistry) -> Bool {
        let ids = records.map(\.identity); let slots = records.filter { $0.status == .setting || $0.status == .override || $0.status == .accepted }.map(\.semanticSlot); let auditIDs = audit.map(\.identity)
        let receipts = typedReceipts.values.sorted { $0.sequence < $1.sequence }
        let baseWitness = baseStateDigest == checkpointDigest
        let currentStateIsWitnessed = baseWitness || (records.isEmpty && audit.isEmpty ? true : receipts.last.map { $0.afterRecords == recordFingerprints && $0.afterAudit == auditFingerprints } == true)
        guard Digest.isHex(instanceID), generation > 0, version > 0, nextReceiptSequence > 0, records.count <= Limits.records, audit.count <= Limits.audit, operationReceipts.count <= Limits.operations, retiredOperationLineages.count <= Limits.retiredOperations, operationLineages.count == operationReceipts.count, operationExpiry.count == operationReceipts.count, typedReceipts.count == operationReceipts.count, Set(operationReceipts.keys).isDisjoint(with: Set(retiredOperationLineages.keys)), retiredOperationLineages.allSatisfy({ Digest.isHex($0.key) && Digest.isHex($0.value) }), (lastRestoreDigest == nil) == (lastRestoreReceipt == nil), lastRestoreDigest.map(Digest.isHex) ?? true, lastRestoreDigest.map({ registry.verifies(lastRestoreReceipt ?? "", ["minder.td60.receipt.v2", "restore", $0, ""].packed) }) ?? true, Set(ids).count == ids.count, Set(slots).count == slots.count, Set(auditIDs).count == auditIDs.count, records.allSatisfy(\.valid), audit.allSatisfy({ operationReceipts[$0.operationDigest] != nil }), typedReceipts.allSatisfy({ $0.key == $0.value.operationDigest && $0.value.generation == generation && $0.value.valid(using: registry) && operationLineages[$0.key] == $0.value.identity }), Set(receipts.map(\.sequence)).count == receipts.count, receipts.allSatisfy({ $0.sequence < nextReceiptSequence }), currentStateIsWitnessed, operationReceipts.allSatisfy({ Digest.isHex($0.key) && Digest.isHex(operationLineages[$0.key] ?? "") && operationExpiry[$0.key]?.timeIntervalSince1970.isFinite == true && typedReceipts[$0.key]?.reviewDigest != nil && registry.verifies($0.value, ["minder.td60.receipt.v2", "operation", $0.key, operationLineages[$0.key] ?? ""].packed) }), registry.verifies(seal, canonical()) else { return false }
        // A retained current-state witness reconstructs every active record,
        // including records whose individual replay receipt was compacted into
        // the sealed retired-lineage denial set. Requiring each record identity
        // to remain an active receipt would make valid compaction unreadable.
        return Set(operationLineages.keys) == Set(operationReceipts.keys) && Set(operationExpiry.keys) == Set(operationReceipts.keys) && Set(typedReceipts.keys) == Set(operationReceipts.keys)
    }
}
private struct Persistence: Codable {
    let schema: Int; let journalInstanceID: String; let generation: Int; let baseStateDigest: String?; let summarizedAuditLossCount: Int; let stateVersion: Int; let stateDigest: String; let records: [Record]; let audit: [Audit]; let operationReceipts: [String: String]; let operationLineages: [String: String]; let operationExpiry: [String: Date]; let typedReceipts: [String: TypedReceipt]; let retiredOperationLineages: [String: String]; let lastRestoreDigest: String?; let lastRestoreReceipt: String?; let nextReceiptSequence: Int; let seal: String
    init(journal: Journal, registry: AuthorityRegistry) throws { schema = 12; journalInstanceID = journal.instanceID; generation = journal.generation; baseStateDigest = journal.baseStateDigest; summarizedAuditLossCount = journal.summarizedAuditLossCount; stateVersion = journal.version; stateDigest = journal.stateDigest; records = journal.records; audit = journal.audit; operationReceipts = journal.operationReceipts; operationLineages = journal.operationLineages; operationExpiry = journal.operationExpiry; typedReceipts = journal.typedReceipts; retiredOperationLineages = journal.retiredOperationLineages; lastRestoreDigest = journal.lastRestoreDigest; lastRestoreReceipt = journal.lastRestoreReceipt; nextReceiptSequence = journal.nextReceiptSequence; let canonical = Self.canonical(instance: journalInstanceID, version: stateVersion, digest: stateDigest); guard let seal = registry.seal(canonical) else { throw TrustedDayPreferenceError.featureUnavailable }; self.seal = seal }
    private static func canonical(instance: String, version: Int, digest: String) -> String { ["minder.td60.persistence.v8", "instance", instance, "version", "\(version)", "digest", digest].packed }
    func matches(_ journal: Journal) -> Bool { journalInstanceID == journal.instanceID && generation == journal.generation && baseStateDigest == journal.baseStateDigest && summarizedAuditLossCount == journal.summarizedAuditLossCount && stateVersion == journal.version && stateDigest == journal.stateDigest && records == journal.records && audit == journal.audit && operationReceipts == journal.operationReceipts && operationLineages == journal.operationLineages && operationExpiry == journal.operationExpiry && typedReceipts == journal.typedReceipts && retiredOperationLineages == journal.retiredOperationLineages && lastRestoreDigest == journal.lastRestoreDigest && lastRestoreReceipt == journal.lastRestoreReceipt && nextReceiptSequence == journal.nextReceiptSequence }
    func valid(using registry: AuthorityRegistry) -> Bool {
        var journal = Journal(instanceID: journalInstanceID, generation: generation, baseStateDigest: baseStateDigest, summarizedAuditLossCount: summarizedAuditLossCount, version: stateVersion, records: records, audit: audit, operationReceipts: operationReceipts, operationLineages: operationLineages, operationExpiry: operationExpiry, typedReceipts: typedReceipts, retiredOperationLineages: retiredOperationLineages, lastRestoreDigest: lastRestoreDigest, lastRestoreReceipt: lastRestoreReceipt, nextReceiptSequence: nextReceiptSequence, seal: "")
        guard let journalSeal = registry.seal(journal.canonical()) else { return false }
        journal.seal = journalSeal
        return schema == 12 && Digest.isHex(stateDigest) && stateDigest == journal.stateDigest && registry.verifies(seal, Self.canonical(instance: journalInstanceID, version: stateVersion, digest: stateDigest)) && journal.valid(using: registry)
    }
#if DEBUG
    static func debugMalformed(using registry: AuthorityRegistry, now: Date) throws -> Data {
        let scope = TrustedDayPreferenceScope(accountID: "local", sourceID: "calendar", viewID: "day", itemID: "fixture", tripID: nil, date: now, timeZoneID: "America/Chicago")
        let evidence = TrustedDayPreferenceEvidence(accountID: "local", sourceID: "calendar", timeZoneID: "America/Chicago", sourceRevision: "r1", observedAt: now.addingTimeInterval(-1), route: "calendar", snapshotDigest: String(repeating: "a", count: 64))
        let identity = Digest.hash("minder.td60.debug.malformed")
        let record = Record(identity: identity, value: .init(key: .buffer, value: .minutes(5), scope: scope, evidence: evidence, expiresAt: nil), status: .accepted, reviewDigest: Digest.hash("review"), history: ["suggested"])
        let journal = Journal(records: [record], operationReceipts: [identity: try registry.receipt("operation", identity)])
        return try JSONEncoder().encode(Persistence(journal: journal, registry: registry))
    }
#endif
}
private enum Status: String, Codable, Sendable, Equatable { case setting, override, suggested, accepted
    nonisolated var rank: Int { switch self { case .override: 3; case .setting: 2; case .accepted: 1; case .suggested: 0 } }; var kind: TrustedDayPreferenceValueKind { switch self { case .setting: .setting; case .override: .override; case .accepted: .acceptedSuggestion; case .suggested: .none } }; var why: String { switch self { case .setting: "Most-specific explicit setting"; case .override: "Active exact one-off override"; case .accepted: "Accepted reviewed suggestion"; case .suggested: "Unaccepted suggestions cannot affect a day" } }
}
private enum ReceiptFingerprint {
    /// Both parts are fixed-width SHA-256 values, so this redacted pair remains
    /// independently parseable without ever storing source identifiers.
    static func make(_ identity: String, _ digest: String) -> String { identity + digest }
    static func valid(_ value: String) -> Bool { value.count == 128 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
}
private struct Record: Codable, Sendable, Equatable { let identity: String; var value: TrustedDayPreferenceValue; var status: Status; let reviewDigest: String; var history: [String]
    var semanticSlot: String { [status.rawValue, value.key.rawValue, value.scope.identity].packed }
    var valid: Bool { let transition: Bool; switch status { case .setting: transition = history.first == "set" && history.dropFirst().allSatisfy { $0 == "edited" }; case .override: transition = history.first == "override" && history.dropFirst().allSatisfy { $0 == "edited" } && value.scope.isExactOverrideScope; case .suggested: transition = history == ["suggested"]; case .accepted: transition = history.count >= 2 && history[0] == "suggested" && history[1] == "accepted" && history.dropFirst(2).allSatisfy { $0 == "edited" } }; return Digest.isHex(identity) && Digest.isHex(reviewDigest) && !history.isEmpty && history.count <= Limits.history && transition && (try? value.validateStructural()) != nil }; var digest: String { Digest.hash(["minder.td60.record.v1", identity, value.identity, status.rawValue, reviewDigest, history.packed].packed) }; var receiptFingerprint: String { ReceiptFingerprint.make(identity, digest) }; nonisolated static func preferred(_ lhs: Self, _ rhs: Self) -> Bool { if lhs.status.rank != rhs.status.rank { return lhs.status.rank > rhs.status.rank }; if lhs.value.scope.specificity != rhs.value.scope.specificity { return lhs.value.scope.specificity > rhs.value.scope.specificity }; return lhs.identity < rhs.identity }
}
private struct Audit: Codable, Sendable, Equatable { let effect: String; let digest: String; let operationDigest: String; let retainsUntil: Date; var identity: String { Digest.hash([effect, digest, operationDigest, "\(retainsUntil.timeIntervalSince1970)"].packed) }; var receiptFingerprint: String { ReceiptFingerprint.make(identity, digest) }; var valid: Bool { ["rejected", "forgotten", "replaced", "reset", "invalidated"].contains(effect) && Digest.isHex(digest) && Digest.isHex(operationDigest) && retainsUntil.timeIntervalSince1970.isFinite } }
private enum Digest { static func hash(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }; static func hmac(_ value: String, key: Data) -> String { HMAC<SHA256>.authenticationCode(for: Data(value.utf8), using: SymmetricKey(data: key)).map { String(format: "%02x", $0) }.joined() }; nonisolated static func isHex(_ value: String) -> Bool { value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } } }
private func validText(_ value: String, _ max: Int) -> Bool { value == value.trimmingCharacters(in: .whitespacesAndNewlines) && !value.isEmpty && value.utf8.count <= max && !value.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) }
private extension Array where Element == String { var packed: String { map { "\($0.utf8.count):\($0)" }.joined(separator: "|") } }
private extension Dictionary where Key == String, Value == String { var sortedPairs: [String] { keys.sorted().map { [$0, self[$0] ?? ""].packed } } }
private extension Dictionary where Key == String, Value == Date { var sortedDatePairs: [String] { keys.sorted().map { [$0, "\(self[$0]?.timeIntervalSince1970 ?? 0)"].packed } } }
private extension TrustedDayPreferenceScope { var identity: String { [accountID, sourceID ?? "", viewID ?? "", itemID ?? "", tripID ?? "", date.map { "\($0.timeIntervalSince1970)" } ?? "", timeZoneID ?? ""].packed } }
private extension TrustedDayPreferenceEvidence { var identity: String { [accountID, sourceID ?? "", timeZoneID ?? "", sourceRevision, "\(observedAt.timeIntervalSince1970)", route, snapshotDigest].packed } }
private extension TrustedDayPreferenceValue { var identity: String { ["minder.td60.value.v1", key.rawValue, value.canonical, scope.identity, evidence.identity, expiresAt.map { "\($0.timeIntervalSince1970)" } ?? ""].packed } }
private extension TrustedDayPreferencePayload { var canonical: String { switch self { case let .minutes(v): ["minutes", "\(v)"].packed; case let .text(v): ["text", v].packed; case let .timeZone(v): ["timezone", v].packed; case let .window(v): ["window", "\(v.start.timeIntervalSince1970)", "\(v.duration)"].packed; case let .enabled(v): ["enabled", v ? "1" : "0"].packed; case let .transportMode(v): ["transport", v.rawValue].packed; case let .mobility(v): ["mobility", v.rawValue].packed; case let .vehicle(v): ["vehicle", v.rawValue].packed; case let .parking(v): ["parking", v.rawValue].packed; case let .terminalTransfer(v): ["terminal", v.rawValue].packed } } }
private extension TrustedDayPreferenceInvalidation { var identity: String { switch self { case let .evidenceChanged(scope, prior, current): ["evidence", scope.identity, prior.identity, current.identity].packed; case let .accountChanged(account): ["account", account].packed; case let .timeZoneChanged(account, zone): ["zone", account, zone].packed; case let .permissionRevoked(scope): ["permission", scope.identity].packed; case let .retentionExpired(scope): ["retention", scope.identity].packed } } }
private extension TrustedDayPreferenceKey { func accepts(_ payload: TrustedDayPreferencePayload) -> Bool { switch (self, payload) { case (.workingHours, .window), (.boundary, .window), (.routineWindow, .window), (.buffer, .minutes), (.defaultDuration, .minutes), (.routeAllowance, .minutes), (.airportAllowance, .minutes), (.transportMode, .transportMode), (.mobilityAccessibility, .mobility), (.vehicleConstraint, .vehicle), (.parkingAssumption, .parking), (.terminalTransferAssumption, .terminalTransfer), (.noticeChoice, .enabled), (.planningInput, .enabled): true; case let (.timeZone, .timeZone(identifier)): TimeZone(identifier: identifier)?.identifier == identifier; case let (.language, .text(identifier)): isCanonicalLanguage(identifier); default: false } } }
private func isCanonicalLanguage(_ value: String) -> Bool { let parts = value.split(separator: "-", omittingEmptySubsequences: false); guard (1...8).contains(parts.count), let language = parts.first else { return false }; if language == "x" { return parts.count > 1 && parts.dropFirst().allSatisfy { (1...8).contains($0.count) && $0.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } } }; guard (2...3).contains(language.count), language.allSatisfy({ $0.isASCII && $0.isLetter && $0.isLowercase }) else { return false }; var index = 1; var variants = Set<String>(); var singletons = Set<String>(); if index < parts.count, parts[index].count == 4 { guard parts[index].first?.isUppercase == true, parts[index].dropFirst().allSatisfy({ $0.isASCII && $0.isLetter && $0.isLowercase }) else { return false }; index += 1 }; if index < parts.count { let region = parts[index]; if (region.count == 2 && region.allSatisfy({ $0.isASCII && $0.isLetter && $0.isUppercase })) || (region.count == 3 && region.allSatisfy({ $0.isASCII && $0.isNumber })) { index += 1 } }; while index < parts.count { let part = parts[index]; if part.count == 1 { guard part.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), singletons.insert(String(part)).inserted, index + 1 < parts.count else { return false }; index += 1; var extensionCount = 0; while index < parts.count && parts[index].count >= 2 && parts[index].count <= 8 && parts[index].allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) { extensionCount += 1; index += 1 }; guard extensionCount > 0 else { return false }; continue }; guard (4...8).contains(part.count), part.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }), !(part.count == 4 && !part.first!.isNumber), variants.insert(String(part)).inserted else { return false }; index += 1 }; return true }
