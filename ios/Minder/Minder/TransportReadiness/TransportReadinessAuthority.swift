import CryptoKit
import Darwin
import Foundation

/// Provider-neutral, feature-off TD-62 values. A draft is never authority.
enum TransportMode: String, Codable, CaseIterable, Sendable { case drive, transit, walk, cycle, ride, manual }
enum TransportRouteState: String, Codable, Sendable { case available, noRoute, inaccessible, unsupported, manual, unknown }
enum TransportRouteLegKind: String, Codable, CaseIterable, Sendable { case drive, transit, walk, cycle, ride, parking, rentalPickup, terminalTransfer, manual, unknown }
enum TransportDeadline: String, Codable, Sendable { case airportArrival, connectionArrival }
enum TransportAllowanceKind: String, Codable, CaseIterable, Sendable { case parkingOrDropOff, rentalPickup, terminalTransfer, security, checkInOrBagDrop, personalBuffer, connectionBuffer }
enum TransportMilestone: String, Codable, CaseIterable, Sendable { case airportArrival, checkInOrBagDrop, securityComplete, boarding, connectionTransfer, connectionPickup, connectionCheckIn, connectionBoarding }
nonisolated struct TransportPlace: Codable, Hashable, Sendable { let opaqueID: String; let label: String; let timeZoneID: String }
enum TransportMobilityConstraint: String, Codable, CaseIterable, Sendable { case stepFree, limitedWalking, wheelchairSpace }
enum TransportAccessibilityConstraint: String, Codable, CaseIterable, Sendable { case elevator, accessibleEntrance, audibleGuidance }
enum TransportVehicleConstraint: String, Codable, CaseIterable, Sendable { case personalVehicle, rentalVehicle, noVehicle }
enum TransportBaggageConstraint: String, Codable, CaseIterable, Sendable { case carryOnOnly, checkedBag, mobilityEquipment }
enum TransportConstraintDisposition: String, Codable, Sendable { case applied, unsupported, manual }
struct TransportConstraints: Codable, Equatable, Sendable {
    let mobility: Set<TransportMobilityConstraint>; let accessibility: Set<TransportAccessibilityConstraint>; let vehicle: Set<TransportVehicleConstraint>; let baggage: Set<TransportBaggageConstraint>
    var digest: String {
        // Tagged length-prefixed fields avoid delimiter collisions and keep Set order deterministic.
        let groups = [("mobility", mobility.map(\.rawValue)), ("accessibility", accessibility.map(\.rawValue)), ("vehicle", vehicle.map(\.rawValue)), ("baggage", baggage.map(\.rawValue))]
        let value = groups.map { name, values in "\(name.utf8.count):\(name)" + values.sorted().map { "\($0.utf8.count):\($0)" }.joined() }.joined()
        return SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
struct TransportRouteEvidence: Codable, Equatable, Sendable { let snapshotID: String; let sourceID: String; let sourceVersion: String; let legID: String; let mode: TransportRouteLegKind; let originID: String; let destinationID: String; let constraintDigest: String; let constraintDisposition: TransportConstraintDisposition; let observedAt: Date; let issuedAt: Date; let freshThrough: Date; let expiresAt: Date; let state: TransportRouteState }
struct TransportRouteLeg: Codable, Equatable, Sendable { let id: String; let kind: TransportRouteLegKind; let origin: TransportPlace; let destination: TransportPlace; let duration: TimeInterval?; let evidence: TransportRouteEvidence }
struct TransportAllowanceEvidence: Codable, Equatable, Sendable { let snapshotID: String; let sourceID: String; let sourceVersion: String; let requestID: String; let routeDigest: String; let targetMilestone: TransportMilestone; let targetAt: Date; let allowanceID: String; let kind: TransportAllowanceKind; let deadline: TransportDeadline; let routeLegID: String?; let targetTimeZoneID: String; let observedAt: Date; let issuedAt: Date; let freshThrough: Date; let expiresAt: Date }
struct TransportReviewedAllowance: Codable, Equatable, Sendable { let id: String; let kind: TransportAllowanceKind; let deadline: TransportDeadline; let order: Int; let duration: TimeInterval; let evidence: TransportAllowanceEvidence }
struct TransportAirportMilestones: Codable, Equatable, Sendable { let timeZoneID: String; let airportArrivalAt: Date; let checkInDeadlineAt: Date; let securityCompleteAt: Date; let boardingAt: Date; let departureAt: Date }
struct TransportConnectionMilestones: Codable, Equatable, Sendable { let timeZoneID: String; let arrivalAt: Date; let transferCompleteAt: Date; let pickupCompleteAt: Date; let checkInDeadlineAt: Date; let boardingAt: Date; let departureAt: Date }
struct TransportReadinessDraft: Codable, Equatable, Sendable { static let version = 3; let version: Int; let requestID: String; let correctionOfRequestID: String?; let selectedMode: TransportMode; let origin: TransportPlace; let destination: TransportPlace; let constraints: TransportConstraints; let legs: [TransportRouteLeg]; let allowances: [TransportReviewedAllowance]; let airport: TransportAirportMilestones?; let connection: TransportConnectionMilestones?; let generatedAt: Date; let expiresAt: Date }
protocol TransportReadinessClock: Sendable { func now() -> Date }
struct TransportReadinessSystemClock: TransportReadinessClock { func now() -> Date { .now } }

/// This has no Codable or public initializer. In Release there is no issuer.
/// A review receipt is scoped to one mutable ledger epoch.  Compacting a ledger
/// invalidates old receipts, which prevents an evicted request from being replayed
/// when an identifier is reused later.
struct TransportReadinessReviewedReceipt: Equatable, Sendable { fileprivate let draftDigest: String; fileprivate let reviewToken: UUID; fileprivate let authorityToken: UUID; fileprivate let ledgerEpoch: Int; fileprivate let reviewedAt: Date }
struct TransportReadinessSnapshot: Codable, Equatable, Sendable { let requestID: String; let correctionOfRequestID: String?; let mode: TransportMode; let constraints: TransportConstraints; let legs: [TransportRouteLeg]; let allowances: [TransportReviewedAllowance]; let airport: TransportAirportMilestones?; let connection: TransportConnectionMilestones?; let deadline: TransportDeadline?; let controllingMilestone: TransportMilestone?; let leaveBy: Date?; let generatedAt: Date; let reviewedAt: Date; let expiresAt: Date; let draftDigest: String; fileprivate let authorityToken: UUID; fileprivate let ledgerEpoch: Int; fileprivate let lineageBase: String; fileprivate let ancestry: String
    init(requestID: String, correctionOfRequestID: String?, mode: TransportMode, constraints: TransportConstraints, legs: [TransportRouteLeg], allowances: [TransportReviewedAllowance], airport: TransportAirportMilestones?, connection: TransportConnectionMilestones?, deadline: TransportDeadline?, controllingMilestone: TransportMilestone?, leaveBy: Date?, generatedAt: Date, reviewedAt: Date, expiresAt: Date, draftDigest: String, authorityToken: UUID, ledgerEpoch: Int = 0, lineageBase: String = "", ancestry: String = "") { self.requestID = requestID; self.correctionOfRequestID = correctionOfRequestID; self.mode = mode; self.constraints = constraints; self.legs = legs; self.allowances = allowances; self.airport = airport; self.connection = connection; self.deadline = deadline; self.controllingMilestone = controllingMilestone; self.leaveBy = leaveBy; self.generatedAt = generatedAt; self.reviewedAt = reviewedAt; self.expiresAt = expiresAt; self.draftDigest = draftDigest; self.authorityToken = authorityToken; self.ledgerEpoch = ledgerEpoch; self.lineageBase = lineageBase; self.ancestry = ancestry }
}

/// Reference state is shared by copies and intentionally non-Codable. Neither
/// replay records nor its unguessable authority token can be caller-decoded.
final class TransportReadinessLedger: @unchecked Sendable { fileprivate let lock = NSLock(); fileprivate let authorityToken: UUID; fileprivate var epoch: Int; fileprivate var usedReviewTokens: Set<UUID> = []; fileprivate var digests: [String: String] = [:]; fileprivate var snapshots: [String: TransportReadinessSnapshot] = [:]; fileprivate var activeHeads: Set<String> = []; fileprivate var lineageCheckpoints: [String: String] = [:]; init(authorityToken: UUID = UUID(), epoch: Int = 0) { self.authorityToken = authorityToken; self.epoch = epoch } }
enum TransportReadinessRejection: Equatable, Sendable { case unreviewedDraft, consumedReviewReceipt, malformed, expired, staleEvidence, noRoute, inaccessible, unsupported, invalidLegBinding, discontinuousRoute, invalidAllowanceBinding, constraintsNotApplied, conflictingConstraints, missingPrimaryMode, invalidAirportOrder, invalidConnectionOrder, invalidCorrection, replayCollision }
enum TransportReadinessOutcome: Equatable, Sendable { case accepted(TransportReadinessSnapshot), replay(TransportReadinessSnapshot), rejected(TransportReadinessRejection) }

enum TransportReadinessAuthority {
    static func review(_ draft: TransportReadinessDraft, receipt: TransportReadinessReviewedReceipt?, into ledger: TransportReadinessLedger, clock: TransportReadinessClock, retry: Bool = false) -> TransportReadinessOutcome {
        reviewAt(draft, receipt: receipt, into: ledger, now: clock.now(), retry: retry)
    }
    #if DEBUG
    /// Fixture-only compatibility path. Production callers must supply the
    /// authority clock rather than selecting the time at review.
    static func review(_ draft: TransportReadinessDraft, receipt: TransportReadinessReviewedReceipt?, into ledger: TransportReadinessLedger, now: Date, retry: Bool = false) -> TransportReadinessOutcome {
        reviewAt(draft, receipt: receipt, into: ledger, now: now, retry: retry)
    }
    #endif
    private static func reviewAt(_ draft: TransportReadinessDraft, receipt: TransportReadinessReviewedReceipt?, into ledger: TransportReadinessLedger, now: Date, retry: Bool = false) -> TransportReadinessOutcome {
        let digest = canonicalDigest(draft)
        guard validDate(now), let receipt, receipt.draftDigest == digest, receipt.authorityToken == ledger.authorityToken, receipt.ledgerEpoch == ledger.epoch, validDate(receipt.reviewedAt), receipt.reviewedAt <= now else { return .rejected(.unreviewedDraft) }
        ledger.lock.lock(); defer { ledger.lock.unlock() }
        if let old = ledger.digests[draft.requestID] { guard retry, old == digest, let snapshot = ledger.snapshots[draft.requestID], verifies(snapshot, ledger) else { return .rejected(.replayCollision) }; return .replay(snapshot) }
        guard !ledger.usedReviewTokens.contains(receipt.reviewToken) else { return .rejected(.consumedReviewReceipt) }
        if let prior = draft.correctionOfRequestID, (!ledger.activeHeads.contains(prior) || ledger.snapshots[prior].map({ verifies($0, ledger) }) != true) { return .rejected(.invalidCorrection) }
        if let rejection = validate(draft, ledger: ledger, now: now) { return .rejected(rejection) }
        ledger.usedReviewTokens.insert(receipt.reviewToken)
        let candidate = deadline(for: draft)
        let routeIsFullyKnown = draft.legs.allSatisfy { $0.duration != nil }
        let duration = routeIsFullyKnown ? aggregateDuration(draft.legs.compactMap(\.duration) + [preDepartureAllowanceDuration(in: draft)]) : nil
        guard !routeIsFullyKnown || duration != nil else { return .rejected(.malformed) }
        let lineageBase = lineageBase(for: draft, ledger: ledger)
        let ancestry = ancestryProof(base: lineageBase, correctionOfRequestID: draft.correctionOfRequestID, digest: digest)
        let snapshot = TransportReadinessSnapshot(requestID: draft.requestID, correctionOfRequestID: draft.correctionOfRequestID, mode: draft.selectedMode, constraints: draft.constraints, legs: draft.legs, allowances: draft.allowances, airport: draft.airport, connection: draft.connection, deadline: candidate?.deadline, controllingMilestone: candidate?.milestone, leaveBy: duration.flatMap { total in candidate.map { $0.safeAt.addingTimeInterval(-total) } }, generatedAt: draft.generatedAt, reviewedAt: receipt.reviewedAt, expiresAt: draft.expiresAt, draftDigest: digest, authorityToken: ledger.authorityToken, ledgerEpoch: ledger.epoch, lineageBase: lineageBase, ancestry: ancestry)
        if let prior = draft.correctionOfRequestID { ledger.activeHeads.remove(prior); ledger.lineageCheckpoints.removeValue(forKey: prior) }
        ledger.digests[draft.requestID] = digest; ledger.snapshots[draft.requestID] = snapshot; ledger.activeHeads.insert(draft.requestID)
        ledger.lineageCheckpoints[draft.requestID] = ancestry
        return .accepted(snapshot)
    }
    static func usable(_ snapshot: TransportReadinessSnapshot, in ledger: TransportReadinessLedger, clock: TransportReadinessClock) -> Bool { usableAt(snapshot, in: ledger, now: clock.now()) }
    #if DEBUG
    static func usable(_ snapshot: TransportReadinessSnapshot, in ledger: TransportReadinessLedger, at now: Date) -> Bool { usableAt(snapshot, in: ledger, now: now) }
    #endif
    private static func usableAt(_ snapshot: TransportReadinessSnapshot, in ledger: TransportReadinessLedger, now: Date) -> Bool { ledger.lock.lock(); defer { ledger.lock.unlock() }; return ledger.snapshots[snapshot.requestID] == snapshot && ledger.activeHeads.contains(snapshot.requestID) && verifies(snapshot, ledger) && snapshot.generatedAt <= now && snapshot.expiresAt > now && rederives(snapshot, ledger: ledger, now: now) }
    static func canonicalDigest(_ draft: TransportReadinessDraft) -> String { let data = (try? JSONEncoder.sorted.encode(draft)) ?? Data(); return SHA256.hash(data: Data("td62-v2:\(data.count):".utf8) + data).map { String(format: "%02x", $0) }.joined() }
    private static func validate(_ draft: TransportReadinessDraft, ledger: TransportReadinessLedger, now: Date) -> TransportReadinessRejection? {
        guard valid(draft.constraints) else { return .conflictingConstraints }
        guard draft.version == TransportReadinessDraft.version, bounded(draft.requestID), draft.correctionOfRequestID.map(bounded) ?? true, valid(draft.origin), valid(draft.destination), draft.origin != draft.destination, validDate(draft.generatedAt), validDate(draft.expiresAt), draft.generatedAt <= now, draft.expiresAt > now, draft.expiresAt > draft.generatedAt, draft.expiresAt.timeIntervalSince(draft.generatedAt) <= maxHorizon, !draft.legs.isEmpty, draft.legs.count <= maxLegs, Set(draft.legs.map(\.id)).count == draft.legs.count, draft.legs.allSatisfy(valid), aggregateDuration(draft.legs.compactMap(\.duration)) != nil else { return .malformed }
        guard draft.legs.first?.origin == draft.origin, draft.legs.last?.destination == draft.destination, zip(draft.legs, draft.legs.dropFirst()).allSatisfy({ $0.0.destination == $0.1.origin }) else { return .discontinuousRoute }
        guard draft.allowances.count <= maxAllowances, Set(draft.allowances.map(\.id)).count == draft.allowances.count, Set(draft.allowances.map(\.order)).count == draft.allowances.count, Set(draft.allowances.map { "\($0.evidence.targetMilestone.rawValue)|\($0.kind.rawValue)|\($0.evidence.routeLegID ?? "global")" }).count == draft.allowances.count, draft.allowances.allSatisfy({ valid($0, now: now) }), aggregateDuration(draft.allowances.map(\.duration)) != nil else { return .invalidAllowanceBinding }
        let routeDigest = canonicalRouteDigest(draft.legs)
        guard draft.allowances.allSatisfy({ allowance in
            let binding = milestoneBinding(allowance.evidence.targetMilestone, in: draft)
            return allowance.evidence.requestID == draft.requestID && allowance.evidence.routeDigest == routeDigest && allowance.deadline == deadlineKind(for: allowance.evidence.targetMilestone) && binding.map { $0.0 == allowance.evidence.targetAt && $0.1 == allowance.evidence.targetTimeZoneID } == true && routeLegBinding(allowance, legs: draft.legs) && allowedKinds(for: allowance.evidence.targetMilestone).contains(allowance.kind)
        }) else { return .invalidAllowanceBinding }
        let primary: TransportRouteLegKind = switch draft.selectedMode { case .drive: .drive; case .transit: .transit; case .walk: .walk; case .cycle: .cycle; case .ride: .ride; case .manual: .manual }; guard draft.legs.contains(where: { $0.kind == primary }) else { return .missingPrimaryMode }
        if let correction = draft.correctionOfRequestID, correction == draft.requestID { return .invalidCorrection }
        for leg in draft.legs { if leg.evidence.state == .noRoute { return .noRoute }; if leg.evidence.state == .inaccessible { return .inaccessible }; if leg.evidence.state == .unsupported { guard leg.evidence.constraintDisposition == .unsupported else { return .invalidLegBinding }; return .unsupported }; if leg.evidence.observedAt > now || leg.evidence.issuedAt > now || leg.evidence.freshThrough <= now { return .staleEvidence }; if leg.evidence.expiresAt <= now || leg.evidence.expiresAt < leg.evidence.freshThrough || leg.evidence.expiresAt.timeIntervalSince(leg.evidence.observedAt) > maxHorizon { return .expired }; if leg.kind == .manual || leg.kind == .unknown { guard (leg.evidence.state == .manual || leg.evidence.state == .unknown), leg.evidence.constraintDisposition == .manual, leg.duration == nil else { return .invalidLegBinding } } else { guard leg.evidence.constraintDigest == draft.constraints.digest, leg.evidence.constraintDisposition == .applied else { return .constraintsNotApplied }; guard leg.evidence.state == .available, leg.duration.map(validDuration) == true else { return .invalidLegBinding } } }
        if let a = draft.airport, !(validAirport(a) && a.airportArrivalAt <= a.checkInDeadlineAt && a.checkInDeadlineAt <= a.securityCompleteAt && a.securityCompleteAt <= a.boardingAt && a.boardingAt <= a.departureAt) { return .invalidAirportOrder }
        if let c = draft.connection, !(validConnection(c) && c.arrivalAt <= c.transferCompleteAt && c.transferCompleteAt <= c.pickupCompleteAt && c.pickupCompleteAt <= c.checkInDeadlineAt && c.checkInDeadlineAt <= c.boardingAt && c.boardingAt <= c.departureAt) { return .invalidConnectionOrder }
        return draft.airport != nil || draft.connection != nil || draft.selectedMode == .manual ? nil : .malformed
    }
    private struct Candidate { let deadline: TransportDeadline; let milestone: TransportMilestone; let safeAt: Date }
    private static func deadline(for draft: TransportReadinessDraft) -> Candidate? { TransportMilestone.allCases.compactMap { milestone in milestoneBinding(milestone, in: draft).flatMap { binding in let safe = binding.0.addingTimeInterval(-candidateAllowanceDuration(for: milestone, in: draft)); return validDate(safe) ? Candidate(deadline: deadlineKind(for: milestone), milestone: milestone, safeAt: safe) : nil } }.min { $0.safeAt < $1.safeAt } }
    private static func candidateAllowanceDuration(for milestone: TransportMilestone, in draft: TransportReadinessDraft) -> TimeInterval { draft.allowances.filter { $0.evidence.targetMilestone == milestone && candidateKinds(for: milestone).contains($0.kind) }.reduce(0) { $0 + $1.duration } }
    private static func preDepartureAllowanceDuration(in draft: TransportReadinessDraft) -> TimeInterval { draft.allowances.filter { preDepartureKinds.contains($0.kind) }.reduce(0) { $0 + $1.duration } }
    private static let preDepartureKinds: Set<TransportAllowanceKind> = [.parkingOrDropOff, .rentalPickup, .personalBuffer]
    private static func candidateKinds(for milestone: TransportMilestone) -> Set<TransportAllowanceKind> { switch milestone { case .airportArrival: []; case .checkInOrBagDrop: [.checkInOrBagDrop]; case .securityComplete, .boarding: [.security,.terminalTransfer]; case .connectionTransfer, .connectionPickup: [.connectionBuffer]; case .connectionCheckIn: [.connectionBuffer,.checkInOrBagDrop]; case .connectionBoarding: [.connectionBuffer,.security,.terminalTransfer] } }
    private static func allowedKinds(for milestone: TransportMilestone) -> Set<TransportAllowanceKind> { switch milestone { case .airportArrival: preDepartureKinds; case .checkInOrBagDrop, .securityComplete, .boarding, .connectionTransfer, .connectionPickup, .connectionCheckIn, .connectionBoarding: candidateKinds(for: milestone) } }
    private static func deadlineKind(for milestone: TransportMilestone) -> TransportDeadline { switch milestone { case .airportArrival, .checkInOrBagDrop, .securityComplete, .boarding: .airportArrival; case .connectionTransfer, .connectionPickup, .connectionCheckIn, .connectionBoarding: .connectionArrival } }
    private static func milestoneBinding(_ milestone: TransportMilestone, in draft: TransportReadinessDraft) -> (Date, String)? { if let a = draft.airport { switch milestone { case .airportArrival: return (a.airportArrivalAt,a.timeZoneID); case .checkInOrBagDrop: return (a.checkInDeadlineAt,a.timeZoneID); case .securityComplete: return (a.securityCompleteAt,a.timeZoneID); case .boarding: return (a.boardingAt,a.timeZoneID); default: break } }; if let c = draft.connection { switch milestone { case .connectionTransfer: return (c.transferCompleteAt,c.timeZoneID); case .connectionPickup: return (c.pickupCompleteAt,c.timeZoneID); case .connectionCheckIn: return (c.checkInDeadlineAt,c.timeZoneID); case .connectionBoarding: return (c.boardingAt,c.timeZoneID); default: break } }; return nil }
    private nonisolated static let maxText = 256; private static let maxLegs = 16; private static let maxAllowances = 16; private nonisolated static let maxDuration: TimeInterval = 172_800; private static let maxHorizon: TimeInterval = 604_800
    private nonisolated static func valid(_ place: TransportPlace) -> Bool { bounded(place.opaqueID) && bounded(place.label) && TimeZone(identifier: place.timeZoneID) != nil }
    private static func valid(_ constraints: TransportConstraints) -> Bool {
        guard constraints.vehicle.count == 1, !(constraints.baggage.contains(.carryOnOnly) && constraints.baggage.contains(.checkedBag)), !(constraints.mobility.contains(.limitedWalking) && constraints.mobility.contains(.wheelchairSpace)) else { return false }
        let values = constraints.mobility.map(\.rawValue) + constraints.accessibility.map(\.rawValue) + constraints.vehicle.map(\.rawValue) + constraints.baggage.map(\.rawValue)
        return values.allSatisfy { bounded($0) }
    }
    private nonisolated static func valid(_ leg: TransportRouteLeg) -> Bool { bounded(leg.id) && valid(leg.origin) && valid(leg.destination) && leg.origin != leg.destination && leg.evidence.legID == leg.id && leg.evidence.mode == leg.kind && leg.evidence.originID == leg.origin.opaqueID && leg.evidence.destinationID == leg.destination.opaqueID && bounded(leg.evidence.snapshotID) && bounded(leg.evidence.sourceID) && bounded(leg.evidence.sourceVersion) && bounded(leg.evidence.originID) && bounded(leg.evidence.destinationID) && bounded(leg.evidence.constraintDigest) && validDate(leg.evidence.observedAt) && validDate(leg.evidence.issuedAt) && validDate(leg.evidence.freshThrough) && validDate(leg.evidence.expiresAt) && leg.evidence.observedAt <= leg.evidence.issuedAt && leg.evidence.issuedAt <= leg.evidence.freshThrough }
    private static func valid(_ allowance: TransportReviewedAllowance, now: Date) -> Bool { bounded(allowance.id) && allowance.order >= 0 && allowance.order < maxAllowances && allowance.duration >= 0 && allowance.duration <= maxDuration && allowance.duration.isFinite && validDate(allowance.evidence.targetAt) && allowance.evidence.allowanceID == allowance.id && allowance.evidence.kind == allowance.kind && allowance.evidence.deadline == allowance.deadline && (allowance.evidence.routeLegID == nil || bounded(allowance.evidence.routeLegID!)) && bounded(allowance.evidence.requestID) && bounded(allowance.evidence.routeDigest) && bounded(allowance.evidence.targetTimeZoneID) && TimeZone(identifier: allowance.evidence.targetTimeZoneID) != nil && bounded(allowance.evidence.snapshotID) && bounded(allowance.evidence.sourceID) && bounded(allowance.evidence.sourceVersion) && validDate(allowance.evidence.observedAt) && validDate(allowance.evidence.issuedAt) && validDate(allowance.evidence.freshThrough) && validDate(allowance.evidence.expiresAt) && allowance.evidence.observedAt <= now && allowance.evidence.issuedAt <= now && allowance.evidence.observedAt <= allowance.evidence.issuedAt && allowance.evidence.freshThrough > now && allowance.evidence.expiresAt >= allowance.evidence.freshThrough && allowance.evidence.expiresAt > now && allowance.evidence.expiresAt.timeIntervalSince(allowance.evidence.observedAt) <= maxHorizon }
    private static func routeLegBinding(_ allowance: TransportReviewedAllowance, legs: [TransportRouteLeg]) -> Bool {
        // A parking/rental/terminal transfer is either a duration-bearing route leg
        // or an allowance. Carrying both references would double count it.
        guard allowance.evidence.routeLegID == nil else { return false }
        let matchingKinds: Set<TransportRouteLegKind> = switch allowance.kind { case .parkingOrDropOff: [.parking]; case .rentalPickup: [.rentalPickup]; case .terminalTransfer: [.terminalTransfer]; default: [] }
        return matchingKinds.isEmpty || !legs.contains { matchingKinds.contains($0.kind) && $0.duration != nil }
    }
    private nonisolated static func validAirport(_ value: TransportAirportMilestones) -> Bool { TimeZone(identifier: value.timeZoneID) != nil && [value.airportArrivalAt,value.checkInDeadlineAt,value.securityCompleteAt,value.boardingAt,value.departureAt].allSatisfy(validDate) }
    private nonisolated static func validConnection(_ value: TransportConnectionMilestones) -> Bool { TimeZone(identifier: value.timeZoneID) != nil && [value.arrivalAt,value.transferCompleteAt,value.pickupCompleteAt,value.checkInDeadlineAt,value.boardingAt,value.departureAt].allSatisfy(validDate) }
    private nonisolated static func validDuration(_ value: TimeInterval) -> Bool { value.isFinite && value > 0 && value <= maxDuration }
    private static func aggregateDuration(_ values: [TimeInterval]) -> TimeInterval? { let total = values.reduce(0, +); return total.isFinite && total <= maxHorizon ? total : nil }
    private nonisolated static func validDate(_ value: Date) -> Bool { value.timeIntervalSinceReferenceDate.isFinite && abs(value.timeIntervalSinceReferenceDate) <= 9_223_372_036 }
    private nonisolated static func bounded(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.utf8.count <= maxText && value.unicodeScalars.allSatisfy { $0.value >= 32 && $0.value != 127 && $0.properties.generalCategory != .format } }
    private static func verifies(_ snapshot: TransportReadinessSnapshot, _ ledger: TransportReadinessLedger) -> Bool { snapshot.authorityToken == ledger.authorityToken && snapshot.ledgerEpoch >= 0 && snapshot.ledgerEpoch <= ledger.epoch && ledger.lineageCheckpoints[snapshot.requestID] == snapshot.ancestry }
    fileprivate static func rederives(_ snapshot: TransportReadinessSnapshot, ledger: TransportReadinessLedger, now: Date) -> Bool {
        let draft = TransportReadinessDraft(version: TransportReadinessDraft.version, requestID: snapshot.requestID, correctionOfRequestID: snapshot.correctionOfRequestID, selectedMode: snapshot.mode, origin: snapshot.legs.first?.origin ?? TransportPlace(opaqueID: "invalid", label: "invalid", timeZoneID: "UTC"), destination: snapshot.legs.last?.destination ?? TransportPlace(opaqueID: "invalid", label: "invalid", timeZoneID: "UTC"), constraints: snapshot.constraints, legs: snapshot.legs, allowances: snapshot.allowances, airport: snapshot.airport, connection: snapshot.connection, generatedAt: snapshot.generatedAt, expiresAt: snapshot.expiresAt)
        guard canonicalDigest(draft) == snapshot.draftDigest, isDigest(snapshot.lineageBase), isDigest(snapshot.ancestry), validate(draft, ledger: ledger, now: now) == nil, snapshot.ancestry == ancestryProof(base: snapshot.lineageBase, correctionOfRequestID: snapshot.correctionOfRequestID, digest: snapshot.draftDigest) else { return false }
        if snapshot.correctionOfRequestID == nil, snapshot.lineageBase != hash("td62.root|\(snapshot.requestID)") { return false }
        let candidate = deadline(for: draft); let known = draft.legs.allSatisfy { $0.duration != nil }; let total = known ? aggregateDuration(draft.legs.compactMap(\.duration) + [preDepartureAllowanceDuration(in: draft)]) : nil
        let expectedLeaveBy = total.flatMap { duration in candidate.map { $0.safeAt.addingTimeInterval(-duration) } }
        return snapshot.deadline == candidate?.deadline && snapshot.controllingMilestone == candidate?.milestone && snapshot.leaveBy == expectedLeaveBy
    }
    private static func lineageBase(for draft: TransportReadinessDraft, ledger: TransportReadinessLedger) -> String { draft.correctionOfRequestID.flatMap { ledger.lineageCheckpoints[$0] } ?? hash("td62.root|\(draft.requestID)") }
    private static func ancestryProof(base: String, correctionOfRequestID: String?, digest: String) -> String { hash("td62.lineage|\(base)|\(correctionOfRequestID ?? "root")|\(digest)") }
    private static func hash(_ value: String) -> String { SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined() }
    fileprivate nonisolated static func isDigest(_ value: String) -> Bool { value.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) } }
    private static func nonEmpty(_ value: String) -> Bool { !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    static func canonicalRouteDigest(_ legs: [TransportRouteLeg]) -> String { let data = (try? JSONEncoder.sorted.encode(legs)) ?? Data(); return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
}
#if DEBUG
enum TransportReadinessFixtureReviewIssuer { static func issue(for draft: TransportReadinessDraft, ledger: TransportReadinessLedger, reviewedAt: Date) -> TransportReadinessReviewedReceipt { .init(draftDigest: TransportReadinessAuthority.canonicalDigest(draft), reviewToken: UUID(), authorityToken: ledger.authorityToken, ledgerEpoch: ledger.epoch, reviewedAt: reviewedAt) } }
#endif
/// Release intentionally has no review-receipt issuer. A later reviewed
/// local-authority producer must supply that capability before TD-62 can accept
/// a draft; the runtime persistence seal below cannot invent one.
/// Sealed, local-only persistence for accepted reviewed snapshots. This is a
/// ledger, not a provider client: it cannot fetch, execute, or write a source.
struct TransportReadinessPersistenceSeal { fileprivate let key: SymmetricKey }
/// The device key only authenticates a local reviewed ledger. It cannot issue a
/// review receipt, calculate a route, or make a source action available.
protocol TransportReadinessPersistenceKeyStore: Sendable {
    func loadOrCreateKey(named: String) -> SymmetricKey?
}

enum TransportReadinessRuntimeAuthority {
    private static let lock = NSLock()
    private static var keyStore: (any TransportReadinessPersistenceKeyStore)?
    private static let keyName = "minder.trusted-day.transport-readiness.v1"

    @discardableResult static func install(keyStore candidate: some TransportReadinessPersistenceKeyStore) -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard keyStore == nil else { return false }
        keyStore = candidate
        return true
    }

    static func persistenceSeal() -> TransportReadinessPersistenceSeal? {
        lock.lock(); defer { lock.unlock() }
        guard let key = keyStore?.loadOrCreateKey(named: keyName) else { return nil }
        return .init(key: key)
    }

    #if DEBUG
    static func resetForFixture() { lock.lock(); defer { lock.unlock() }; keyStore = nil }
    #endif
}
enum TransportReadinessLedgerOpenMode { case create, open }
private struct TransportReadinessPersistedRecord: Codable, Equatable { let snapshot: TransportReadinessSnapshot; let usedReviewToken: UUID? }
private struct TransportReadinessPersistedLedger: Codable, Equatable { let schema, epoch: Int; let authorityToken: UUID; let records: [TransportReadinessPersistedRecord]; let activeHeads: [String]; let lineageCheckpoints: [String: String] }
private struct TransportReadinessSealedLedger: Codable { let tag: String; let ledger: TransportReadinessPersistedLedger }
final class TransportReadinessLedgerStore: @unchecked Sendable {
    private static let schema = 3; private static let maximumRecords = 64
#if DEBUG
    private static let failureLock = NSLock(); private static var failedWrites = Set<String>()
#endif
    private let url: URL; private let seal: TransportReadinessPersistenceSeal; private let lock = NSLock()
    private var epoch = 0; private var authorityToken = UUID(); private var records: [TransportReadinessPersistedRecord] = []; private var activeHeads = Set<String>(); private var lineageCheckpoints: [String: String] = [:]
    init?(url: URL, seal: TransportReadinessPersistenceSeal, mode: TransportReadinessLedgerOpenMode) {
        self.url = url; self.seal = seal
        switch mode {
        case .create: guard Self.withLock(url, { !FileManager.default.fileExists(atPath: url.path) && Self.reserve(url) && persist() }) == true else { return nil }
        case .open: guard Self.withLock(url, { self.restore() }) == true else { return nil }
        }
    }
    #if DEBUG
    /// Fixture-only import for a snapshot already accepted by a ledger. Release
    /// has no import path: durable state must consume a reviewed receipt in `review`.
    func append(_ snapshot: TransportReadinessSnapshot) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) {
            guard restore(), snapshot.reviewedAt >= snapshot.generatedAt, snapshot.expiresAt > snapshot.reviewedAt, !records.contains(where: { $0.snapshot.requestID == snapshot.requestID }), accepts(snapshot, at: snapshot.reviewedAt) else { return false }
            let before = (records, activeHeads, lineageCheckpoints, epoch, authorityToken)
            if records.isEmpty { authorityToken = snapshot.authorityToken }
            if let parent = snapshot.correctionOfRequestID { guard activeHeads.contains(parent), lineageCheckpoints[parent] == snapshot.lineageBase else { return false }; activeHeads.remove(parent); lineageCheckpoints.removeValue(forKey: parent); records.removeAll { $0.snapshot.requestID == parent }; epoch += 1 }
            compactForCapacity(now: snapshot.reviewedAt)
            guard records.count < Self.maximumRecords else { records = before.0; activeHeads = before.1; lineageCheckpoints = before.2; epoch = before.3; authorityToken = before.4; return false }
            records.append(.init(snapshot: snapshot, usedReviewToken: nil)); activeHeads.insert(snapshot.requestID); lineageCheckpoints[snapshot.requestID] = snapshot.ancestry
            guard persist() else { records = before.0; activeHeads = before.1; lineageCheckpoints = before.2; epoch = before.3; authorityToken = before.4; return false }; return true
        } ?? false
    }
    #endif
    /// The only durable review path.  It rebuilds the sealed local ledger while
    /// holding the file lock, validates the current authority clock, then writes
    /// the accepted transition and its consumed receipt atomically.
    func review(_ draft: TransportReadinessDraft, receipt: TransportReadinessReviewedReceipt?, clock: TransportReadinessClock, retry: Bool = false) -> TransportReadinessOutcome {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) {
            guard restore() else { return .rejected(.malformed) }
            let ledger = reconstructedLedger()
            let outcome = TransportReadinessAuthority.review(draft, receipt: receipt, into: ledger, clock: clock, retry: retry)
            guard case let .accepted(snapshot) = outcome, let token = receipt?.reviewToken else { return outcome }
            let before = (records, activeHeads, lineageCheckpoints, epoch, authorityToken)
            if !appendInMemory(snapshot, token: token) { return .rejected(.replayCollision) }
            guard persist() else { records = before.0; activeHeads = before.1; lineageCheckpoints = before.2; epoch = before.3; authorityToken = before.4; return .rejected(.malformed) }
            return outcome
        } ?? .rejected(.malformed)
    }
