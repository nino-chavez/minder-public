import CryptoKit
import Foundation
#if canImport(Darwin)
import Darwin
#endif

/// TD-51 is intentionally unavailable to production callers until TD-50 supplies
/// a reviewed, complete snapshot. DEBUG-only issuance keeps fixtures explicit.
struct TrustedDayTimePlacementAuthority: Sendable {
    let digest: Data
    let snapshot: TrustedDayCapacityInput
    let assessment: TrustedDayCapacityAssessment
    fileprivate let policyClock: TrustedDayTimePlacementPolicyClock
}
struct TrustedDayTimePlacementPolicyClock: Sendable {
    private let read: @Sendable () -> Date
    init(now: @escaping @Sendable () -> Date) { read = now }
    func now() -> Date { read() }
    static func fixed(_ value: Date) -> Self { .init(now: { value }) }
}
enum TrustedDayTimePlacementRuntimeAuthority { static func unavailable() -> TrustedDayTimePlacementAuthority? { nil } }
#if DEBUG
enum TrustedDayTimePlacementFixtureAuthorityIssuer {
    static func issue(snapshot: TrustedDayCapacityInput) throws -> TrustedDayTimePlacementAuthority { try issue(snapshot: snapshot, policyClock: .fixed(snapshot.clock.now)) }
    static func issue(snapshot: TrustedDayCapacityInput, policyClock: TrustedDayTimePlacementPolicyClock) throws -> TrustedDayTimePlacementAuthority {
        try snapshot.validate()
        let assessment = try TrustedDayCapacityEngine().evaluate(snapshot)
        guard assessment.state == .feasible, assessment.risks.isEmpty, snapshot.uncoveredIdentityRisks().isEmpty else { throw TrustedDayTimePlacementError.authorityUnavailable }
        return .init(digest: TrustedDayTimePlacementHash.snapshot(snapshot), snapshot: snapshot, assessment: assessment, policyClock: policyClock)
    }
}
#endif

struct TrustedDayTimePlacementInput: Sendable {
    let featureEnabled: Bool; let blockID, reviewID: UUID; let taskIdentity: TrustedDayCapacityTaskIdentity
    let authority: TrustedDayTimePlacementAuthority; let proposedRange: TrustedDayCapacityTimeRange
    let target: TrustedDayTimePlacementTarget; let effect: TrustedDayTimePlacementEffect
    func task() throws -> TrustedDayCapacityTask { guard let value = authority.snapshot.tasks.first(where: { $0.identity == taskIdentity }) else { throw TrustedDayTimePlacementError.taskChanged }; return value }
    func evidence() throws -> TrustedDayTimePlacementEvidence { .init(reviewID: reviewID, task: try task(), snapshotDigest: authority.digest, capacityEvidence: authority.assessment.evidence, day: authority.snapshot.clock.day, timeZoneIdentifier: authority.snapshot.clock.timeZoneIdentifier) }
    /// This is deliberately repeated immediately before every persistence change.
    func validate() throws {
        guard featureEnabled else { throw TrustedDayTimePlacementError.featureDisabled }
        guard target == .minderOwnedPlan, effect == .createOrUpdateLocalPlan else { throw TrustedDayTimePlacementError.externalWriteNotAllowed }
        let now = authority.policyClock.now()
        guard now.timeIntervalSinceReferenceDate.isFinite, now >= authority.snapshot.clock.day.start, now <= authority.snapshot.clock.day.end else { throw TrustedDayTimePlacementError.authorityUnavailable }
        let current = TrustedDayCapacityInput(featureEnabled: authority.snapshot.featureEnabled, clock: .init(now: now, day: authority.snapshot.clock.day, timeZoneIdentifier: authority.snapshot.clock.timeZoneIdentifier), authority: authority.snapshot.authority, tasks: authority.snapshot.tasks, commitments: authority.snapshot.commitments, availableWindows: authority.snapshot.availableWindows, travelAndPreparation: authority.snapshot.travelAndPreparation, boundaries: authority.snapshot.boundaries, unknowns: authority.snapshot.unknowns)
        try current.validate()
        let rechecked = try TrustedDayCapacityEngine().evaluate(current)
        guard authority.digest == TrustedDayTimePlacementHash.snapshot(authority.snapshot), rechecked.state == .feasible, rechecked.risks.isEmpty, current.uncoveredIdentityRisks().isEmpty else { throw TrustedDayTimePlacementError.authorityUnavailable }
        let value = try task(); try value.validate(); try proposedRange.validate()
        guard value.estimate?.duration == proposedRange.duration else { throw TrustedDayTimePlacementError.durationChanged }
        try legal(proposedRange)
    }
    fileprivate func legal(_ range: TrustedDayCapacityTimeRange) throws {
        try range.validate()
        guard range.start >= authority.snapshot.clock.day.start, range.end <= authority.snapshot.clock.day.end else { throw TrustedDayTimePlacementError.outsideAllowedWindow }
        guard authority.snapshot.availableWindows.contains(where: { $0.time.start <= range.start && range.end <= $0.time.end }) else { throw TrustedDayTimePlacementError.outsideAllowedWindow }
        let fixed = authority.snapshot.commitments.map(\.time) + authority.snapshot.travelAndPreparation.map(\.time) + authority.snapshot.boundaries.map(\.time)
        guard !fixed.contains(where: { $0.intersection(with: range) != nil }) else { throw TrustedDayTimePlacementError.fixedConflict }
    }
}
struct TrustedDayTimePlacementEvidence: Equatable, Sendable { let reviewID: UUID; let task: TrustedDayCapacityTask; let snapshotDigest: Data; let capacityEvidence: TrustedDayCapacityEvidence; let day: TrustedDayCapacityTimeRange; let timeZoneIdentifier: String }
enum TrustedDayTimePlacementTarget: String, Equatable, Sendable { case minderOwnedPlan, calendar }
enum TrustedDayTimePlacementEffect: String, Equatable, Sendable { case createOrUpdateLocalPlan }
enum TrustedDayWorkBlockState: String, Equatable, Sendable { case planned, skipped, removed }
struct TrustedDayWorkBlock: Equatable, Sendable { let id: UUID; let task: TrustedDayCapacityTask; var range: TrustedDayCapacityTimeRange; let sourceEvidence: TrustedDayTimePlacementEvidence; let target: TrustedDayTimePlacementTarget; let effect: TrustedDayTimePlacementEffect; var state: TrustedDayWorkBlockState; var locked: Bool; let parentBlockID: UUID? }
enum TrustedDayTimePlacementOperationKind: Equatable, Sendable { case lock, move(TrustedDayCapacityTimeRange), split([TrustedDayCapacityTimeRange]), skip, remove, restore }
/// A mutation token is issued by the sealed ledger for one exact operation and
/// one receipt generation.  A UUID on its own is not authority to change the
/// local plan: after a compaction, old tokens cannot be replayed into the new
/// generation even when a caller retains the UUID.
struct TrustedDayTimePlacementOperation: Equatable, Sendable {
    let id: UUID; let kind: TrustedDayTimePlacementOperationKind
    fileprivate let capability: TD51OperationCapability
}
struct TrustedDayTimePlacementMutation: Equatable, Sendable { let operation: TrustedDayTimePlacementOperation; let before, after: TrustedDayWorkBlock; let createdBlocks: [TrustedDayWorkBlock] }
enum TrustedDayTimePlacementError: Error, Equatable, Sendable { case featureDisabled, authorityUnavailable, taskChanged, evidenceChanged, externalWriteNotAllowed, durationChanged, outsideAllowedWindow, fixedConflict, duplicateConflict, invalidTransition, invalidSplit, replayedOperation, operationCollision, undoUnavailable, corruptLedger, ledgerUnavailable, storeBoundsExceeded }

