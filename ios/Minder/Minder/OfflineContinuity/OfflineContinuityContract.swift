import CryptoKit
import Darwin
import Foundation

nonisolated enum OfflineContinuityProjectionKind: String, CaseIterable, Codable, Hashable, Sendable { case today, dayView, sourceState, relationships, trip, tasks, capacity, retrieval, reviewInbox, currentAction }
nonisolated enum OfflineContinuityCoverage: String, Codable, Hashable, Sendable { case complete, partial, unavailable }
nonisolated enum OfflineContinuityPermission: String, Codable, Hashable, Sendable { case authorized, denied, revoked, unavailable }
nonisolated struct OfflineContinuitySourceState: Codable, Hashable, Sendable { let accountID, sourceID, scopeID, snapshotID: String; let observedAt, expiresAt: Date; let coverage: OfflineContinuityCoverage; let permission: OfflineContinuityPermission; let sourceVersion, evidenceVersion: String }
nonisolated struct OfflineContinuityProvenance: Codable, Hashable, Sendable { let accountID, sourceID, scopeID, snapshotID, sourceVersion, evidenceVersion: String }
nonisolated enum OfflineContinuityDisplayValue: String, Codable, Hashable, Sendable { case reviewedFact, redactedFact, unavailableLiveFact }
nonisolated struct OfflineContinuityRenderableValue: Codable, Hashable, Sendable { let exactTargetID, routeID: String; let display: OfflineContinuityDisplayValue; let ordinal: Int; let provenance: OfflineContinuityProvenance }
nonisolated struct OfflineContinuityProjectionPayload: Codable, Hashable, Sendable { let kind: OfflineContinuityProjectionKind; let scopeID: String; let values: [OfflineContinuityRenderableValue] }
nonisolated enum OfflineContinuityDayKind: String, Codable, Hashable, Sendable { case ordinary, trip }
/// Each saved view owns its explicit source membership. "All" aggregates those
/// memberships; it never bypasses a named view's access boundary.
nonisolated struct OfflineContinuityDayView: Codable, Hashable, Sendable {
 let viewID, dayIdentity: String; let dayKind: OfflineContinuityDayKind; let memberSourceKeys: [String]; let payloads: [OfflineContinuityProjectionPayload]
 init(viewID: String, dayIdentity: String, dayKind: OfflineContinuityDayKind = .ordinary, memberSourceKeys: [String], payloads: [OfflineContinuityProjectionPayload]) { self.viewID = viewID; self.dayIdentity = dayIdentity; self.dayKind = dayKind; self.memberSourceKeys = memberSourceKeys; self.payloads = payloads }
}
struct OfflineContinuityCheckpointInput: Codable, Sendable { let contractCommit: String; let createdAt: Date; let sources: [OfflineContinuitySourceState]; let payloads: [OfflineContinuityProjectionPayload]; let views: [OfflineContinuityDayView]; init(contractCommit: String, createdAt: Date, sources: [OfflineContinuitySourceState], payloads: [OfflineContinuityProjectionPayload], views: [OfflineContinuityDayView] = []) { self.contractCommit = contractCommit; self.createdAt = createdAt; self.sources = sources; self.payloads = payloads; self.views = views } }
struct OfflineContinuityCheckpoint: Codable, Sendable, Equatable {
 static let schemaVersion = 4
 let schemaVersion: Int; let contractCommit: String; let createdAt: Date; let sources: [OfflineContinuitySourceState]; let payloads: [OfflineContinuityProjectionPayload]; let views: [OfflineContinuityDayView]; let canonicalDigest: String
 fileprivate init(schemaVersion: Int, contractCommit: String, createdAt: Date, sources: [OfflineContinuitySourceState], payloads: [OfflineContinuityProjectionPayload], views: [OfflineContinuityDayView], canonicalDigest: String) {
  self.schemaVersion = schemaVersion; self.contractCommit = contractCommit; self.createdAt = createdAt; self.sources = sources; self.payloads = payloads; self.views = views; self.canonicalDigest = canonicalDigest
 }
}
enum OfflineContinuityError: Error, Equatable, Sendable { case runtimeUnavailable, malformed, unsupportedSchema, fabricated, corruptStore }
protocol OfflineContinuityClock: Sendable { func now() -> Date }
struct OfflineContinuitySystemClock: OfflineContinuityClock { func now() -> Date { .now } }
#if DEBUG
final class OfflineContinuityFixtureClock: OfflineContinuityClock, @unchecked Sendable { private let lock = NSLock(); private var value: Date; init(_ value: Date) { self.value = value }; func now() -> Date { lock.lock(); defer { lock.unlock() }; return value }; func set(_ value: Date) { lock.lock(); defer { lock.unlock() }; self.value = value } }
#endif
struct OfflineContinuityCheckpointAuthority: Sendable { fileprivate let digest: String }
/// The app owner supplies a device-bound key (for example, a Keychain-backed
/// key). This contract never falls back to an ephemeral key: losing the owner
/// seam makes the cached day unavailable rather than silently unauthenticated.
protocol OfflineContinuityPersistenceKeyStore: Sendable {
 func loadOrCreateKey(named: String) -> SymmetricKey?
}
enum OfflineContinuityRuntimeAuthority {
 private static let lock = NSLock()
 private static var keyStore: (any OfflineContinuityPersistenceKeyStore)?
 private static let keyName = "minder.trusted-day.offline-continuity.v1"

 /// Install once during app bootstrap. A second, different store is rejected so
 /// an already-authenticated cache cannot be rebound while the app is running.
 @discardableResult static func install(keyStore candidate: some OfflineContinuityPersistenceKeyStore) -> Bool {
  lock.lock(); defer { lock.unlock() }
  guard keyStore == nil else { return false }
  keyStore = candidate
  return true
 }
 static func unavailable() -> OfflineContinuityCheckpointAuthority? { nil }
 static func checkpointAuthority(for input: OfflineContinuityCheckpointInput) -> OfflineContinuityCheckpointAuthority? {
  lock.lock(); defer { lock.unlock() }
  guard keyStore?.loadOrCreateKey(named: keyName) != nil,
        let digest = try? OfflineContinuityHash.checkpoint(input) else { return nil }
  return .init(digest: digest)
 }
 static func persistenceSeal() -> OfflineContinuityPersistenceSeal? {
  lock.lock(); defer { lock.unlock() }
  guard let key = keyStore?.loadOrCreateKey(named: keyName) else { return nil }
  return .init(key: key)
 }
 #if DEBUG
 static func resetForFixture() { lock.lock(); defer { lock.unlock() }; keyStore = nil }
 #endif
}
#if DEBUG
enum OfflineContinuityFixtureAuthorityIssuer { static func issue(for input: OfflineContinuityCheckpointInput) throws -> OfflineContinuityCheckpointAuthority { .init(digest: try OfflineContinuityHash.checkpoint(input)) } }
#endif