#if DEBUG
    static func debugFailNextFixtureWrite(_ url: URL) { failureLock.lock(); defer { failureLock.unlock() }; failedWrites.insert(url.path) }
    /// Test-only fault injection. It reseals an internally inconsistent ledger,
    /// proving restore rederives the exact active checkpoint instead of trusting a
    /// digest-shaped ancestry value.
    func debugReplaceFixtureCheckpoint(_ requestID: String, from sourceRequestID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) {
            guard restore(), let source = lineageCheckpoints[sourceRequestID], lineageCheckpoints[requestID] != nil else { return false }
            lineageCheckpoints[requestID] = source
            return persist()
        } ?? false
    }
    func debugRemoveFixtureCheckpoint(_ requestID: String) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) {
            guard restore(), lineageCheckpoints.removeValue(forKey: requestID) != nil else { return false }
            return persist()
        } ?? false
    }
    func debugCompactForFixture(now: Date) -> Bool {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) {
            guard restore() else { return false }
            compactForCapacity(now: now)
            return persist()
        } ?? false
    }
    func fixtureReceipt(for draft: TransportReadinessDraft, reviewedAt: Date) -> TransportReadinessReviewedReceipt? {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) { guard restore() else { return nil }; return TransportReadinessFixtureReviewIssuer.issue(for: draft, ledger: reconstructedLedger(), reviewedAt: reviewedAt) } ?? nil
    }