struct TrustedDayTimePlacementLedgerSeal { fileprivate let key: SymmetricKey }
#if DEBUG
enum TrustedDayTimePlacementFixtureLedgerIssuer {
    static func issue() -> TrustedDayTimePlacementLedgerSeal { .init(key: .init(size: .bits256)) }
    /// Deliberately invalid fixture tokens prove that a decoded or copied
    /// capability cannot cross a generation or extend its own lifetime.
    static func substituteGeneration(_ value: TrustedDayTimePlacementOperation) -> TrustedDayTimePlacementOperation {
        let capability = value.capability
        return .init(id: value.id, kind: value.kind, capability: .init(generation: capability.generation + 1, operationID: capability.operationID, operation: capability.operation, expiresAt: capability.expiresAt, tag: capability.tag))
    }
    static func expire(_ value: TrustedDayTimePlacementOperation) -> TrustedDayTimePlacementOperation {
        let capability = value.capability
        return .init(id: value.id, kind: value.kind, capability: .init(generation: capability.generation, operationID: capability.operationID, operation: capability.operation, expiresAt: 0, tag: capability.tag))
    }
    static func tamperTag(_ value: TrustedDayTimePlacementOperation) -> TrustedDayTimePlacementOperation {
        let capability = value.capability
        return .init(id: value.id, kind: value.kind, capability: .init(generation: capability.generation, operationID: capability.operationID, operation: capability.operation, expiresAt: capability.expiresAt, tag: Data(repeating: 0, count: 32)))
    }
    static func substituteKind(_ value: TrustedDayTimePlacementOperation, _ kind: TrustedDayTimePlacementOperationKind) -> TrustedDayTimePlacementOperation {
        .init(id: value.id, kind: kind, capability: value.capability)
    }
}
#endif

private struct TD51Range: Codable, Equatable { let start, end: Double; nonisolated init(_ r: TrustedDayCapacityTimeRange) { start = r.start.timeIntervalSinceReferenceDate; end = r.end.timeIntervalSinceReferenceDate }; nonisolated func value() -> TrustedDayCapacityTimeRange? { guard start.isFinite, end.isFinite, start < end else { return nil }; return .init(start: .init(timeIntervalSinceReferenceDate: start), end: .init(timeIntervalSinceReferenceDate: end)) } }
private struct TD51Block: Codable, Equatable { let id: UUID; let fingerprint: Data; let range: TD51Range; let state: String; let locked: Bool; let parent: UUID? }
/// The persisted receipt is deliberately more than an operation hash.  A sealed
/// receipt can be independently tied back to the exact review, authority and
/// resulting blocks that it changed.  This is what makes a retry return the
/// same result instead of applying a second change.
fileprivate struct TD51Operation: Codable, Equatable {
    let kind: String
    let ranges: [TD51Range]
    init(_ value: TrustedDayTimePlacementOperationKind) {
        let encoded: (kind: String, ranges: [TD51Range])
        switch value {
        case .lock: encoded = ("lock", [])
        case let .move(range): encoded = ("move", [.init(range)])
        case let .split(ranges): encoded = ("split", ranges.map(TD51Range.init))
        case .skip: encoded = ("skip", [])
        case .remove: encoded = ("remove", [])
        case .restore: encoded = ("restore", [])
        }
        kind = encoded.kind
        ranges = encoded.ranges
    }
    func value() -> TrustedDayTimePlacementOperationKind? {
        switch kind {
        case "lock": return ranges.isEmpty ? .lock : nil
        case "move": guard ranges.count == 1, let value = ranges[0].value() else { return nil }; return .move(value)
        case "split": guard ranges.count >= 2 else { return nil }; let values = ranges.compactMap { $0.value() }; return values.count == ranges.count ? .split(values) : nil
        case "skip": return ranges.isEmpty ? .skip : nil
        case "remove": return ranges.isEmpty ? .remove : nil
        case "restore": return ranges.isEmpty ? .restore : nil
        default: return nil
        }
    }
}
fileprivate struct TD51OperationCapability: Codable, Equatable {
    let generation: Int
    let operationID: UUID
    let operation: TD51Operation
    let expiresAt: Double
    let tag: Data
}
private struct TD51Receipt: Codable {
    let sequence: Int
    let epoch: Int
    let operationID: UUID
    let operation: TD51Operation
    let capability: TD51OperationCapability?
    let fingerprint: Data
    let reviewID: UUID
    let authorityDigest: Data
    let action: String
    let target: String
    let effect: String
    let resultDigest: Data
    let undone: Bool
    let before: TD51Block?
    let after: TD51Block
    let children: [TD51Block]
}
private struct TD51State: Codable {
    var epoch = 0
    var nextSequence = 1
    var blocks: [UUID: TD51Block] = [:]
    var receipts: [UUID: TD51Receipt] = [:]
    /// Exact, bounded retired operation identities. A compaction may discard a
    /// receipt body, never the identity that would make the UUID reusable.
    var retiredOperations = TD51RetiredOperationSet()
}
private struct TD51RetiredOperationSet: Codable, Equatable {
    private var ids: [UUID] = []
    var count: Int { ids.count }
    var valid: Bool { ids.count == Set(ids).count && ids == ids.sorted { $0.uuidString < $1.uuidString } }
    mutating func insert(_ id: UUID) { guard !contains(id) else { return }; ids.append(id); ids.sort { $0.uuidString < $1.uuidString } }
    func contains(_ id: UUID) -> Bool { ids.contains(id) }
}
struct TrustedDayTimePlacementReceipt: Equatable, Sendable {
    let sequence: Int
    let epoch: Int
    let operationID: UUID
    let action: String
    let reviewID: UUID
    let authorityDigest: Data
    let resultDigest: Data
    let undone: Bool
    let beforeID: UUID?
    let afterID: UUID
    let childIDs: [UUID]
    let beforeDigest: Data?
    let afterDigest: Data
    let beforeRange: TrustedDayCapacityTimeRange?
    let afterRange: TrustedDayCapacityTimeRange
    let beforeState: TrustedDayWorkBlockState?
    let afterState: TrustedDayWorkBlockState
}
/// Opaque bridge from a committed TD-51 placement to TD-57 Focus. A raw
/// receipt is inspectable for review, but only this sealed ledger file can
/// construct a Focus proof after reloading and validating the committed state.
struct TrustedDayTimePlacementFocusProof: Equatable, Sendable {
    let receipt: TrustedDayTimePlacementReceipt
    let snapshots: [SourceSnapshot]
    fileprivate let ledgerOnly: UUID
    fileprivate init(receipt: TrustedDayTimePlacementReceipt, snapshots: [SourceSnapshot]) {
        self.receipt = receipt; self.snapshots = snapshots; self.ledgerOnly = UUID()
    }
}
/// Runtime-owned validator retained by Focus after a proof is adapted. It
/// replays TD-51's sealed currentness check at every local Focus mutation.
final class TrustedDayTimePlacementFocusCurrentness: @unchecked Sendable {
    fileprivate let proof: TrustedDayTimePlacementFocusProof
    fileprivate let input: TrustedDayTimePlacementInput
    fileprivate let ledger: TrustedDayTimePlacementLedger
    fileprivate init(proof: TrustedDayTimePlacementFocusProof, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) {
        self.proof = proof; self.input = input; self.ledger = ledger
    }
    func validate() throws { try TrustedDayTimePlacementEngine().validateFocusProof(proof, input: input, ledger: ledger) }
}
private struct TD51Envelope: Codable { let schema: Int; let tag: Data; let payload: Data }