enum OfflineContinuityCheckpointBuilder {
 static func make(input: OfflineContinuityCheckpointInput, authority: OfflineContinuityCheckpointAuthority?, clock: OfflineContinuityClock) throws -> OfflineContinuityCheckpoint { guard let authority else { throw OfflineContinuityError.runtimeUnavailable }; try validate(input, now: clock.now()); let digest = try OfflineContinuityHash.checkpoint(input); guard authority.digest == digest else { throw OfflineContinuityError.fabricated }; return .init(schemaVersion: OfflineContinuityCheckpoint.schemaVersion, contractCommit: input.contractCommit, createdAt: input.createdAt, sources: input.sources.sorted { key($0) < key($1) }, payloads: canonicalPayloads(input.payloads), views: canonicalViews(input.views), canonicalDigest: digest) }
 static func validate(_ input: OfflineContinuityCheckpointInput, now: Date) throws { guard token(input.contractCommit), finite(input.createdAt), input.createdAt <= now, (1...32).contains(input.sources.count), input.payloads.count == OfflineContinuityProjectionKind.allCases.count, Set(input.payloads.map(\.kind)) == Set(OfflineContinuityProjectionKind.allCases), Set(input.sources.map(key)).count == input.sources.count else { throw OfflineContinuityError.malformed }; let sourceMap = Dictionary(uniqueKeysWithValues: input.sources.map { (key($0), $0) }); for s in input.sources { guard [s.accountID,s.sourceID,s.scopeID,s.snapshotID,s.sourceVersion,s.evidenceVersion].allSatisfy(token), finite(s.observedAt), finite(s.expiresAt), s.observedAt <= input.createdAt, s.observedAt <= s.expiresAt else { throw OfflineContinuityError.malformed } }; for p in input.payloads { try validate(payload: p, sourceMap: sourceMap) }; try validate(views: input.views, topLevelPayloads: input.payloads, sources: input.sources, sourceMap: sourceMap) }
 private static func validate(payload p: OfflineContinuityProjectionPayload, sourceMap: [String: OfflineContinuitySourceState]) throws { guard token(p.scopeID), p.values.count <= 100, Set(p.values.map(\.exactTargetID)).count == p.values.count, Set(p.values.map(\.ordinal)).count == p.values.count else { throw OfflineContinuityError.malformed }; for v in p.values { guard [v.exactTargetID,v.routeID,v.provenance.accountID,v.provenance.sourceID,v.provenance.scopeID,v.provenance.snapshotID,v.provenance.sourceVersion,v.provenance.evidenceVersion].allSatisfy(token), v.ordinal >= 0, let s = sourceMap[key(v.provenance)], s.snapshotID == v.provenance.snapshotID, s.sourceVersion == v.provenance.sourceVersion, s.evidenceVersion == v.provenance.evidenceVersion else { throw OfflineContinuityError.fabricated } } }
 private static func validate(views: [OfflineContinuityDayView], topLevelPayloads: [OfflineContinuityProjectionPayload], sources: [OfflineContinuitySourceState], sourceMap: [String: OfflineContinuitySourceState]) throws {
  guard !views.isEmpty, views.count <= 32, Set(views.map(\.viewID)).count == views.count,
        let all = views.first(where: { $0.viewID == "All" }) else { throw OfflineContinuityError.malformed }
  let sourceKeys = Set(sources.map(key)); let identities = Set(views.map(\.dayIdentity)); let dayKinds = Set(views.map(\.dayKind))
  guard identities.count == 1, dayKinds.count == 1, all.memberSourceKeys == all.memberSourceKeys.sorted(), Set(all.memberSourceKeys) == sourceKeys else { throw OfflineContinuityError.fabricated }
  for view in views {
   guard token(view.viewID), token(view.dayIdentity), !view.memberSourceKeys.isEmpty,
         view.memberSourceKeys == view.memberSourceKeys.sorted(), Set(view.memberSourceKeys).count == view.memberSourceKeys.count,
         Set(view.memberSourceKeys).isSubset(of: sourceKeys), view.payloads.count == OfflineContinuityProjectionKind.allCases.count,
         Set(view.payloads.map(\.kind)) == Set(OfflineContinuityProjectionKind.allCases),
         view.payloads.allSatisfy({ $0.scopeID == view.viewID }) else { throw OfflineContinuityError.malformed }
   for payload in view.payloads {
    try validate(payload: payload, sourceMap: sourceMap)
    guard payload.values.allSatisfy({ Set(view.memberSourceKeys).contains(key($0.provenance)) }) else { throw OfflineContinuityError.fabricated }
   }
  }
  // Top-level payloads are only the All view. This prevents two contradictory
  // aggregates from being persisted under one checkpoint.
  guard canonicalPayloads(topLevelPayloads) == canonicalPayloads(all.payloads) else { throw OfflineContinuityError.fabricated }
  let named = views.filter { $0.viewID != "All" }
  for kind in OfflineContinuityProjectionKind.allCases {
   let allValues = Set(all.payloads.first(where: { $0.kind == kind })!.values)
   let union = Set(named.flatMap { $0.payloads.first(where: { $0.kind == kind })!.values })
   guard allValues == union else { throw OfflineContinuityError.fabricated }
  }
 }
 nonisolated static func key(_ s: OfflineContinuitySourceState) -> String { tuple(s.accountID,s.sourceID,s.scopeID) }; nonisolated static func key(_ p: OfflineContinuityProvenance) -> String { tuple(p.accountID,p.sourceID,p.scopeID) }; nonisolated static func tuple(_ values: String...) -> String { values.map { "\($0.utf8.count):\($0)" }.joined() }; nonisolated static func token(_ s: String) -> Bool { !s.isEmpty && s.utf8.count <= 256 && s == s.trimmingCharacters(in: .whitespacesAndNewlines) && s.unicodeScalars.allSatisfy { $0.value >= 33 && $0.value != 127 && $0.properties.generalCategory != .format } }; nonisolated static func finite(_ d: Date) -> Bool { d.timeIntervalSinceReferenceDate.isFinite }; nonisolated static func canonicalPayloads(_ ps:[OfflineContinuityProjectionPayload])->[OfflineContinuityProjectionPayload] { ps.sorted{$0.kind.rawValue<$1.kind.rawValue}.map { .init(kind:$0.kind,scopeID:$0.scopeID,values:$0.values.sorted { $0.ordinal == $1.ordinal ? $0.exactTargetID < $1.exactTargetID : $0.ordinal < $1.ordinal }) } }; nonisolated static func canonicalViews(_ views: [OfflineContinuityDayView]) -> [OfflineContinuityDayView] { views.sorted { $0.viewID < $1.viewID }.map { .init(viewID: $0.viewID, dayIdentity: $0.dayIdentity, dayKind: $0.dayKind, memberSourceKeys: $0.memberSourceKeys.sorted(), payloads: canonicalPayloads($0.payloads)) } }
}
enum OfflineContinuityHash { static func checkpoint(_ i: OfflineContinuityCheckpointInput) throws -> String { let c=OfflineContinuityCheckpointInput(contractCommit:i.contractCommit,createdAt:i.createdAt,sources:i.sources.sorted{OfflineContinuityCheckpointBuilder.key($0)<OfflineContinuityCheckpointBuilder.key($1)},payloads:OfflineContinuityCheckpointBuilder.canonicalPayloads(i.payloads),views:OfflineContinuityCheckpointBuilder.canonicalViews(i.views)); return hex(SHA256.hash(data:try JSONEncoder.canonical.encode(c))) }; static func intent(_ i: OfflineContinuityLocalIntent)->String { hex(SHA256.hash(data:Data(i.canonical.utf8))) }; static func hex(_ d:SHA256.Digest)->String { d.map{String(format:"%02x",$0)}.joined() }; static func isHex(_ s:String)->Bool { s.utf8.count==64 && s.utf8.allSatisfy{($0>=48 && $0<=57)||($0>=97 && $0<=102)} } }
private extension JSONEncoder { static var canonical: JSONEncoder { let e=JSONEncoder();e.outputFormatting=[.sortedKeys,.withoutEscapingSlashes];return e } }
enum OfflineContinuityAuthorityRequest { case existingPresentation, relationship, readiness, availability, deterministicRetrieval, semanticRetrieval, sourceAction }
enum OfflineContinuityAuthority { case existingValuesOnly, denied }
/// TD-50 capacity is intentionally a sealed handoff: offline code cannot invent
/// a capacity grant. A grant must be complete and unexpired at the policy clock.
struct OfflineContinuityCapacityAuthority: Sendable {
 fileprivate let checkpointDigest: String; fileprivate let issuedAt, expiresAt: Date; fileprivate let complete: Bool
 fileprivate func usable(for digest: String, now: Date) -> Bool { complete && checkpointDigest == digest && OfflineContinuityHash.isHex(digest) && issuedAt <= now && now < expiresAt }
}
/// TD-54 availability is frozen at review time. It authorizes presentation only
/// while its sealed review snapshot remains complete and current.
struct OfflineContinuityAvailabilityAuthority: Sendable {
 fileprivate let checkpointDigest: String; fileprivate let reviewedAt, expiresAt: Date; fileprivate let complete: Bool
 fileprivate func usable(for digest: String, now: Date) -> Bool { complete && checkpointDigest == digest && OfflineContinuityHash.isHex(digest) && reviewedAt <= now && now < expiresAt }
}
/// Freshness is source-contract policy, not an app-invented hour count. The
/// issuer binds a versioned maximum age to this exact checkpoint and source set.
struct OfflineContinuityFreshnessAuthority: Sendable {
 fileprivate let checkpointDigest: String; fileprivate let policyVersion: Int; fileprivate let maximumAge: TimeInterval; fileprivate let sourceKeys: Set<String>; fileprivate let issuedAt, expiresAt: Date
 fileprivate func usable(for checkpoint: OfflineContinuityCheckpoint, sourceKey: String, now: Date) -> Bool {
  let checkpointKeys = Set(checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key))
  return checkpointDigest == checkpoint.canonicalDigest
   && OfflineContinuityHash.isHex(checkpointDigest)
   && (1...64).contains(policyVersion)
   && maximumAge.isFinite && maximumAge >= 0 && maximumAge <= 31_536_000
   && sourceKeys == checkpointKeys && sourceKeys.contains(sourceKey)
   && OfflineContinuityCheckpointBuilder.finite(issuedAt) && OfflineContinuityCheckpointBuilder.finite(expiresAt)
   && issuedAt <= now && now < expiresAt && issuedAt < expiresAt
 }
}
/// The only production bridge from a locally authenticated, explicit save
/// review into presentation authority.  It intentionally accepts a complete
/// checkpoint and the exact source expiry rather than a caller-supplied cache
/// age.  The receipt itself is authenticated by the runtime before this bridge
/// is reached.
enum OfflineContinuityReviewedSaveAuthority {
 static func make(checkpoint: OfflineContinuityCheckpoint, reviewedAt: Date, expiresAt: Date, policyVersion: Int) -> (OfflineContinuityAvailabilityAuthority, OfflineContinuityFreshnessAuthority)? {
  let keys = Set(checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key))
  guard !keys.isEmpty, (1...64).contains(policyVersion), OfflineContinuityCheckpointBuilder.finite(reviewedAt), OfflineContinuityCheckpointBuilder.finite(expiresAt), reviewedAt < expiresAt else { return nil }
  // Source expiry is the policy boundary.  This is deliberately not a product
  // default such as "one hour"; a saved value cannot outlive its source.
  let maximumAge = max(0, expiresAt.timeIntervalSince(checkpoint.createdAt))
  guard maximumAge.isFinite else { return nil }
  return (
   .init(checkpointDigest: checkpoint.canonicalDigest, reviewedAt: reviewedAt, expiresAt: expiresAt, complete: true),
   .init(checkpointDigest: checkpoint.canonicalDigest, policyVersion: policyVersion, maximumAge: maximumAge, sourceKeys: keys, issuedAt: reviewedAt, expiresAt: expiresAt)
  )
 }
}
/// TD-61 cannot manufacture TD-50/TD-54/source-policy authority from its
/// persistence key. Until their concrete sealed adapters are mounted, every
/// production authority is unavailable. Fixture issuers below are DEBUG-only.
enum OfflineContinuityRuntimeCapacityAuthority { static func unavailable() -> OfflineContinuityCapacityAuthority? { nil } }
enum OfflineContinuityRuntimeAvailabilityAuthority { static func unavailable() -> OfflineContinuityAvailabilityAuthority? { nil } }
enum OfflineContinuityRuntimeFreshnessAuthority { static func unavailable() -> OfflineContinuityFreshnessAuthority? { nil } }
#if DEBUG
enum OfflineContinuityFixtureCapacityAuthorityIssuer { static func issue(checkpointDigest: String, issuedAt: Date, expiresAt: Date, complete: Bool = true) -> OfflineContinuityCapacityAuthority { .init(checkpointDigest: checkpointDigest, issuedAt: issuedAt, expiresAt: expiresAt, complete: complete) } }
enum OfflineContinuityFixtureAvailabilityAuthorityIssuer { static func issue(checkpointDigest: String, reviewedAt: Date, expiresAt: Date, complete: Bool = true) -> OfflineContinuityAvailabilityAuthority { .init(checkpointDigest: checkpointDigest, reviewedAt: reviewedAt, expiresAt: expiresAt, complete: complete) } }
enum OfflineContinuityFixtureFreshnessAuthorityIssuer { static func issue(checkpoint: OfflineContinuityCheckpoint, maximumAge: TimeInterval, issuedAt: Date, expiresAt: Date, policyVersion: Int = 1, checkpointDigest: String? = nil, sourceKeys: Set<String>? = nil) -> OfflineContinuityFreshnessAuthority { .init(checkpointDigest: checkpointDigest ?? checkpoint.canonicalDigest, policyVersion: policyVersion, maximumAge: maximumAge, sourceKeys: sourceKeys ?? Set(checkpoint.sources.map(OfflineContinuityCheckpointBuilder.key)), issuedAt: issuedAt, expiresAt: expiresAt) } }
#endif
enum OfflineContinuityEvidenceStatus: String, Codable, Sendable { case current, stale, expired, partial, revoked }
struct OfflineContinuitySourceMarker: Codable, Equatable, Sendable { let sourceKey: String; let status: OfflineContinuityEvidenceStatus; let age: TimeInterval; let coverage: OfflineContinuityCoverage; let recoveryRoute: String; let why: String }
struct OfflineContinuityProjection: Codable, Equatable, Sendable { let values: [OfflineContinuityRenderableValue]; let sourceMarkers: [OfflineContinuitySourceMarker]; let liveFactsUnavailable: Bool }
/// Human-readable values are captured only at the explicit reviewed-save
/// boundary. They are authenticated against the exact cached target and source
/// provenance; later code must not re-create a title from an opaque ID.
struct OfflineContinuityReviewedDisplay: Codable, Equatable, Sendable {
 let exactTargetID: String; let sourceKey: String; let title: String; let start: Date; let end: Date?; let isAllDay: Bool; let sourceDisplayLabel: String; let recoveryLabel: String
}
enum OfflineContinuityProjectionResult: Equatable, Sendable { case projection(OfflineContinuityProjection); case unavailable([OfflineContinuitySourceMarker]); case corrupt }
enum OfflineContinuityEvaluator {
 static func evaluate(_ checkpoint: OfflineContinuityCheckpoint, viewID: String, kind: OfflineContinuityProjectionKind, capacity: OfflineContinuityCapacityAuthority?, availability: OfflineContinuityAvailabilityAuthority?, freshness: OfflineContinuityFreshnessAuthority?, clock: OfflineContinuityClock) -> OfflineContinuityProjectionResult {
  let now = clock.now()
  guard let freshness else { return .unavailable([]) }
  // Every saved projection is reviewed presentation, including relationship,
  // travel, task, source-state, and retrieval views. None may bypass the
  // sealed availability review just because it is not the Today surface.
  guard availability?.usable(for: checkpoint.canonicalDigest, now: now) == true else { return .unavailable([]) }
  if kind == .capacity, capacity?.usable(for: checkpoint.canonicalDigest, now: now) != true { return .unavailable([]) }
  return render(checkpoint, viewID: viewID, kind: kind, freshness: freshness, now: now)
 }
 // Deliberately not an ungated public evaluator. Callers must present the sealed
 // authority for the projection kind that governs their request.
 private static func render(_ checkpoint: OfflineContinuityCheckpoint, viewID: String, kind: OfflineContinuityProjectionKind, freshness: OfflineContinuityFreshnessAuthority, now: Date) -> OfflineContinuityProjectionResult { guard let view = checkpoint.views.first(where: { $0.viewID == viewID }), OfflineContinuityCheckpointBuilder.token(viewID), view.memberSourceKeys.allSatisfy(OfflineContinuityCheckpointBuilder.token) else { return .corrupt }; guard OfflineContinuityStore.checkpointValid(checkpoint, now: now) else { return .corrupt }; let members = Set(view.memberSourceKeys); let markers = checkpoint.sources.filter { members.contains(OfflineContinuityCheckpointBuilder.key($0)) }.map { source -> OfflineContinuitySourceMarker in let key = OfflineContinuityCheckpointBuilder.key(source); let age = max(0, now.timeIntervalSince(source.observedAt)); let status: OfflineContinuityEvidenceStatus = source.permission != .authorized ? .revoked : source.coverage != .complete ? .partial : source.expiresAt <= now ? .expired : !freshness.usable(for: checkpoint, sourceKey: key, now: now) || age > freshness.maximumAge ? .stale : .current; return .init(sourceKey: key, status: status, age: age, coverage: source.coverage, recoveryRoute: "source:\(source.sourceID)", why: status.rawValue) }; guard markers.count == members.count else { return .corrupt }; let current = Set(markers.filter { $0.status == .current }.map(\.sourceKey)); let values = view.payloads.first(where: { $0.kind == kind })?.values.filter { current.contains(OfflineContinuityCheckpointBuilder.key($0.provenance)) && members.contains(OfflineContinuityCheckpointBuilder.key($0.provenance)) } ?? []; let unavailable = markers.contains { $0.status != .current }; return values.isEmpty && unavailable ? .unavailable(markers) : .projection(.init(values: values, sourceMarkers: markers, liveFactsUnavailable: unavailable)) }
 static func authority(_ request:OfflineContinuityAuthorityRequest)->OfflineContinuityAuthority { request == .existingPresentation ? .existingValuesOnly:.denied }
}
enum OfflineContinuityIntentKind:String,Codable { case createDraft,editDraft,discardDraft }
/// A target can appear in more than one day view. Persist the two axes separately
/// instead of encoding them into a delimiter-separated string.
private struct OfflineContinuityViewTarget: Codable, Hashable { let viewID: String; let targetID: String }
struct OfflineContinuityLocalIntent:Codable,Equatable { let id:UUID;let kind:OfflineContinuityIntentKind;let checkpointDigest,viewID,targetID,content:String;let correctionOf:UUID?;let createdAt:Date; let receiptEpoch: Int; init(id: UUID, kind: OfflineContinuityIntentKind, checkpointDigest: String, viewID: String = "All", targetID: String, content: String, correctionOf: UUID?, createdAt: Date, receiptEpoch: Int = 0) { self.id = id; self.kind = kind; self.checkpointDigest = checkpointDigest; self.viewID = viewID; self.targetID = targetID; self.content = content; self.correctionOf = correctionOf; self.createdAt = createdAt; self.receiptEpoch = receiptEpoch }; fileprivate var canonical:String {[id.uuidString,kind.rawValue,checkpointDigest,viewID,targetID,content,correctionOf?.uuidString ?? "",String(createdAt.timeIntervalSinceReferenceDate),String(receiptEpoch)].map{"\($0.utf8.count):\($0)"}.joined()} }
enum OfflineContinuityIntentResult:Equatable { case queued,replay,collision,replayWindowExpired,rejected,superseded }
private enum OfflineContinuityReceiptOutcome: String, Codable { case queued, superseded }
private struct OfflineContinuityIntentReceipt: Codable, Equatable {
 let sequence: Int; let id: UUID; let kind: OfflineContinuityIntentKind; let checkpointDigest, viewID, targetID, content: String; let correctionOf: UUID?; let digest: String; let outcome: OfflineContinuityReceiptOutcome; let createdAt: Date; let receiptEpoch: Int
 init(sequence: Int, intent: OfflineContinuityLocalIntent, digest: String, outcome: OfflineContinuityReceiptOutcome) { self.sequence = sequence; id = intent.id; kind = intent.kind; checkpointDigest = intent.checkpointDigest; viewID = intent.viewID; targetID = intent.targetID; content = intent.content; correctionOf = intent.correctionOf; self.digest = digest; self.outcome = outcome; createdAt = intent.createdAt; receiptEpoch = intent.receiptEpoch }
 var intent: OfflineContinuityLocalIntent { .init(id: id, kind: kind, checkpointDigest: checkpointDigest, viewID: viewID, targetID: targetID, content: content, correctionOf: correctionOf, createdAt: createdAt, receiptEpoch: receiptEpoch) }
}
/// Compaction may discard request content, but never its exact identity. This
/// makes a historical operation ID permanently non-reissuable across epochs.
private struct OfflineContinuityRetiredIntent: Codable, Equatable { let id: UUID; let digest: String }
private struct OfflineState { var checkpoint: OfflineContinuityCheckpoint?; var queue: [OfflineContinuityLocalIntent] = []; var receipts: [OfflineContinuityIntentReceipt] = []; var retired: [OfflineContinuityRetiredIntent] = []; var invalidated: Set<OfflineContinuityViewTarget> = []; var checkpointRevoked = false; var receiptEpoch = 0 }
/// This is the only persisted state shape. Every collection is an ordered array,
/// which makes the authenticated bytes identical for equivalent store state.
private struct OfflinePersistedState: Codable, Equatable { let checkpoint: OfflineContinuityCheckpoint?; let queue: [OfflineContinuityLocalIntent]; let receipts: [OfflineContinuityIntentReceipt]; let retired: [OfflineContinuityRetiredIntent]; let invalidated: [OfflineContinuityViewTarget]; let checkpointRevoked: Bool; let receiptEpoch: Int }
private struct OfflineEnvelope: Codable { let schema: Int; let tag: String; let state: OfflinePersistedState }
private struct OfflineAuthenticatedEnvelopePayload: Codable { let schema: Int; let state: OfflinePersistedState }
/// Kept internal to the app module. Production callers obtain this only from
/// the installed Keychain runtime authority; it is not a fixture issuer.
struct OfflineContinuityPersistenceSeal { let key:SymmetricKey }
#if DEBUG
enum OfflineContinuityFixturePersistenceIssuer { static func issue()->OfflineContinuityPersistenceSeal { .init(key:SymmetricKey(size:.bits256)) } }
#endif
enum OfflineContinuityStoreOpenMode: Equatable { case create, open }
enum OfflineContinuityStoreRead: Equatable { case values([OfflineContinuityLocalIntent]), unavailable, corrupt }
class OfflineContinuityPersistenceWriter {
 func write(_ data: Data, to url: URL) -> Bool { do { try data.write(to: url, options: .atomic); return true } catch { return false } }
}
#if DEBUG
final class OfflineContinuityFixturePersistenceWriter: OfflineContinuityPersistenceWriter {
 private let lock = NSLock(); private var failing = false
 func setFailing(_ value: Bool) { lock.lock(); defer { lock.unlock() }; failing = value }
 override func write(_ data: Data, to url: URL) -> Bool { lock.lock(); defer { lock.unlock() }; return !failing && super.write(data, to: url) }
}
enum OfflineContinuityFixtureFileLock {
 private static let lock = NSLock(); private static var failing = false
 static func setFailing(_ value: Bool) { lock.lock(); defer { lock.unlock() }; failing = value }
 static var isFailing: Bool { lock.lock(); defer { lock.unlock() }; return failing }
}
#endif
final class OfflineContinuityStore {
 private static let maxQueue = 32; private static let maxReceipts = 64; private static let maxRetired = 256; private static let maxInvalidations = 1_000
 private let url: URL; private let seal: OfflineContinuityPersistenceSeal; private var state: OfflineState; private var hasReservation: Bool; private let writer: OfflineContinuityPersistenceWriter; private let clock: OfflineContinuityClock; private let lock = NSLock()
 init?(url: URL, seal: OfflineContinuityPersistenceSeal, mode: OfflineContinuityStoreOpenMode, clock: OfflineContinuityClock = OfflineContinuitySystemClock(), writer: OfflineContinuityPersistenceWriter = .init()) {
  self.url = url; self.seal = seal; self.writer = writer; self.clock = clock; state = .init(); hasReservation = false
  switch mode {
  case .create:
   let now = clock.now()
   guard Self.withFileLock(url, {
    guard Self.reserveEmptyFile(at: url) else { return false }
    hasReservation = true
    guard persist(now: now) else { try? FileManager.default.removeItem(at: url); return false }
    return true
   }) == true else { return nil }
  case .open:
   let now = clock.now()
  guard let restored = Self.withFileLock(url, { Self.read(url, key: seal.key, now: now) }) ?? nil else { return nil }
   state = restored
  }
 }
 static func unavailable() -> OfflineContinuityStore? { nil }
 /// Returns only the fully authenticated checkpoint restored from this exact
 /// local store. Callers still need the sealed review and freshness authorities
 /// before they can render any values from it.
 func storedCheckpoint() -> OfflineContinuityCheckpoint? { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { guard reload(now: now) else { return nil }; return state.checkpoint } ?? nil }
 func queuedRead() -> OfflineContinuityStoreRead { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { guard reload(now: now) else { return FileManager.default.fileExists(atPath: url.path) ? .corrupt : .unavailable }; return .values(state.queue) } ?? .unavailable }
 func receiptEpoch() -> Int? { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { reload(now: now) ? state.receiptEpoch : nil } ?? nil }
 func receiptCapacity() -> (epoch: Int, used: Int, limit: Int)? { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { guard reload(now: now) else { return nil }; return (state.receiptEpoch, state.receipts.count, Self.maxReceipts) } ?? nil }
 @discardableResult func save(_ checkpoint: OfflineContinuityCheckpoint) -> Bool { mutate { now, state in
  guard state.checkpoint == nil, state.queue.isEmpty, state.receipts.isEmpty, state.invalidated.isEmpty, Self.checkpointValid(checkpoint, now: now) else { return false }; state.checkpoint = checkpoint; return true
 } }
 /// Replaces a revoked or stale checkpoint in-place. The whole replacement is
 /// authenticated and atomically persisted; a failed write restores the exact
 /// previous checkpoint, receipts, invalidations, and revocation barrier.
 @discardableResult func replaceCheckpoint(_ checkpoint: OfflineContinuityCheckpoint) -> Bool { mutate { now, state in
  // A reconnect resolution must account for every queued local intent before a
  // caller can replace the same durable location.  TD-61 currently has no
  // production resolver, so a nonempty queue fails closed rather than being
  // silently discarded.  Receipt lineage advances across an empty replacement
  // so an old operation ID is never admitted as a new request.
  guard Self.checkpointValid(checkpoint, now: now), state.checkpoint?.canonicalDigest != checkpoint.canonicalDigest, state.queue.isEmpty, Self.retire(&state) else { return false }
  state = .init(checkpoint: checkpoint, retired: state.retired, receiptEpoch: state.receiptEpoch + 1)
  return true
 } }
 @discardableResult func enqueue(_ intent: OfflineContinuityLocalIntent, now _: Date? = nil) -> OfflineContinuityIntentResult {
  lock.lock(); defer { lock.unlock() }; return withLockedStore {
   let now = clock.now(); guard reload(now: now), let checkpoint = state.checkpoint, !state.checkpointRevoked, Self.validIntent(intent, checkpoint, now), !state.invalidated.contains(Self.invalidatedKey(viewID: intent.viewID, targetID: intent.targetID)) else { return .rejected }
   let digest = OfflineContinuityHash.intent(intent)
   if let receipt = state.receipts.first(where: { $0.id == intent.id }) { return receipt.digest == digest ? .replay : .collision }
   if state.retired.contains(where: { $0.id == intent.id }) { return .collision }
   if state.receipts.count == Self.maxReceipts, state.queue.isEmpty {
    let beforeCompaction = state
    guard Self.retire(&state) else { return .rejected }
    state.receipts.removeAll(); state.receiptEpoch += 1
    guard persist(now: now) else { state = beforeCompaction; return .rejected }
   }
   guard intent.receiptEpoch == state.receiptEpoch else { return intent.receiptEpoch < state.receiptEpoch ? .replayWindowExpired : .rejected }
   guard state.receipts.count < Self.maxReceipts, Self.transition(intent, state.queue) else { return .rejected }
   let old = state; let outcome: OfflineContinuityReceiptOutcome = intent.kind == .createDraft ? .queued : .superseded
   switch intent.kind { case .createDraft: state.queue.append(intent); case .editDraft: state.queue.removeAll { $0.id == intent.correctionOf }; state.queue.append(intent); case .discardDraft: state.queue.removeAll { $0.id == intent.correctionOf } }
   state.receipts.append(.init(sequence: state.receipts.count, intent: intent, digest: digest, outcome: outcome))
   guard Self.valid(state, now: now), persist(now: now) else { state = old; return .rejected }
   return outcome == .queued ? .queued : .superseded
  } ?? .rejected
 }
 @discardableResult func invalidate(_ targets: Set<String>, viewID: String = "All") -> Bool { mutate { _, state in
  guard let checkpoint = state.checkpoint, let view = checkpoint.views.first(where: { $0.viewID == viewID }), targets.allSatisfy(OfflineContinuityCheckpointBuilder.token), targets.isSubset(of: Set(view.payloads.flatMap(\.values).map(\.exactTargetID))) else { return false }
  let keys = Set(targets.map { OfflineContinuityViewTarget(viewID: viewID, targetID: $0) })
  if state.invalidated.count + keys.subtracting(state.invalidated).count > Self.maxInvalidations {
   // A compacted history never makes this checkpoint trustworthy again. A fresh
   // checkpoint is required; this epoch-wide barrier survives relaunch.
   guard state.queue.isEmpty else { return false }
   guard Self.retire(&state) else { return false }
   state.invalidated.removeAll(); state.receipts.removeAll(); state.checkpointRevoked = true; state.receiptEpoch += 1
   return true
  }
  state.invalidated.formUnion(keys); state.queue.removeAll { $0.viewID == viewID && targets.contains($0.targetID) }; return true
 } }
 func reconnect(upstream: [OfflineContinuityReconnectSource], now _: Date? = nil) -> OfflineContinuityReconnectResult { lock.lock(); defer { lock.unlock() }; let instant = clock.now(); return withLockedStore { guard reload(now: instant), let checkpoint = state.checkpoint else { return .rejected }; return OfflineContinuityReconnectComparator.compare(checkpoint: checkpoint, upstream: upstream, validatedLocalIntents: state.queue, now: instant) } ?? .rejected }
 #if DEBUG
 func fixturePersistedBytes() -> Data? { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { guard reload(now: now) else { return nil }; return Self.encoded(state: state, key: seal.key) } ?? nil }
 #endif
 private func mutate(_ change: (Date, inout OfflineState) -> Bool) -> Bool { lock.lock(); defer { lock.unlock() }; let now = clock.now(); return withLockedStore { guard reload(now: now) else { return false }; let old = state; guard change(now, &state), Self.valid(state, now: now), persist(now: now) else { state = old; return false }; return true } ?? false }
 private func withLockedStore<T>(_ body: () -> T) -> T? { Self.withFileLock(url, body) }
 private func reload(now: Date) -> Bool { if let restored = Self.read(url, key: seal.key, now: now) { state = restored; hasReservation = false; return true }; return false }
 private func persist(now: Date) -> Bool { guard Self.valid(state, now: now), let data = Self.encoded(state: state, key: seal.key) else { return false }; guard writer.write(data, to: url) else { return false }; hasReservation = false; return true }
 private static func reserveEmptyFile(at url: URL) -> Bool { guard !FileManager.default.fileExists(atPath: url.path) else { return false }; do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true) } catch { return false }; let descriptor = open(url.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR); guard descriptor >= 0 else { return false }; close(descriptor); return true }
 private static func withFileLock<T>(_ url: URL, _ body: () -> T) -> T? {
  #if DEBUG
  guard !OfflineContinuityFixtureFileLock.isFailing else { return nil }
  #endif
  let lockURL = url.appendingPathExtension("lock")
  do { try FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true) }
  catch { guard FileManager.default.fileExists(atPath: lockURL.deletingLastPathComponent().path) else { return nil } }
  let descriptor = open(lockURL.path, O_RDWR | O_CREAT, S_IRUSR | S_IWUSR)
  guard descriptor >= 0, flock(descriptor, LOCK_EX) == 0 else { if descriptor >= 0 { close(descriptor) }; return nil }
  defer { flock(descriptor, LOCK_UN); close(descriptor) }
  return body()
 }
 private static func persisted(_ state: OfflineState) -> OfflinePersistedState { .init(checkpoint: state.checkpoint, queue: state.queue.sorted { $0.id.uuidString < $1.id.uuidString }, receipts: state.receipts.sorted { $0.sequence < $1.sequence }, retired: state.retired.sorted { $0.id.uuidString < $1.id.uuidString }, invalidated: state.invalidated.sorted { $0.viewID == $1.viewID ? $0.targetID < $1.targetID : $0.viewID < $1.viewID }, checkpointRevoked: state.checkpointRevoked, receiptEpoch: state.receiptEpoch) }
 private static func state(_ persisted: OfflinePersistedState) -> OfflineState { .init(checkpoint: persisted.checkpoint, queue: persisted.queue, receipts: persisted.receipts, retired: persisted.retired, invalidated: Set(persisted.invalidated), checkpointRevoked: persisted.checkpointRevoked, receiptEpoch: persisted.receiptEpoch) }
 private static func encoded(state: OfflineState, key: SymmetricKey) -> Data? { let persisted = persisted(state); guard let raw = authenticatedPayload(schema: 2, state: persisted) else { return nil }; let envelope = OfflineEnvelope(schema: 2, tag: tag(raw, key), state: persisted); return try? JSONEncoder.canonical.encode(envelope) }
 private static func read(_ url: URL, key: SymmetricKey, now: Date) -> OfflineState? { guard let data = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(OfflineEnvelope.self, from: data), envelope.schema == 2, let raw = authenticatedPayload(schema: envelope.schema, state: envelope.state), let tag = Data(base64Encoded: envelope.tag), HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: raw, using: key) else { return nil }; let restored = state(envelope.state); guard valid(restored, now: now), persisted(restored) == envelope.state else { return nil }; return restored }
 private static func authenticatedPayload(schema: Int, state: OfflinePersistedState) -> Data? { try? JSONEncoder.canonical.encode(OfflineAuthenticatedEnvelopePayload(schema: schema, state: state)) }
 private static func tag(_ data: Data, _ key: SymmetricKey) -> String { Data(HMAC<SHA256>.authenticationCode(for: data, using: key)).base64EncodedString() }
 static func checkpointValid(_ checkpoint: OfflineContinuityCheckpoint, now: Date) -> Bool { guard checkpoint.schemaVersion == OfflineContinuityCheckpoint.schemaVersion, checkpoint.sources == checkpoint.sources.sorted(by: { OfflineContinuityCheckpointBuilder.key($0) < OfflineContinuityCheckpointBuilder.key($1) }), checkpoint.payloads == OfflineContinuityCheckpointBuilder.canonicalPayloads(checkpoint.payloads), checkpoint.views == OfflineContinuityCheckpointBuilder.canonicalViews(checkpoint.views) else { return false }; let input = OfflineContinuityCheckpointInput(contractCommit: checkpoint.contractCommit, createdAt: checkpoint.createdAt, sources: checkpoint.sources, payloads: checkpoint.payloads, views: checkpoint.views); return (try? OfflineContinuityCheckpointBuilder.validate(input, now: now)) != nil && (try? OfflineContinuityHash.checkpoint(input)) == checkpoint.canonicalDigest && OfflineContinuityHash.isHex(checkpoint.canonicalDigest) }
 private static func validIntent(_ intent: OfflineContinuityLocalIntent, _ checkpoint: OfflineContinuityCheckpoint, _ now: Date) -> Bool { guard OfflineContinuityCheckpointBuilder.finite(intent.createdAt), intent.createdAt <= now, intent.checkpointDigest == checkpoint.canonicalDigest, OfflineContinuityCheckpointBuilder.token(intent.viewID), OfflineContinuityCheckpointBuilder.token(intent.targetID), let view = checkpoint.views.first(where: { $0.viewID == intent.viewID }), view.payloads.flatMap(\.values).contains(where: { $0.exactTargetID == intent.targetID }) else { return false }; switch intent.kind { case .createDraft: return intent.correctionOf == nil && content(intent.content); case .editDraft: return intent.correctionOf != nil && content(intent.content); case .discardDraft: return intent.correctionOf != nil && intent.content == "discard" } }
 private static func transition(_ intent: OfflineContinuityLocalIntent, _ queue: [OfflineContinuityLocalIntent]) -> Bool { if intent.kind == .createDraft { return !queue.contains { $0.targetID == intent.targetID && $0.viewID == intent.viewID && $0.checkpointDigest == intent.checkpointDigest } }; guard let previous = queue.first(where: { $0.id == intent.correctionOf }) else { return false }; return previous.targetID == intent.targetID && previous.viewID == intent.viewID && previous.checkpointDigest == intent.checkpointDigest }
 private static func invalidatedKey(viewID: String, targetID: String) -> OfflineContinuityViewTarget { .init(viewID: viewID, targetID: targetID) }
 private static func retire(_ state: inout OfflineState) -> Bool { let additions = state.receipts.map { OfflineContinuityRetiredIntent(id: $0.id, digest: $0.digest) }; return state.retired.count + additions.count <= maxRetired && Set(state.retired.map(\.id)).isDisjoint(with: Set(additions.map(\.id))) ? { state.retired.append(contentsOf: additions); return true }() : false }
 private static func valid(_ state: OfflineState, now: Date) -> Bool { guard OfflineContinuityCheckpointBuilder.finite(now), state.receiptEpoch >= 0 else { return false }; guard let checkpoint = state.checkpoint else { return state.queue.isEmpty && state.receipts.isEmpty && state.retired.isEmpty && state.invalidated.isEmpty && !state.checkpointRevoked }; let invalidationsAreValid = state.invalidated.allSatisfy { value in OfflineContinuityCheckpointBuilder.token(value.viewID) && OfflineContinuityCheckpointBuilder.token(value.targetID) && checkpoint.views.first(where: { $0.viewID == value.viewID })?.payloads.flatMap(\.values).contains(where: { $0.exactTargetID == value.targetID }) == true }; guard checkpointValid(checkpoint, now: now), state.queue.count <= maxQueue, state.receipts.count <= maxReceipts, state.retired.count <= maxRetired, state.invalidated.count <= maxInvalidations, invalidationsAreValid, state.receipts.map(\.sequence) == Array(0..<state.receipts.count), Set(state.receipts.map(\.id)).count == state.receipts.count, Set(state.retired.map(\.id)).count == state.retired.count, Set(state.receipts.map(\.id)).isDisjoint(with: Set(state.retired.map(\.id))), state.retired.allSatisfy({ OfflineContinuityHash.isHex($0.digest) }) else { return false }; if state.checkpointRevoked { return state.queue.isEmpty && state.receipts.isEmpty && state.invalidated.isEmpty }; var active: [OfflineContinuityLocalIntent] = []; for receipt in state.receipts { let intent = receipt.intent; guard intent.receiptEpoch == state.receiptEpoch, validIntent(intent, checkpoint, now), receipt.digest == OfflineContinuityHash.intent(intent), receipt.outcome == (intent.kind == .createDraft ? .queued : .superseded), transition(intent, active) else { return false }; switch intent.kind { case .createDraft: active.append(intent); case .editDraft: active.removeAll { $0.id == intent.correctionOf }; active.append(intent); case .discardDraft: active.removeAll { $0.id == intent.correctionOf } } }; active.removeAll { state.invalidated.contains(invalidatedKey(viewID: $0.viewID, targetID: $0.targetID)) }; return active.sorted { $0.id.uuidString < $1.id.uuidString } == state.queue.sorted { $0.id.uuidString < $1.id.uuidString } }
 private static func content(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 4096 && value.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 && $0.properties.generalCategory != .format } }
}
#if DEBUG
enum OfflineContinuityFixtureCorruptor {
 /// Produces syntactically valid, correctly authenticated bytes with a structurally
 /// invalid state. Open must reject this after HMAC validation.
 static func writeMalformedState(url: URL, seal: OfflineContinuityPersistenceSeal) throws {
  let invalid = OfflinePersistedState(checkpoint: nil, queue: [.init(id: UUID(), kind: .createDraft, checkpointDigest: String(repeating: "a", count: 64), targetID: "target", content: "draft", correctionOf: nil, createdAt: .now)], receipts: [], retired: [], invalidated: [], checkpointRevoked: false, receiptEpoch: 0)
  let raw = try JSONEncoder.canonical.encode(OfflineAuthenticatedEnvelopePayload(schema: 1, state: invalid))
  let tag = Data(HMAC<SHA256>.authenticationCode(for: raw, using: seal.key)).base64EncodedString()
  let bytes = try JSONEncoder.canonical.encode(OfflineEnvelope(schema: 1, tag: tag, state: invalid))
  try bytes.write(to: url, options: .atomic)
 }
 static func substituteSchema(url: URL, seal: OfflineContinuityPersistenceSeal) throws {
  let data = try Data(contentsOf: url); let envelope = try JSONDecoder().decode(OfflineEnvelope.self, from: data)
  let bytes = try JSONEncoder.canonical.encode(OfflineEnvelope(schema: 3, tag: envelope.tag, state: envelope.state))
  try bytes.write(to: url, options: .atomic)
 }
}
#endif
#if !DEBUG
private enum OfflineContinuityFixturePersistenceFailure { static let enabled = false }
#endif
struct OfflineContinuityReconnectSource:Sendable { let accountID,sourceID,scopeID,snapshotID,sourceVersion,evidenceVersion:String;let permission:OfflineContinuityPermission;let coverage:OfflineContinuityCoverage;let changedTargets:Set<String>;let observedAt,expiresAt:Date;init(accountID:String,sourceID:String,scopeID:String,snapshotID:String,sourceVersion:String,evidenceVersion:String,permission:OfflineContinuityPermission,coverage:OfflineContinuityCoverage,changedTargets:Set<String>,observedAt:Date,expiresAt:Date){self.accountID = accountID;self.sourceID = sourceID;self.scopeID = scopeID;self.snapshotID = snapshotID;self.sourceVersion = sourceVersion;self.evidenceVersion = evidenceVersion;self.permission = permission;self.coverage = coverage;self.changedTargets = changedTargets;self.observedAt = observedAt;self.expiresAt = expiresAt} }
struct OfflineContinuitySourceIdentity: Hashable, Sendable { let accountID, sourceID, scopeID: String }
struct OfflineContinuityReconnectTarget: Hashable, Sendable { let viewID, targetID: String }
enum OfflineContinuityInvalidation:String,CaseIterable,Hashable,Sendable { case deterministicRetrieval,semanticRepresentation,cache,snippet,count,route,notification,widget,liveActivity,appIntent }
enum OfflineContinuityReconnectResult:Sendable { case unchanged;case sourcesLost(identities:Set<OfflineContinuitySourceIdentity>,targets:Set<OfflineContinuityReconnectTarget>,conflictingLocalTargets:Set<OfflineContinuityReconnectTarget>,invalidations:Set<OfflineContinuityInvalidation>);case changed(targets:Set<OfflineContinuityReconnectTarget>,invalidations:Set<OfflineContinuityInvalidation>);case conflict(targets:Set<OfflineContinuityReconnectTarget>,invalidations:Set<OfflineContinuityInvalidation>);case rejected }
private enum OfflineContinuityReconnectComparator {
 static func compare(checkpoint:OfflineContinuityCheckpoint,upstream:[OfflineContinuityReconnectSource],validatedLocalIntents:[OfflineContinuityLocalIntent],now:Date)->OfflineContinuityReconnectResult {
  guard OfflineContinuityStore.checkpointValid(checkpoint, now: now), OfflineContinuityCheckpointBuilder.finite(now) else{return .rejected}
  let old=Dictionary(uniqueKeysWithValues:checkpoint.sources.map{(OfflineContinuityCheckpointBuilder.key($0),$0)})
  guard old.count == checkpoint.sources.count, Set(upstream.map{OfflineContinuityCheckpointBuilder.tuple($0.accountID,$0.sourceID,$0.scopeID)}).count == upstream.count else{return .rejected}
  let received=Dictionary(uniqueKeysWithValues:upstream.map{(OfflineContinuityCheckpointBuilder.tuple($0.accountID,$0.sourceID,$0.scopeID),$0)})
  guard received.keys.allSatisfy(old.keys.contains) else { return .rejected }
  func affected(_ key: String, changedIDs: Set<String>? = nil) -> Set<OfflineContinuityReconnectTarget> {
   Set(checkpoint.views.flatMap { view in view.payloads.flatMap(\.values).filter { OfflineContinuityCheckpointBuilder.key($0.provenance) == key && (changedIDs == nil || changedIDs!.contains($0.exactTargetID)) }.map { .init(viewID: view.viewID, targetID: $0.exactTargetID) } })
  }
  var changed=Set<OfflineContinuityReconnectTarget>(); var lost=Set<OfflineContinuitySourceIdentity>()
  for (k, p) in old {
   guard let u = received[k] else { lost.insert(.init(accountID:p.accountID,sourceID:p.sourceID,scopeID:p.scopeID)); changed.formUnion(affected(k)); continue }
   guard [u.accountID,u.sourceID,u.scopeID,u.snapshotID,u.sourceVersion,u.evidenceVersion].allSatisfy(OfflineContinuityCheckpointBuilder.token),u.changedTargets.allSatisfy(OfflineContinuityCheckpointBuilder.token),OfflineContinuityCheckpointBuilder.finite(u.observedAt),OfflineContinuityCheckpointBuilder.finite(u.expiresAt),u.observedAt <= now,u.observedAt <= u.expiresAt else{return .rejected}
   let known = Set(affected(k).map(\.targetID)); guard u.changedTargets.isSubset(of: known) else{return .rejected}
   let delta=p.snapshotID != u.snapshotID || p.sourceVersion != u.sourceVersion || p.evidenceVersion != u.evidenceVersion || p.permission != u.permission || p.coverage != u.coverage || p.observedAt != u.observedAt || p.expiresAt != u.expiresAt
   if u.permission != .authorized || u.coverage != .complete || u.expiresAt <= now {lost.insert(.init(accountID:u.accountID,sourceID:u.sourceID,scopeID:u.scopeID));changed.formUnion(affected(k));changed.formUnion(affected(k, changedIDs:u.changedTargets))}
   else if delta {changed.formUnion(affected(k));changed.formUnion(affected(k, changedIDs:u.changedTargets))}
  }
  guard !changed.isEmpty else{return .unchanged}; let invalidations=Set(OfflineContinuityInvalidation.allCases)
  let valid=validatedLocalIntents.filter { intent in intent.checkpointDigest == checkpoint.canonicalDigest && OfflineContinuityHash.isHex(intent.checkpointDigest) && checkpoint.views.contains(where: { $0.viewID == intent.viewID && $0.payloads.flatMap(\.values).contains(where: { $0.exactTargetID == intent.targetID }) }) }
  let conflicts = Set(valid.map { OfflineContinuityReconnectTarget(viewID: $0.viewID, targetID: $0.targetID) }).intersection(changed)
  if !lost.isEmpty{return .sourcesLost(identities:lost,targets:changed,conflictingLocalTargets:conflicts,invalidations:invalidations)}
  return conflicts.isEmpty ? .changed(targets:changed,invalidations:invalidations) : .conflict(targets:changed,invalidations:invalidations)
 }
}
#if DEBUG
enum OfflineContinuityFixtureReconnect {
 static func compare(checkpoint: OfflineContinuityCheckpoint, upstream: [OfflineContinuityReconnectSource], intents: [OfflineContinuityLocalIntent], now: Date) -> OfflineContinuityReconnectResult { OfflineContinuityReconnectComparator.compare(checkpoint: checkpoint, upstream: upstream, validatedLocalIntents: intents, now: now) }
}
#endif