#endif
    func snapshot(requestID: String, clock: TransportReadinessClock) -> TransportReadinessSnapshot? {
        snapshot(requestID: requestID) { snapshot, ledger in
            TransportReadinessAuthority.usable(snapshot, in: ledger, clock: clock)
        }
    }
#if DEBUG
    func snapshot(requestID: String, now: Date) -> TransportReadinessSnapshot? {
        snapshot(requestID: requestID) { snapshot, ledger in
            TransportReadinessAuthority.usable(snapshot, in: ledger, at: now)
        }
    }
#endif
    private func snapshot(
        requestID: String,
        validate: (TransportReadinessSnapshot, TransportReadinessLedger) -> Bool
    ) -> TransportReadinessSnapshot? {
        lock.lock(); defer { lock.unlock() }
        return Self.withLock(url) { () -> TransportReadinessSnapshot? in
            guard restore(),
                  activeHeads.contains(requestID),
                  let snapshot = records.first(where: { $0.snapshot.requestID == requestID })?.snapshot else {
                return nil
            }
            let ledger = reconstructedLedger()
            return validate(snapshot, ledger) ? snapshot : nil
        } ?? nil
    }
    private func appendInMemory(_ snapshot: TransportReadinessSnapshot, token: UUID?) -> Bool {
        guard !records.contains(where: { $0.snapshot.requestID == snapshot.requestID }) else { return false }
        if let parent = snapshot.correctionOfRequestID { guard activeHeads.contains(parent), lineageCheckpoints[parent] == snapshot.lineageBase else { return false }; activeHeads.remove(parent); lineageCheckpoints.removeValue(forKey: parent); records.removeAll { $0.snapshot.requestID == parent }; epoch += 1 }
        compactForCapacity(now: snapshot.reviewedAt)
        guard records.count < Self.maximumRecords else { return false }
        records.append(.init(snapshot: snapshot, usedReviewToken: token)); activeHeads.insert(snapshot.requestID); lineageCheckpoints[snapshot.requestID] = snapshot.ancestry
        return true
    }
    /// Only expired heads are removable.  Their inactive correction history is
    /// removed with them, then the epoch advances so pre-compaction receipts can
    /// never be replayed into the compacted ledger.
    private func compactForCapacity(now: Date) {
        // A corrected head carries a sealed ancestry checkpoint. Its inactive
        // parents are therefore history, not live capacity, and can leave the
        // bounded store without making the head unrecoverable.
        let inactive = Set(records.map { $0.snapshot.requestID }.filter { !activeHeads.contains($0) })
        if !inactive.isEmpty { records.removeAll { inactive.contains($0.snapshot.requestID) }; inactive.forEach { lineageCheckpoints.removeValue(forKey: $0) }; epoch += 1 }
        let expiredHeads = Set(activeHeads.filter { id in records.first(where: { $0.snapshot.requestID == id }).map { $0.snapshot.expiresAt <= now || $0.snapshot.legs.contains { $0.evidence.freshThrough <= now || $0.evidence.expiresAt <= now } || $0.snapshot.allowances.contains { $0.evidence.freshThrough <= now || $0.evidence.expiresAt <= now } } ?? true })
        guard !expiredHeads.isEmpty else { return }
        var doomed = expiredHeads
        var changed = true
        while changed { changed = false; for record in records where record.snapshot.correctionOfRequestID.map(doomed.contains) == true { if doomed.insert(record.snapshot.requestID).inserted { changed = true } } }
        records.removeAll { doomed.contains($0.snapshot.requestID) }; activeHeads.subtract(doomed); doomed.forEach { lineageCheckpoints.removeValue(forKey: $0) }; epoch += 1
    }
    private func reconstructedLedger() -> TransportReadinessLedger {
        let ledger = TransportReadinessLedger(authorityToken: authorityToken, epoch: epoch)
        ledger.digests = Dictionary(uniqueKeysWithValues: records.map { ($0.snapshot.requestID, $0.snapshot.draftDigest) })
        ledger.snapshots = Dictionary(uniqueKeysWithValues: records.map { ($0.snapshot.requestID, $0.snapshot) })
        ledger.activeHeads = activeHeads; ledger.lineageCheckpoints = lineageCheckpoints; ledger.usedReviewTokens = Set(records.compactMap(\.usedReviewToken))
        return ledger
    }
    private func accepts(_ snapshot: TransportReadinessSnapshot, at now: Date) -> Bool {
        let ledger = TransportReadinessLedger(authorityToken: snapshot.authorityToken, epoch: max(epoch, snapshot.ledgerEpoch))
        ledger.snapshots[snapshot.requestID] = snapshot; ledger.activeHeads.insert(snapshot.requestID); ledger.lineageCheckpoints[snapshot.requestID] = snapshot.ancestry; ledger.digests[snapshot.requestID] = snapshot.draftDigest
        return TransportReadinessAuthority.rederives(snapshot, ledger: ledger, now: now)
    }
    private func persist() -> Bool {
        let ledger = TransportReadinessPersistedLedger(schema: Self.schema, epoch: epoch, authorityToken: authorityToken, records: records.sorted { $0.snapshot.requestID < $1.snapshot.requestID }, activeHeads: activeHeads.sorted(), lineageCheckpoints: lineageCheckpoints)
        guard let raw = try? JSONEncoder.sorted.encode(ledger) else { return false }
        let tag = Data(HMAC<SHA256>.authenticationCode(for: raw, using: seal.key)).base64EncodedString()
        guard let data = try? JSONEncoder.sorted.encode(TransportReadinessSealedLedger(tag: tag, ledger: ledger)) else { return false }
#if DEBUG
        Self.failureLock.lock(); let fail = Self.failedWrites.remove(url.path) != nil; Self.failureLock.unlock()
        if fail { return false }
#endif
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }
    private func restore() -> Bool {
        guard let data = try? Data(contentsOf: url), let sealed = try? JSONDecoder().decode(TransportReadinessSealedLedger.self, from: data), sealed.ledger.schema == Self.schema, sealed.ledger.epoch >= 0, sealed.ledger.records.count <= Self.maximumRecords, Set(sealed.ledger.records.map { $0.snapshot.requestID }).count == sealed.ledger.records.count, Set(sealed.ledger.activeHeads).count == sealed.ledger.activeHeads.count, let raw = try? JSONEncoder.sorted.encode(sealed.ledger), let tag = Data(base64Encoded: sealed.tag), HMAC<SHA256>.isValidAuthenticationCode(tag, authenticating: raw, using: seal.key) else { return false }
        records = sealed.ledger.records; activeHeads = Set(sealed.ledger.activeHeads); lineageCheckpoints = sealed.ledger.lineageCheckpoints; epoch = sealed.ledger.epoch; authorityToken = sealed.ledger.authorityToken
        guard activeHeads.isSubset(of: Set(records.map { $0.snapshot.requestID })), Set(lineageCheckpoints.keys) == activeHeads, lineageCheckpoints.values.allSatisfy(TransportReadinessAuthority.isDigest), activeHeads.allSatisfy({ requestID in records.first(where: { $0.snapshot.requestID == requestID })?.snapshot.ancestry == lineageCheckpoints[requestID] }), records.allSatisfy({ $0.snapshot.reviewedAt >= $0.snapshot.generatedAt && $0.snapshot.expiresAt > $0.snapshot.reviewedAt }), records.allSatisfy({ $0.snapshot.authorityToken == authorityToken }) else { return false }
        let ledger = reconstructedLedger()
        return records.allSatisfy { TransportReadinessAuthority.rederives($0.snapshot, ledger: ledger, now: $0.snapshot.reviewedAt) }
    }
    private static func reserve(_ url: URL) -> Bool { do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true) } catch { return false }; let fd = open(url.path, O_WRONLY | O_CREAT | O_EXCL, S_IRUSR | S_IWUSR); guard fd >= 0 else { return false }; close(fd); return true }
    private static func withLock<T>(_ url: URL, _ body: () -> T) -> T? { let lockURL = url.appendingPathExtension("lock"); do { try FileManager.default.createDirectory(at: lockURL.deletingLastPathComponent(), withIntermediateDirectories: true) } catch { return nil }; let fd = open(lockURL.path, O_RDWR | O_CREAT, S_IRUSR | S_IWUSR); guard fd >= 0, flock(fd, LOCK_EX) == 0 else { if fd >= 0 { close(fd) }; return nil }; defer { flock(fd, LOCK_UN); close(fd) }; return body() }
}
#if DEBUG
enum TransportReadinessFixturePersistenceIssuer { static func issue() -> TransportReadinessPersistenceSeal { .init(key: SymmetricKey(size: .bits256)) } }
#endif
private extension Date { var isFinite: Bool { timeIntervalSinceReferenceDate.isFinite } }
private extension JSONEncoder { static var sorted: JSONEncoder { let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]; return encoder } }