/// HMAC-sealed plan, receipt and block store. Opening never creates a file. Every
/// read or write reloads while a process-shared lock is held, then validates it.
final class TrustedDayTimePlacementLedger {
    private static let lock = NSLock(); private static let schema = 6; private static let maxBlocks = 512; private static let maxReceipts = 1_024; private static let maxRetiredOperations = 4_096
    #if DEBUG
    private static var failNextWrites: Set<String> = []
    /// Fixture-only deterministic failure point, consumed before any file replacement.
    static func failNextFixtureWrite(at url: URL) { lock.lock(); defer { lock.unlock() }; failNextWrites.insert(url.standardizedFileURL.path) }
    #endif
    private let url: URL; private let seal: TrustedDayTimePlacementLedgerSeal; private var state: TD51State
    private init(url: URL, seal: TrustedDayTimePlacementLedgerSeal, state: TD51State) { self.url = url; self.seal = seal; self.state = state }
    convenience init?(url: URL, seal: TrustedDayTimePlacementLedgerSeal) { guard let result = Self.open(url: url, seal: seal) else { return nil }; self.init(url: url, seal: seal, state: result.state) }
    static func unavailable() -> TrustedDayTimePlacementLedger? { nil }
    static func create(url: URL, seal: TrustedDayTimePlacementLedgerSeal) -> TrustedDayTimePlacementLedger? {
        do { return try withFileLock(url) {
            guard !FileManager.default.fileExists(atPath: url.path) else { return nil }
            let result = TrustedDayTimePlacementLedger(url: url, seal: seal, state: .init())
            return result.persistLocked() ? result : nil
        } } catch { return nil }
    }
    static func open(url: URL, seal: TrustedDayTimePlacementLedgerSeal) -> TrustedDayTimePlacementLedger? {
        do { return try withFileLock(url) {
            guard let state = read(url, seal.key) else { return nil }
            return .init(url: url, seal: seal, state: state)
        } } catch { return nil }
    }
    fileprivate func issueOperation(id: UUID = UUID(), kind: TrustedDayTimePlacementOperationKind, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementOperation {
        try input.validate()
        return try mutate(readOnly: true) { state in
            let value = TD51Operation(kind)
            if let receipt = state.receipts[id] {
                guard receipt.operation == value, let capability = receipt.capability else { throw TrustedDayTimePlacementError.operationCollision }
                return .init(id: id, kind: kind, capability: capability)
            }
            guard !state.retiredOperations.contains(id) else { throw TrustedDayTimePlacementError.replayedOperation }
            let now = input.authority.policyClock.now()
            let expiry = min(now.addingTimeInterval(15 * 60), input.authority.snapshot.clock.day.end)
            guard expiry > now else { throw TrustedDayTimePlacementError.authorityUnavailable }
            let unsigned = TD51OperationCapability(generation: state.epoch, operationID: id, operation: value, expiresAt: expiry.timeIntervalSinceReferenceDate, tag: Data())
            return .init(id: id, kind: kind, capability: Self.sign(unsigned, key: seal.key))
        }
    }
    fileprivate func create(_ block: TrustedDayWorkBlock, input: TrustedDayTimePlacementInput) throws -> TrustedDayWorkBlock {
        try input.validate(); return try mutate { state in
            let wired = try Self.wire(block, input: input)
            guard !state.retiredOperations.contains(block.id) else { throw TrustedDayTimePlacementError.replayedOperation }
            if let receipt = state.receipts[block.id] {
                guard receipt.action == "create", receipt.fingerprint == TrustedDayTimePlacementHash.create(block) else { throw TrustedDayTimePlacementError.operationCollision }
                return try Self.domain(receipt.after, input: input)
            }
            guard state.blocks[block.id] == nil else { throw TrustedDayTimePlacementError.duplicateConflict }
            try Self.compactInactiveBlocksIfNeeded(&state, needed: 1)
            guard state.blocks.count < Self.maxBlocks else { throw TrustedDayTimePlacementError.storeBoundsExceeded }
            try Self.noMinderConflict(wired, replacing: nil, state: state)
            state.blocks[block.id] = wired
            state.receipts[block.id] = Self.receipt(state: &state, operationID: block.id, operation: .init(.lock), capability: nil, fingerprint: TrustedDayTimePlacementHash.create(block), action: "create", before: nil, after: wired, children: [], input: input, undone: false)
            try Self.compactReceiptsIfNeeded(&state)
            return block
        }
    }
    func block(id: UUID, input: TrustedDayTimePlacementInput) throws -> TrustedDayWorkBlock { try input.validate(); return try mutate(readOnly: true) { state in guard let stored = state.blocks[id] else { throw TrustedDayTimePlacementError.ledgerUnavailable }; return try Self.domain(stored, input: input) } }
    /// An already-sealed receipt may be replayed after its short-lived mutation
    /// authority expires. The exact review, source evidence, operation token and
    /// before block must still match; any substitution remains a collision.
    fileprivate func replay(_ operation: TrustedDayTimePlacementOperation, before block: TrustedDayWorkBlock, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementMutation? {
        try mutate(readOnly: true) { state in
            guard let receipt = state.receipts[operation.id] else {
                guard !state.retiredOperations.contains(operation.id) else { throw TrustedDayTimePlacementError.replayedOperation }
                return nil
            }
            guard receipt.operation == .init(operation.kind), receipt.capability == operation.capability, receipt.reviewID == input.reviewID, receipt.authorityDigest == input.authority.digest, receipt.target == input.target.rawValue, receipt.effect == input.effect.rawValue, receipt.action == Self.action(operation.kind) else { throw TrustedDayTimePlacementError.operationCollision }
            guard let storedBefore = receipt.before, try Self.wire(block, input: input) == storedBefore else { throw TrustedDayTimePlacementError.evidenceChanged }
            return try Self.mutation(receipt, input: input)
        }
    }
    fileprivate func apply(_ mutation: TrustedDayTimePlacementMutation, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementMutation {
        try input.validate(); return try mutate { state in
            let fingerprint = TrustedDayTimePlacementHash.mutation(mutation)
            if let receipt = state.receipts[mutation.operation.id] {
                guard receipt.fingerprint == fingerprint, receipt.operation == .init(mutation.operation.kind), receipt.capability == mutation.operation.capability, receipt.reviewID == input.reviewID, receipt.authorityDigest == input.authority.digest, receipt.target == input.target.rawValue, receipt.effect == input.effect.rawValue, receipt.action == Self.action(mutation.operation.kind) else { throw TrustedDayTimePlacementError.operationCollision }
                return try Self.mutation(receipt, input: input)
            }
            guard !state.retiredOperations.contains(mutation.operation.id) else { throw TrustedDayTimePlacementError.replayedOperation }
            try Self.authorize(mutation.operation, input: input, state: state, key: seal.key)
            let before = try Self.wire(mutation.before, input: input); guard state.blocks[mutation.before.id] == before else { throw TrustedDayTimePlacementError.evidenceChanged }
            let after = try Self.wire(mutation.after, input: input); let children = try mutation.createdBlocks.map { try Self.wire($0, input: input) }
            try Self.compactInactiveBlocksIfNeeded(&state, needed: mutation.createdBlocks.count, preserving: before.id)
            guard state.blocks.count + mutation.createdBlocks.count <= Self.maxBlocks else { throw TrustedDayTimePlacementError.storeBoundsExceeded }
            guard Set(children.map(\.id)).count == children.count, !children.contains(where: { $0.id == before.id || $0.id == after.id }), children.allSatisfy({ state.blocks[$0.id] == nil }) else { throw TrustedDayTimePlacementError.duplicateConflict }
            try Self.noMinderConflict(after, replacing: mutation.before.id, state: state); for child in children { try Self.noMinderConflict(child, replacing: mutation.before.id, state: state, additional: [after] + children.filter { $0.id != child.id }) }
            state.blocks[mutation.after.id] = after; for child in children { state.blocks[child.id] = child }
            state.receipts[mutation.operation.id] = Self.receipt(state: &state, operationID: mutation.operation.id, operation: .init(mutation.operation.kind), capability: mutation.operation.capability, fingerprint: fingerprint, action: Self.action(mutation.operation.kind), before: before, after: after, children: children, input: input, undone: false)
            try Self.compactReceiptsIfNeeded(&state)
            return mutation
        }
    }
    fileprivate func undo(_ mutation: TrustedDayTimePlacementMutation, input: TrustedDayTimePlacementInput) throws -> TrustedDayWorkBlock {
        try input.validate(); return try mutate { state in
            let fingerprint = TrustedDayTimePlacementHash.mutation(mutation)
            guard let receipt = state.receipts[mutation.operation.id], receipt.fingerprint == fingerprint, receipt.before != nil else { throw TrustedDayTimePlacementError.undoUnavailable }
            guard let before = receipt.before else { throw TrustedDayTimePlacementError.undoUnavailable }
            if receipt.undone { return try Self.domain(before, input: input) }
            guard state.blocks[mutation.after.id] == receipt.after, receipt.children.allSatisfy({ state.blocks[$0.id] == $0 }) else { throw TrustedDayTimePlacementError.undoUnavailable }
            state.blocks[before.id] = before; for child in receipt.children { state.blocks.removeValue(forKey: child.id) }
            state.receipts[mutation.operation.id] = TD51Receipt(sequence: receipt.sequence, epoch: receipt.epoch, operationID: receipt.operationID, operation: receipt.operation, capability: receipt.capability, fingerprint: receipt.fingerprint, reviewID: receipt.reviewID, authorityDigest: receipt.authorityDigest, action: receipt.action, target: receipt.target, effect: receipt.effect, resultDigest: Self.result(before: before, after: receipt.after, children: receipt.children, undone: true), undone: true, before: before, after: receipt.after, children: receipt.children)
            return try Self.domain(before, input: input)
        }
    }
    fileprivate func receipt(operationID: UUID, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementReceipt {
        try input.validate(); return try mutate(readOnly: true) { state in
            guard let receipt = state.receipts[operationID], receipt.reviewID == input.reviewID, receipt.authorityDigest == input.authority.digest else { throw TrustedDayTimePlacementError.ledgerUnavailable }
            guard let afterRange = receipt.after.range.value(), let afterState = TrustedDayWorkBlockState(rawValue: receipt.after.state) else { throw TrustedDayTimePlacementError.corruptLedger }
            let beforeRange = receipt.before?.range.value()
            let beforeState = receipt.before.flatMap { TrustedDayWorkBlockState(rawValue: $0.state) }
            return .init(sequence: receipt.sequence, epoch: receipt.epoch, operationID: receipt.operationID, action: receipt.action, reviewID: receipt.reviewID, authorityDigest: receipt.authorityDigest, resultDigest: receipt.resultDigest, undone: receipt.undone, beforeID: receipt.before?.id, afterID: receipt.after.id, childIDs: receipt.children.map(\.id), beforeDigest: receipt.before?.fingerprint, afterDigest: receipt.after.fingerprint, beforeRange: beforeRange, afterRange: afterRange, beforeState: beforeState, afterState: afterState)
        }
    }
    fileprivate func focusProof(operationID: UUID, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementFocusProof {
        let receipt = try self.receipt(operationID: operationID, input: input)
        guard !receipt.undone, receipt.afterState == .planned,
              receipt.reviewID == input.reviewID,
              receipt.authorityDigest == input.authority.digest,
              let current = try? self.block(id: receipt.afterID, input: input),
              current.state == .planned,
              TrustedDayTimePlacementHash.block(current) == receipt.afterDigest else { throw TrustedDayTimePlacementError.ledgerUnavailable }
        return .init(receipt: receipt, snapshots: input.authority.snapshot.authority.sources.map(\.snapshot))
    }
    fileprivate func validateFocusProof(_ proof: TrustedDayTimePlacementFocusProof, input: TrustedDayTimePlacementInput) throws {
        let current = try focusProof(operationID: proof.receipt.operationID, input: input)
        guard current.receipt == proof.receipt, current.snapshots == proof.snapshots else { throw TrustedDayTimePlacementError.ledgerUnavailable }
    }
    private func mutate<T>(readOnly: Bool = false, _ body: (inout TD51State) throws -> T) throws -> T {
        try Self.withFileLock(url) {
            guard let reload = Self.read(url, seal.key) else { throw TrustedDayTimePlacementError.corruptLedger }
            state = reload
            let old = state
            let result = try body(&state)
            if !readOnly && !persistLocked() { state = old; throw TrustedDayTimePlacementError.corruptLedger }
            return result
        }
    }
    private func persistLocked() -> Bool {
        #if DEBUG
        if Self.failNextWrites.remove(url.standardizedFileURL.path) != nil { return false }
        #endif
        guard Self.validate(state) else { return false }
        guard let raw = try? Self.encoder.encode(state) else { return false }
        let tag = Data(HMAC<SHA256>.authenticationCode(for: raw, using: seal.key))
        guard let data = try? Self.encoder.encode(TD51Envelope(schema: Self.schema, tag: tag, payload: raw)) else { return false }
        do { try data.write(to: url, options: .atomic); return true } catch { return false }
    }
    private static var encoder: JSONEncoder { let value = JSONEncoder(); value.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return value }
    private static func read(_ url: URL, _ key: SymmetricKey) -> TD51State? { guard let data = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(TD51Envelope.self, from: data), envelope.schema == schema, HMAC<SHA256>.isValidAuthenticationCode(envelope.tag, authenticating: envelope.payload, using: key), let state = try? JSONDecoder().decode(TD51State.self, from: envelope.payload), validate(state) else { return nil }; return state }
    private static func withFileLock<T>(_ url: URL, _ body: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        var isDirectory: ObjCBool = false
        let parent = url.deletingLastPathComponent()
        guard FileManager.default.fileExists(atPath: parent.path, isDirectory: &isDirectory), isDirectory.boolValue else { throw TrustedDayTimePlacementError.ledgerUnavailable }
        #if canImport(Darwin)
        let fd = Darwin.open(url.appendingPathExtension("lock").path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard fd >= 0 else { throw TrustedDayTimePlacementError.ledgerUnavailable }
        defer { Darwin.close(fd) }
        guard flock(fd, LOCK_EX) == 0 else { throw TrustedDayTimePlacementError.ledgerUnavailable }
        defer { _ = flock(fd, LOCK_UN) }
        #endif
        return try body()
    }
    private static func action(_ value: TrustedDayTimePlacementOperationKind) -> String {
        switch value { case .lock: return "lock"; case .move: return "move"; case .split: return "split"; case .skip: return "skip"; case .remove: return "remove"; case .restore: return "restore" }
    }
    private static func receipt(state: inout TD51State, operationID: UUID, operation: TD51Operation, capability: TD51OperationCapability?, fingerprint: Data, action: String, before: TD51Block?, after: TD51Block, children: [TD51Block], input: TrustedDayTimePlacementInput, undone: Bool) -> TD51Receipt {
        let resultDigest = result(before: before, after: after, children: children, undone: undone)
        defer { state.nextSequence += 1 }
        return .init(sequence: state.nextSequence, epoch: state.epoch, operationID: operationID, operation: operation, capability: capability, fingerprint: fingerprint, reviewID: input.reviewID, authorityDigest: input.authority.digest, action: action, target: input.target.rawValue, effect: input.effect.rawValue, resultDigest: resultDigest, undone: undone, before: before, after: after, children: children)
    }
    private static func result(before: TD51Block?, after: TD51Block, children: [TD51Block], undone: Bool) -> Data {
        var e = TD51Encoding(); e.string("td51.receipt.result.1"); e.bool(undone); e.bool(before != nil); if let before { e.data(before.fingerprint) }; e.data(after.fingerprint); e.array(children.sorted { $0.id.uuidString < $1.id.uuidString }) { encoding, child in encoding.data(child.fingerprint) }; return Data(SHA256.hash(data: e.data))
    }
    /// Keep a bounded active retry window.  Rolling an epoch permits normal work
    /// after a long-lived plan reaches its receipt cap; retained receipts still
    /// replay exactly and older operations fail safely at block/evidence binding.
    private static func compactReceiptsIfNeeded(_ state: inout TD51State) throws {
        guard state.receipts.count >= maxReceipts else { return }
        let required = Set(state.blocks.values.compactMap { block in
            state.receipts.values.filter { effectiveBlocks($0).contains(block) }.max { $0.sequence < $1.sequence }?.operationID
        })
        let requiredReceipts = state.receipts.values.filter { required.contains($0.operationID) }.sorted { $0.sequence > $1.sequence }
        let extras = state.receipts.values.filter { !required.contains($0.operationID) }.sorted { $0.sequence > $1.sequence }.prefix(max(0, maxReceipts - 1 - requiredReceipts.count))
        let retained = requiredReceipts + extras
        let retainedIDs = Set(retained.map(\.operationID))
        let discarded = state.receipts.values.filter { !retainedIDs.contains($0.operationID) }
        guard state.retiredOperations.count + discarded.count <= maxRetiredOperations else { throw TrustedDayTimePlacementError.storeBoundsExceeded }
        for receipt in discarded { state.retiredOperations.insert(receipt.operationID) }
        state.receipts = Dictionary(uniqueKeysWithValues: retained.map { ($0.operationID, $0) })
        state.epoch += 1
    }
    /// Removed and skipped blocks are history, not capacity reservations.  They
    /// remain receipt-addressable while retained, then disappear from current
    /// state before an active plan reaches a lifetime block limit.
    private static func compactInactiveBlocksIfNeeded(_ state: inout TD51State, needed: Int, preserving: UUID? = nil) throws {
        guard state.blocks.count + needed > maxBlocks else { return }
        let inactive = state.blocks.values.filter { ($0.state == TrustedDayWorkBlockState.removed.rawValue || $0.state == TrustedDayWorkBlockState.skipped.rawValue) && $0.id != preserving }.sorted { $0.id.uuidString < $1.id.uuidString }
        let count = min(inactive.count, state.blocks.count + needed - maxBlocks)
        for block in inactive.prefix(count) { state.blocks.removeValue(forKey: block.id) }
        try compactReceiptsIfNeeded(&state)
    }
    private static func mutation(_ receipt: TD51Receipt, input: TrustedDayTimePlacementInput) throws -> TrustedDayTimePlacementMutation {
        guard receipt.reviewID == input.reviewID, receipt.authorityDigest == input.authority.digest, receipt.target == input.target.rawValue, receipt.effect == input.effect.rawValue, let before = receipt.before, let kind = receipt.operation.value(), receipt.resultDigest == result(before: receipt.before, after: receipt.after, children: receipt.children, undone: receipt.undone) else { throw TrustedDayTimePlacementError.corruptLedger }
        guard let capability = receipt.capability else { throw TrustedDayTimePlacementError.corruptLedger }
        let value = TrustedDayTimePlacementMutation(operation: .init(id: receipt.operationID, kind: kind, capability: capability), before: try domain(before, input: input), after: try domain(receipt.after, input: input), createdBlocks: try receipt.children.map { try domain($0, input: input) })
        guard TrustedDayTimePlacementHash.mutation(value) == receipt.fingerprint else { throw TrustedDayTimePlacementError.corruptLedger }
        return value
    }
    private static func validate(_ state: TD51State) -> Bool { validationIssue(state) == nil }
    private static func validationIssue(_ state: TD51State) -> String? {
        guard state.epoch >= 0, state.nextSequence > 0, state.blocks.count <= maxBlocks, state.receipts.count <= maxReceipts, state.retiredOperations.valid, state.retiredOperations.count <= maxRetiredOperations, state.blocks.allSatisfy({ $0.key == $0.value.id && blockValid($0.value) }), Set(state.receipts.values.map(\.sequence)).count == state.receipts.count, state.receipts.values.allSatisfy({ $0.sequence < state.nextSequence }) else { return "basic" }
        guard state.blocks.values.allSatisfy({ block in state.receipts.values.contains { effectiveBlocks($0).contains(block) } }) else { return "block ownership" }
        guard !state.receipts.keys.contains(where: state.retiredOperations.contains) else { return "retired overlap" }
        for (key, receipt) in state.receipts {
            guard key == receipt.operationID, receipt.sequence > 0, receipt.epoch >= 0, receipt.epoch <= state.epoch, receipt.fingerprint.count == 32, receipt.authorityDigest.count == 32, receipt.resultDigest.count == 32, ["create", "lock", "move", "split", "skip", "remove", "restore"].contains(receipt.action), [TrustedDayTimePlacementTarget.minderOwnedPlan.rawValue].contains(receipt.target), [TrustedDayTimePlacementEffect.createOrUpdateLocalPlan.rawValue].contains(receipt.effect), blockValid(receipt.after), receipt.children.count <= maxBlocks, receipt.children.allSatisfy(blockValid), Set(receipt.children.map(\.id)).count == receipt.children.count, receipt.operation.value() != nil, receipt.resultDigest == result(before: receipt.before, after: receipt.after, children: receipt.children, undone: receipt.undone) else { return "receipt core \(receipt.action)" }
            if receipt.action == "create" {
                guard receipt.capability == nil, receipt.before == nil, receipt.children.isEmpty, receipt.operation.kind == "lock", receipt.operationID == receipt.after.id, transitionValid(receipt) else { return "create" }
                continue
            }
            guard let capability = receipt.capability, capability.generation == receipt.epoch, capability.operationID == receipt.operationID, capability.operation == receipt.operation, capability.expiresAt.isFinite, capability.tag.count == 32 else { return "capability \(receipt.action)" }
            guard let before = receipt.before, blockValid(before), receipt.operationID != receipt.after.id, receipt.action == actionFromStored(receipt.operation) else { return "mutation identity \(receipt.action)" }
            // A split records the exact parent/child relationship; a malformed
            // but correctly signed store cannot smuggle an unrelated child in.
            if receipt.action == "split" {
                guard receipt.children.allSatisfy({ $0.parent == before.id && $0.id != before.id && $0.id != receipt.after.id }), transitionValid(receipt) else { return "split transition" }
            } else {
                guard receipt.children.isEmpty, transitionValid(receipt) else { return "transition \(receipt.action)" }
            }
        }
        return nil
    }
    /// Re-derive the legal state shape from the sealed operation. A valid HMAC is
    /// not sufficient if its before/after blocks describe a different transition.
    private static func transitionValid(_ receipt: TD51Receipt) -> Bool {
        guard let kind = receipt.operation.value(), let afterRange = receipt.after.range.value() else { return false }
        if receipt.action == "create" { return receipt.before == nil && receipt.after.state == TrustedDayWorkBlockState.planned.rawValue && !receipt.after.locked && receipt.after.parent == nil }
        guard let before = receipt.before, let beforeRange = before.range.value(), before.id == receipt.after.id else { return false }
        switch kind {
        case .lock:
            return before.state == "planned" && !before.locked && receipt.after.state == "planned" && receipt.after.locked && before.range == receipt.after.range && before.parent == receipt.after.parent
        case let .move(range):
            return before.state == "planned" && !before.locked && receipt.after.state == "planned" && !receipt.after.locked && afterRange == range && beforeRange.duration == afterRange.duration && receipt.children.isEmpty
        case let .split(ranges):
            guard ranges.count == receipt.children.count + 1, afterRange == ranges[0], before.state == "planned", !before.locked, receipt.after.state == "planned", !receipt.after.locked, beforeRange.duration == ranges.map(\.duration).reduce(0, +) else { return false }
            let ordered = ranges.sorted { $0.start < $1.start }
            guard !zip(ordered, ordered.dropFirst()).contains(where: { $0.end > $1.start }) else { return false }
            return zip(receipt.children, ranges.dropFirst()).allSatisfy { child, range in child.range.value() == range && child.state == "planned" && !child.locked && child.parent == before.id }
        case .skip:
            return before.state == "planned" && receipt.after.state == "skipped" && !receipt.after.locked && before.range == receipt.after.range
        case .remove:
            return ["planned", "skipped"].contains(before.state) && receipt.after.state == "removed" && !receipt.after.locked && before.range == receipt.after.range
        case .restore:
            return ["skipped", "removed"].contains(before.state) && receipt.after.state == "planned" && !receipt.after.locked && before.range == receipt.after.range
        }
    }
    private static func effectiveBlocks(_ receipt: TD51Receipt) -> [TD51Block] {
        if receipt.undone { return receipt.before.map { [$0] } ?? [] }
        return [receipt.after] + receipt.children
    }
    private static func actionFromStored(_ value: TD51Operation) -> String? { guard let kind = value.value() else { return nil }; return action(kind) }
    private static func sign(_ value: TD51OperationCapability, key: SymmetricKey) -> TD51OperationCapability {
        var encoding = TD51Encoding(); encoding.string("td51.operation.capability.1"); encoding.integer(value.generation); encoding.uuid(value.operationID); encoding.string(value.operation.kind); encoding.array(value.operation.ranges) { encoder, range in encoder.date(.init(timeIntervalSinceReferenceDate: range.start)); encoder.date(.init(timeIntervalSinceReferenceDate: range.end)) }; encoding.date(.init(timeIntervalSinceReferenceDate: value.expiresAt))
        return .init(generation: value.generation, operationID: value.operationID, operation: value.operation, expiresAt: value.expiresAt, tag: Data(HMAC<SHA256>.authenticationCode(for: encoding.data, using: key)))
    }
    private static func authorize(_ operation: TrustedDayTimePlacementOperation, input: TrustedDayTimePlacementInput, state: TD51State, key: SymmetricKey) throws {
        let capability = operation.capability
        let now = input.authority.policyClock.now().timeIntervalSinceReferenceDate
        guard capability.generation == state.epoch, capability.operationID == operation.id, capability.operation == TD51Operation(operation.kind), capability.expiresAt.isFinite, capability.expiresAt > now, sign(.init(generation: capability.generation, operationID: capability.operationID, operation: capability.operation, expiresAt: capability.expiresAt, tag: Data()), key: key).tag == capability.tag else { throw TrustedDayTimePlacementError.authorityUnavailable }
    }
    private nonisolated static func blockValid(_ value: TD51Block) -> Bool { value.fingerprint.count == 32 && value.range.value() != nil && ["planned", "skipped", "removed"].contains(value.state) }
    private static func noMinderConflict(_ candidate: TD51Block, replacing: UUID?, state: TD51State, additional: [TD51Block] = []) throws { guard candidate.state == TrustedDayWorkBlockState.planned.rawValue, let range = candidate.range.value() else { return }; let occupied = state.blocks.values.filter { $0.id != replacing && $0.state == TrustedDayWorkBlockState.planned.rawValue } + additional.filter { $0.state == TrustedDayWorkBlockState.planned.rawValue }; guard !occupied.contains(where: { $0.range.value()?.intersection(with: range) != nil }) else { throw TrustedDayTimePlacementError.duplicateConflict } }
    private static func wire(_ block: TrustedDayWorkBlock, input: TrustedDayTimePlacementInput) throws -> TD51Block {
        let task = try input.task(); let evidence = try input.evidence()
        guard block.task == task, block.sourceEvidence == evidence, block.target == input.target, block.effect == input.effect else { throw TrustedDayTimePlacementError.evidenceChanged }
        return .init(id: block.id, fingerprint: TrustedDayTimePlacementHash.block(block), range: .init(block.range), state: block.state.rawValue, locked: block.locked, parent: block.parentBlockID)
    }
    private static func domain(_ stored: TD51Block, input: TrustedDayTimePlacementInput) throws -> TrustedDayWorkBlock { guard let range = stored.range.value(), let state = TrustedDayWorkBlockState(rawValue: stored.state) else { throw TrustedDayTimePlacementError.corruptLedger }; let result = TrustedDayWorkBlock(id: stored.id, task: try input.task(), range: range, sourceEvidence: try input.evidence(), target: input.target, effect: input.effect, state: state, locked: stored.locked, parentBlockID: stored.parent); guard stored.fingerprint == TrustedDayTimePlacementHash.block(result) else { throw TrustedDayTimePlacementError.evidenceChanged }; return result }
}

struct TrustedDayTimePlacementEngine: Sendable {
    func propose(_ input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayWorkBlock { try input.validate(); let block = TrustedDayWorkBlock(id: input.blockID, task: try input.task(), range: input.proposedRange, sourceEvidence: try input.evidence(), target: input.target, effect: input.effect, state: .planned, locked: false, parentBlockID: nil); return try ledger.create(block, input: input) }
    /// The ledger, rather than a UI caller, binds the one-use mutation intent to
    /// the current compaction generation and a short policy-clock expiry.
    func operation(id: UUID = UUID(), kind: TrustedDayTimePlacementOperationKind, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayTimePlacementOperation {
        try ledger.issueOperation(id: id, kind: kind, input: input)
    }
    func apply(_ operation: TrustedDayTimePlacementOperation, to block: TrustedDayWorkBlock, current input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayTimePlacementMutation {
        if let replay = try ledger.replay(operation, before: block, input: input) { return replay }
        try input.validate(); guard block.id == input.blockID else { throw TrustedDayTimePlacementError.evidenceChanged }; guard try ledger.block(id: block.id, input: input) == block else { throw TrustedDayTimePlacementError.evidenceChanged }; var after = block; var children: [TrustedDayWorkBlock] = []
        switch operation.kind {
        case .lock: guard after.state == .planned, !after.locked else { throw TrustedDayTimePlacementError.invalidTransition }; after.locked = true
        case let .move(range): guard after.state == .planned, !after.locked, range.duration == after.range.duration else { throw TrustedDayTimePlacementError.invalidTransition }; try input.legal(range); after.range = range
        case let .split(ranges): guard after.state == .planned, !after.locked, ranges.count >= 2, ranges.count <= 32, ranges.map(\.duration).reduce(0, +) == after.range.duration, !overlap(ranges) else { throw TrustedDayTimePlacementError.invalidSplit }; try ranges.forEach { try input.legal($0) }; after.range = ranges[0]; children = ranges.dropFirst().map { .init(id: UUID(), task: block.task, range: $0, sourceEvidence: block.sourceEvidence, target: block.target, effect: block.effect, state: .planned, locked: false, parentBlockID: block.id) }
        case .skip: guard after.state == .planned else { throw TrustedDayTimePlacementError.invalidTransition }; after.state = .skipped; after.locked = false
        case .remove: guard after.state == .planned || after.state == .skipped else { throw TrustedDayTimePlacementError.invalidTransition }; after.state = .removed; after.locked = false
        case .restore: guard after.state == .skipped || after.state == .removed else { throw TrustedDayTimePlacementError.invalidTransition }; after.state = .planned
        }
        return try ledger.apply(.init(operation: operation, before: block, after: after, createdBlocks: children), input: input)
    }
    func focusProof(for operationID: UUID, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayTimePlacementFocusProof {
        try ledger.focusProof(operationID: operationID, input: input)
    }
    /// Rechecks an already-issued Focus proof against TD-51's current sealed
    /// ledger state immediately before Focus consumes it.
    func validateFocusProof(_ proof: TrustedDayTimePlacementFocusProof, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws {
        try ledger.validateFocusProof(proof, input: input)
    }
    func focusCurrentness(proof: TrustedDayTimePlacementFocusProof, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayTimePlacementFocusCurrentness {
        try validateFocusProof(proof, input: input, ledger: ledger)
        return .init(proof: proof, input: input, ledger: ledger)
    }
    func undo(_ mutation: TrustedDayTimePlacementMutation, current block: TrustedDayWorkBlock, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayWorkBlock {
        try input.validate()
        guard block.id == mutation.after.id || block.id == mutation.before.id else { throw TrustedDayTimePlacementError.undoUnavailable }
        return try ledger.undo(mutation, input: input)
    }
    func receipt(for operationID: UUID, input: TrustedDayTimePlacementInput, ledger: TrustedDayTimePlacementLedger) throws -> TrustedDayTimePlacementReceipt { try ledger.receipt(operationID: operationID, input: input) }
    private func overlap(_ values: [TrustedDayCapacityTimeRange]) -> Bool { let ordered = values.sorted { $0.start < $1.start }; return zip(ordered, ordered.dropFirst()).contains { $0.end > $1.start } }
}

/// Security-relevant hashes use tagged length-prefixed values, never reflection,
/// descriptions, or an unordered collection's implementation-dependent layout.
enum TrustedDayTimePlacementHash {
    static func snapshot(_ value: TrustedDayCapacityInput) -> Data {
        var e = TD51Encoding(); e.tag("td51.snapshot.2")
        e.tag("featureEnabled"); e.bool(value.featureEnabled)
        e.tag("clock"); e.date(value.clock.now); e.range(value.clock.day); e.string(value.clock.timeZoneIdentifier)
        e.tag("tasks"); e.array(value.tasks.sorted { $0.identity < $1.identity }) { encoding, task in encoding.task(task) }
        e.tag("commitments"); e.array(value.commitments.sorted { $0.identity < $1.identity }) { encoding, commitment in encoding.identity(commitment.identity); encoding.string(commitment.kind.rawValue); encoding.range(commitment.time) }
        e.tag("availableWindows"); e.array(value.availableWindows.sorted { $0.identity < $1.identity }) { encoding, window in encoding.identity(window.identity); encoding.range(window.time) }
        // These have deliberately different tags. Equal ranges from travel and a
        // boundary are not interchangeable authority facts.
        e.tag("travelAndPreparation"); e.array(value.travelAndPreparation.sorted { $0.identity < $1.identity }) { encoding, reservation in encoding.identity(reservation.identity); encoding.range(reservation.time) }
        e.tag("boundaries"); e.array(value.boundaries.sorted { $0.identity < $1.identity }) { encoding, boundary in encoding.identity(boundary.identity); encoding.range(boundary.time) }
        e.tag("unknowns"); e.array(value.unknowns.sorted { unknownKey($0) < unknownKey($1) }) { encoding, unknown in encoding.unknown(unknown) }
        e.tag("sources"); e.array(value.authority.sources.sorted { $0.identity < $1.identity }) { encoding, source in encoding.source(source.snapshot) }
        e.tag("projection"); e.projection(value.authority.projection)
        return Data(SHA256.hash(data: e.data))
    }
    static func block(_ value: TrustedDayWorkBlock) -> Data { var e = TD51Encoding(); e.string("td51.block.1"); e.uuid(value.id); e.task(value.task); e.range(value.range); e.data(evidence(value.sourceEvidence)); e.string(value.target.rawValue); e.string(value.effect.rawValue); e.string(value.state.rawValue); e.bool(value.locked); e.optionalUUID(value.parentBlockID); return Data(SHA256.hash(data: e.data)) }
    static func mutation(_ value: TrustedDayTimePlacementMutation) -> Data { var e = TD51Encoding(); e.string("td51.mutation.1"); e.uuid(value.operation.id); operation(value.operation.kind, &e); e.data(block(value.before)); e.data(block(value.after)); e.array(value.createdBlocks) { encoding, block in encoding.data(Self.block(block)) }; return Data(SHA256.hash(data: e.data)) }
    static func create(_ value: TrustedDayWorkBlock) -> Data { var e = TD51Encoding(); e.string("td51.create.1"); e.data(block(value)); return Data(SHA256.hash(data: e.data)) }
    private static func evidence(_ value: TrustedDayTimePlacementEvidence) -> Data { var e = TD51Encoding(); e.uuid(value.reviewID); e.task(value.task); e.data(value.snapshotDigest); e.range(value.day); e.string(value.timeZoneIdentifier); e.array(value.capacityEvidence.taskIdentities.sorted()) { encoding, identity in encoding.identity(identity) }; e.array(value.capacityEvidence.commitmentIdentities.sorted()) { encoding, identity in encoding.identity(identity) }; e.array(value.capacityEvidence.reservationIdentities.sorted()) { encoding, identity in encoding.identity(identity) }; e.array(value.capacityEvidence.sourceIdentities.sorted()) { encoding, identity in encoding.identity(identity) }; return Data(SHA256.hash(data: e.data)) }
    private static func operation(_ value: TrustedDayTimePlacementOperationKind, _ e: inout TD51Encoding) { switch value { case .lock: e.string("lock"); case let .move(range): e.string("move"); e.range(range); case let .split(ranges): e.string("split"); e.array(ranges) { encoding, range in encoding.range(range) }; case .skip: e.string("skip"); case .remove: e.string("remove"); case .restore: e.string("restore") } }
    private static func unknownKey(_ value: TrustedDayCapacityUnknown) -> String { switch value { case let .source(id): return "0\\u{1F}\(id)"; case let .calendarWindow(id): return "1\\u{1F}\(id)"; case let .taskField(id, field): return "2\\u{1F}\(id.sourceID)\\u{1F}\(id.objectID)\\u{1F}\(id.revision)\\u{1F}\(field)" } }
}
private struct TD51Encoding {
    var data = Data()
    mutating func bytes(_ value: Data) { var n = UInt64(value.count).bigEndian; let prefix = withUnsafeBytes(of: &n) { Data($0) }; data.append(prefix); data.append(value) }
    mutating func tag(_ value: String) { bytes(Data(value.utf8)) }
    mutating func string(_ value: String) { bytes(Data(value.utf8)) }; mutating func data(_ value: Data) { bytes(value) }; mutating func bool(_ value: Bool) { bytes(Data([value ? 1 : 0])) }
    mutating func date(_ value: Date) { var bits = value.timeIntervalSinceReferenceDate.bitPattern.bigEndian; let encoded = withUnsafeBytes(of: &bits) { Data($0) }; bytes(encoded) }
    mutating func range(_ value: TrustedDayCapacityTimeRange) { tag("range"); date(value.start); date(value.end) }
    mutating func uuid(_ value: UUID) { var valueBytes = value.uuid; let encoded = withUnsafeBytes(of: &valueBytes) { Data($0) }; bytes(encoded) }
    mutating func optionalUUID(_ value: UUID?) { bool(value != nil); if let value { uuid(value) } }
    mutating func identity(_ value: TrustedDayCapacityExternalIdentity) { tag("capacityIdentity"); string(value.sourceID); string(value.objectID); string(value.revision) }
    mutating func task(_ value: TrustedDayCapacityTask) { tag("task"); identity(value.identity); optionalDate(value.dueAt); optionalDate(value.doAt); optionalDate(value.hardDeadline); optionalDouble(value.estimate?.duration); optionalString(value.priority?.rawValue); array(value.dependencies.sorted()) { encoding, identity in encoding.identity(identity) }; optionalString(value.project); optionalString(value.context); optionalString(value.assignee); string(value.completionAuthority.rawValue) }
    mutating func scope(_ value: ConfiguredSourceScope) { tag("scope"); string(value.id.rawValue); string(value.adapterKind.rawValue); string(value.exactSourceIdentity.rawValue); string(value.displayName); string(value.contractVersion.rawValue) }
    mutating func recovery(_ value: SourceRecoveryRoute) { tag("recovery"); string(value.kind.rawValue); optionalString(value.opaqueRouteID) }
    mutating func source(_ value: SourceSnapshot) { tag("sourceSnapshot"); uuid(value.id); string(value.adapterKind.rawValue); scope(value.configuredScope); string(value.permissionState.rawValue); string(value.refreshState.rawValue); string(value.completeness.rawValue); date(value.observedAt); optionalDate(value.lastSuccessfulObservationAt); string(value.retainedEvidencePolicy.rawValue); optionalString(value.issueReason?.rawValue); recovery(value.recoveryRoute); string(value.sourceVersion); array(value.evidenceIDs.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }) { encoding, evidenceID in encoding.uuid(evidenceID.rawValue) }; string(value.contractVersion.rawValue) }
    mutating func projectedStatus(_ value: ProjectedSourceStatus) { tag("projectedStatus"); scope(value.configuredScope); string(value.permissionState.rawValue); string(value.refreshState.rawValue); string(value.completeness.rawValue); optionalDate(value.lastSuccessfulObservationAt); string(value.retainedEvidencePolicy.rawValue); optionalString(value.issueReason?.rawValue); recovery(value.recoveryRoute) }
    mutating func projection(_ value: TrustedProjection) { tag("projection"); uuid(value.id); uuid(value.dayViewID.rawValue); array(value.includedSnapshotIDs.sorted { $0.uuidString < $1.uuidString }) { encoding, snapshotID in encoding.uuid(snapshotID) }; array(value.sourceStatuses.sorted { $0.configuredScope.id.rawValue < $1.configuredScope.id.rawValue }) { encoding, status in encoding.projectedStatus(status) }; array(value.relationshipIDs.sorted { $0.uuidString < $1.uuidString }) { encoding, relationshipID in encoding.uuid(relationshipID) }; array(value.visibleEvidenceIDs.sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }) { encoding, evidenceID in encoding.uuid(evidenceID.rawValue) }; integer(value.excludedSourceCount); string(value.affectedItemCount.state.rawValue); optionalInteger(value.affectedItemCount.value); array(value.crossViewConflictDisclosures.sorted { $0.id.uuidString < $1.id.uuidString }) { encoding, conflict in encoding.conflict(conflict) }; array(value.unresolvedRelationshipIDs.sorted { $0.uuidString < $1.uuidString }) { encoding, relationshipID in encoding.uuid(relationshipID) }; string(value.viewCompleteness.rawValue); string(value.safetyCoverage.rawValue); date(value.generatedAt); optionalDate(value.expiresAt); string(value.contractVersion.rawValue) }
    mutating func conflict(_ value: PrivacySafeConflictDisclosure) { tag("conflict"); uuid(value.id); string(value.visibleTarget.kind.rawValue); string(value.visibleTarget.opaqueID); optionalString(value.allowedSourceLabel); bool(value.allowedOverlapWindow != nil); if let window = value.allowedOverlapWindow { date(window.start); date(window.end) }; string(value.reason.rawValue); string(value.freshness.rawValue); recovery(value.reviewRoute) }
    mutating func unknown(_ value: TrustedDayCapacityUnknown) { switch value { case let .source(id): tag("unknown.source"); string(id); case let .calendarWindow(id): tag("unknown.calendarWindow"); string(id); case let .taskField(id, field): tag("unknown.taskField"); identity(id); string(field) } }
    mutating func optionalDate(_ value: Date?) { bool(value != nil); if let value { date(value) } }; mutating func optionalDouble(_ value: Double?) { bool(value != nil); if let value { var bits = value.bitPattern.bigEndian; let encoded = withUnsafeBytes(of: &bits) { Data($0) }; bytes(encoded) } }; mutating func optionalString(_ value: String?) { bool(value != nil); if let value { string(value) } }; mutating func integer(_ value: Int) { var n = Int64(value).bigEndian; let encoded = withUnsafeBytes(of: &n) { Data($0) }; bytes(encoded) }; mutating func optionalInteger(_ value: Int?) { bool(value != nil); if let value { integer(value) } }; mutating func array<T>(_ values: [T], _ item: (inout TD51Encoding, T) -> Void) { var n = UInt64(values.count).bigEndian; let prefix = withUnsafeBytes(of: &n) { Data($0) }; data.append(prefix); for value in values { item(&self, value) } }
}
private extension TrustedDayCapacityTimeRange { var duration: TimeInterval { end.timeIntervalSince(start) } }
