import CryptoKit
import Foundation

/// TD-58 reconciles a reviewed plan with evidence that was deliberately passed
/// in. It is not a tracker: no value here reads a source, starts a timer, or
/// changes a plan or provider.
enum TrustedDayReflectionOutcome: String, Codable, CaseIterable, Equatable, Sendable { case completed, missed, skipped, moved, unknown }
enum TrustedDayReflectionWindow: String, Codable, Equatable, Sendable { case daily, weekly }
enum TrustedDayReflectionReviewDecision: String, Codable, Equatable, Sendable { case accept, reject, edit, undo }
enum TrustedDayReflectionError: Error, Equatable, Sendable { case unavailable, invalidAuthority, expired, outsideWindow, replay, collision, capacity, corruptStore, writeFailed, reviewRequired, undoUnavailable }

struct TrustedDayReflectionPlanItem: Codable, Equatable, Sendable {
    let id: UUID
    let reviewedPlanDigest: Data
    let sourceEvidenceDigest: Data
    let estimatedSeconds: TimeInterval?
    /// `actualSeconds` is an explicit observation, not a completion claim.
    let actualSeconds: TimeInterval?
    /// A reviewed source/check-in classification. `nil` means no conclusion.
    let reportedOutcome: TrustedDayReflectionOutcome?
    let sourceChangedOrUnavailable: Bool
}

struct TrustedDayReflectionCheckIn: Codable, Equatable, Sendable {
    let id: UUID
    /// The only free text accepted by this contract. It is local, optional and
    /// bounded; it has no mood, health, productivity, or preference meaning.
    let note: String
    let observedAt: Date
}

struct TrustedDayReflectionFocusEvidence: Codable, Equatable, Sendable {
    let operationID: UUID
    let inputDigest: Data
    let action: TrustedDayFocusAction
    let sourceWasChanged: Bool
}

struct TrustedDayReflectionItem: Codable, Equatable, Sendable {
    let planItemID: UUID
    let outcome: TrustedDayReflectionOutcome
    let estimateSeconds: TimeInterval?
    let actualSeconds: TimeInterval?
    let evidenceDigest: Data
    let needsReview: Bool
}

struct TrustedDayCarryForwardProposal: Codable, Equatable, Sendable {
    let id: UUID
    let reflectionID: UUID
    let planItemID: UUID
    let proposedFor: Date
    let evidenceDigest: Data
    let state: State
    let correctedValue: String?
    enum State: String, Codable, Equatable, Sendable { case proposed, accepted, rejected, undone }
}

struct TrustedDayReflection: Codable, Equatable, Sendable {
    let id: UUID
    let window: TrustedDayReflectionWindow
    let startsAt: Date
    let endsAt: Date
    let timeZoneIdentifier: String
    let sourceDigest: Data
    let items: [TrustedDayReflectionItem]
    let checkIn: TrustedDayReflectionCheckIn?
}

/// This seals the exact reviewed plan, current source/view evidence and TD-57
/// execution receipts. The initializer is file-private, so readable records
/// cannot become authority in another source file.
struct TrustedDayReflectionAuthority: Equatable, Sendable {
    let planDigest: Data
    let sourceDigest: Data
    let issuedAt: Date
    let expiresAt: Date
    let timeZoneIdentifier: String
    let focus: [TrustedDayReflectionFocusEvidence]
    fileprivate let tag: Data
    private static let key = SymmetricKey(size: .bits256)

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.planDigest == rhs.planDigest && lhs.sourceDigest == rhs.sourceDigest && lhs.issuedAt == rhs.issuedAt && lhs.expiresAt == rhs.expiresAt && lhs.timeZoneIdentifier == rhs.timeZoneIdentifier && lhs.focus == rhs.focus && lhs.tag == rhs.tag
    }

    fileprivate static func sealed(planDigest: Data, sourceDigest: Data, issuedAt: Date, expiresAt: Date, timeZoneIdentifier: String, focus: [TrustedDayReflectionFocusEvidence]) -> Self {
        let tag = signature(planDigest: planDigest, sourceDigest: sourceDigest, issuedAt: issuedAt, expiresAt: expiresAt, timeZoneIdentifier: timeZoneIdentifier, focus: focus)
        return .init(planDigest: planDigest, sourceDigest: sourceDigest, issuedAt: issuedAt, expiresAt: expiresAt, timeZoneIdentifier: timeZoneIdentifier, focus: focus, tag: tag)
    }

    fileprivate func validate(at now: Date) throws {
        guard !planDigest.isEmpty, !sourceDigest.isEmpty, issuedAt <= now, now < expiresAt,
              expiresAt.timeIntervalSince(issuedAt) <= 7 * 86_400,
              TimeZone(identifier: timeZoneIdentifier) != nil,
              Set(focus.map(\.operationID)).count == focus.count,
              focus.allSatisfy({ !$0.inputDigest.isEmpty && !$0.sourceWasChanged }),
              tag == Self.signature(planDigest: planDigest, sourceDigest: sourceDigest, issuedAt: issuedAt, expiresAt: expiresAt, timeZoneIdentifier: timeZoneIdentifier, focus: focus)
        else { throw TrustedDayReflectionError.invalidAuthority }
    }

    private static func signature(planDigest: Data, sourceDigest: Data, issuedAt: Date, expiresAt: Date, timeZoneIdentifier: String, focus: [TrustedDayReflectionFocusEvidence]) -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let focusData = (try? encoder.encode(focus.sorted { $0.operationID.uuidString < $1.operationID.uuidString })) ?? Data()
        let data = reflectionDigest([planDigest, sourceDigest, Data(issuedAt.timeIntervalSinceReferenceDate.description.utf8), Data(expiresAt.timeIntervalSinceReferenceDate.description.utf8), Data(timeZoneIdentifier.utf8), focusData])
        return Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
    }

    /// Production stays unavailable until an integration adapter can verify a
    /// TD-50/51 plan proof and TD-57 ledger proof together.
    static func unavailable() -> TrustedDayReflectionAuthority? { nil }
}

#if DEBUG
enum TrustedDayReflectionFixtureAuthorityIssuer {
    static func issue(planDigest: Data, sourceDigest: Data, now: Date, expiresAt: Date, timeZoneIdentifier: String, focus: [TrustedDayReflectionFocusEvidence] = []) -> TrustedDayReflectionAuthority {
        .sealed(planDigest: planDigest, sourceDigest: sourceDigest, issuedAt: now, expiresAt: expiresAt, timeZoneIdentifier: timeZoneIdentifier, focus: focus)
    }
    static func tampered(_ authority: TrustedDayReflectionAuthority) -> TrustedDayReflectionAuthority {
        .init(planDigest: authority.planDigest, sourceDigest: authority.sourceDigest, issuedAt: authority.issuedAt, expiresAt: authority.expiresAt, timeZoneIdentifier: authority.timeZoneIdentifier, focus: authority.focus, tag: Data())
    }
}
#endif

struct TrustedDayReflectionInput: Equatable, Sendable {
    let authority: TrustedDayReflectionAuthority
    let window: TrustedDayReflectionWindow
    let startsAt: Date
    let endsAt: Date
    let planItems: [TrustedDayReflectionPlanItem]
    let explicitCheckIn: TrustedDayReflectionCheckIn?
}

struct TrustedDayReflectionCapability: Equatable, Sendable { fileprivate let id: UUID; fileprivate let intent: Data; fileprivate let expiresAt: Date; fileprivate let tag: Data }
struct TrustedDayReflectionReceipt: Codable, Equatable, Sendable { let operationID: UUID; let proposalID: UUID; let decision: TrustedDayReflectionReviewDecision; let before: TrustedDayCarryForwardProposal.State; let after: TrustedDayCarryForwardProposal.State; let sourceWasChanged: Bool }

private struct ReflectionCapability: Codable, Equatable { let id: UUID; let intent: Data; let expiresAt: Date; let tag: Data }
private struct ReflectionRecord: Codable {
    let receipt: TrustedDayReflectionReceipt
    let intent: Data
    let sequence: Int
    let beforeProposal: TrustedDayCarryForwardProposal
    let afterProposal: TrustedDayCarryForwardProposal
    var undone: Bool
}
private struct ReflectionState: Codable {
    var reflections: [UUID: TrustedDayReflection] = [:]
    /// Binding prevents a caller from changing check-in, source, window, or
    /// reviewed plan under an already-used reflection UUID.
    var reflectionIntents: [UUID: Data] = [:]
    var proposals: [UUID: TrustedDayCarryForwardProposal] = [:]
    var capabilities: [UUID: ReflectionCapability] = [:]
    var records: [UUID: ReflectionRecord] = [:]
    /// Consumed receipts must remain replayable after active compaction.
    var retiredRecords: [UUID: ReflectionRecord] = [:]
    /// Expired unused capability identities are terminal too.
    var retiredUnusedIDs: Set<UUID> = []
    var nextSequence = 1
}
private struct ReflectionEnvelope: Codable { let schema: Int; let data: Data; let tag: Data }

/// A local, sealed review ledger. Carry-forward is only a value in this ledger;
/// it cannot schedule work or change a source.
final class TrustedDayReflectionLedger {
    private static let schema = 2, maxActive = 64, maxRetired = 256
    private static let lock = NSLock()
    private let url: URL; private let key: SymmetricKey
    private var failNextWrite = false
    private init(url: URL, key: Data) { self.url = url; self.key = SymmetricKey(data: key) }
    static func unavailable() -> TrustedDayReflectionLedger? { nil }
    #if DEBUG
    static func createFixture(url: URL, key: Data) -> TrustedDayReflectionLedger? {
        guard key.count == 32, !FileManager.default.fileExists(atPath: url.path) else { return nil }
        let ledger = Self(url: url, key: key); return ledger.write(.init()) ? ledger : nil
    }
    static func openFixture(url: URL, key: Data) -> TrustedDayReflectionLedger? { let value = Self(url: url, key: key); return value.read() == nil ? nil : value }
    func simulateNextWriteFailure() { failNextWrite = true }
    #endif

    func reflect(id: UUID = UUID(), input: TrustedDayReflectionInput, now: Date) throws -> TrustedDayReflection {
        try transaction { state in
            try validate(input, now: now)
            let intent = reflectionIntent(input)
            if let existing = state.reflections[id] {
                guard state.reflectionIntents[id] == intent else { throw TrustedDayReflectionError.collision }
                return existing
            }
            guard state.reflections.count < Self.maxActive else { throw TrustedDayReflectionError.capacity }
            let items = input.planItems.map { item in
                let focusComplete = input.authority.focus.contains { $0.action == .completeSuggestion && $0.inputDigest == item.reviewedPlanDigest }
                let outcome: TrustedDayReflectionOutcome = item.sourceChangedOrUnavailable ? .unknown : (focusComplete ? .completed : (item.reportedOutcome ?? .unknown))
                return TrustedDayReflectionItem(planItemID: item.id, outcome: outcome, estimateSeconds: item.estimatedSeconds, actualSeconds: item.actualSeconds, evidenceDigest: reflectionDigest([item.reviewedPlanDigest, item.sourceEvidenceDigest]), needsReview: outcome == .unknown)
            }
            let result = TrustedDayReflection(id: id, window: input.window, startsAt: input.startsAt, endsAt: input.endsAt, timeZoneIdentifier: input.authority.timeZoneIdentifier, sourceDigest: input.authority.sourceDigest, items: items, checkIn: checked(input.explicitCheckIn))
            state.reflections[id] = result; state.reflectionIntents[id] = intent
            return result
        }
    }

    func proposeCarryForward(id: UUID = UUID(), reflectionID: UUID, itemID: UUID, proposedFor: Date) throws -> TrustedDayCarryForwardProposal {
        try transaction { state in
            guard let reflection = state.reflections[reflectionID], let item = reflection.items.first(where: { $0.planItemID == itemID }) else { throw TrustedDayReflectionError.reviewRequired }
            guard item.outcome != .completed, !item.needsReview else { throw TrustedDayReflectionError.reviewRequired }
            if let existing = state.proposals[id] { return existing }
            guard state.proposals.count < Self.maxActive else { throw TrustedDayReflectionError.capacity }
            let proposal = TrustedDayCarryForwardProposal(id: id, reflectionID: reflectionID, planItemID: itemID, proposedFor: proposedFor, evidenceDigest: item.evidenceDigest, state: .proposed, correctedValue: nil)
            state.proposals[id] = proposal; return proposal
        }
    }

    /// Read-only projection for the same in-app review that owns all decisions.
    func proposal(id: UUID) throws -> TrustedDayCarryForwardProposal {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard let state = read() else { throw TrustedDayReflectionError.corruptStore }
        guard let proposal = state.proposals[id] else { throw TrustedDayReflectionError.reviewRequired }
        return proposal
    }

    func issue(id: UUID = UUID(), proposal: TrustedDayCarryForwardProposal, decision: TrustedDayReflectionReviewDecision, now: Date) throws -> TrustedDayReflectionCapability {
        try transaction { state in
            retireExpiredCapabilities(&state, now: now)
            guard state.proposals[proposal.id] == proposal,
                  state.records[id] == nil,
                  state.retiredRecords[id] == nil,
                  !state.retiredUnusedIDs.contains(id) else { throw TrustedDayReflectionError.replay }
            let intent = reflectionDigest([Data(proposal.id.uuidString.utf8), Data(decision.rawValue.utf8), proposal.evidenceDigest])
            if let existing = state.capabilities[id] { guard existing.intent == intent else { throw TrustedDayReflectionError.collision }; return capability(existing) }
            guard state.capabilities.count < Self.maxActive else { throw TrustedDayReflectionError.capacity }
            let expires = now.addingTimeInterval(300), tag = capTag(id: id, intent: intent, expires: expires)
            let cap = ReflectionCapability(id: id, intent: intent, expiresAt: expires, tag: tag); state.capabilities[id] = cap; return capability(cap)
        }
    }

    func apply(_ capability: TrustedDayReflectionCapability, proposal: TrustedDayCarryForwardProposal, decision: TrustedDayReflectionReviewDecision, correction: String? = nil, now: Date) throws -> TrustedDayReflectionReceipt {
        try transaction { state in
            let intent = reflectionDigest([Data(proposal.id.uuidString.utf8), Data(decision.rawValue.utf8), proposal.evidenceDigest])
            if let existing = state.records[capability.id] ?? state.retiredRecords[capability.id] {
                guard existing.intent == intent else { throw TrustedDayReflectionError.collision }
                return existing.receipt
            }
            retireExpiredCapabilities(&state, now: now)
            guard capability.intent == intent, capability.tag == capTag(id: capability.id, intent: intent, expires: capability.expiresAt), now < capability.expiresAt else { throw TrustedDayReflectionError.expired }
            guard state.capabilities[capability.id] == .init(id: capability.id, intent: capability.intent, expiresAt: capability.expiresAt, tag: capability.tag) else {
                throw state.retiredUnusedIDs.contains(capability.id)
                    ? TrustedDayReflectionError.expired
                    : TrustedDayReflectionError.replay
            }
            guard let stored = state.proposals[proposal.id], stored == proposal else { throw TrustedDayReflectionError.reviewRequired }
            let before = stored.state; var next = stored
            switch decision {
            case .accept: guard stored.state == .proposed else { throw TrustedDayReflectionError.reviewRequired }; next = .init(id: stored.id, reflectionID: stored.reflectionID, planItemID: stored.planItemID, proposedFor: stored.proposedFor, evidenceDigest: stored.evidenceDigest, state: .accepted, correctedValue: nil)
            case .reject: guard stored.state == .proposed else { throw TrustedDayReflectionError.reviewRequired }; next = .init(id: stored.id, reflectionID: stored.reflectionID, planItemID: stored.planItemID, proposedFor: stored.proposedFor, evidenceDigest: stored.evidenceDigest, state: .rejected, correctedValue: nil)
            case .edit: guard stored.state == .proposed, let correction, !correction.isEmpty, correction.utf8.count <= 240 else { throw TrustedDayReflectionError.reviewRequired }; next = .init(id: stored.id, reflectionID: stored.reflectionID, planItemID: stored.planItemID, proposedFor: stored.proposedFor, evidenceDigest: stored.evidenceDigest, state: .proposed, correctedValue: correction)
            case .undo:
                let candidates = (state.records.map { ($0.key, $0.value, false) } + state.retiredRecords.map { ($0.key, $0.value, true) }).filter { $0.1.receipt.proposalID == stored.id && !$0.1.undone && $0.1.receipt.decision != .undo }.sorted { $0.1.sequence < $1.1.sequence }
                guard let original = candidates.last else { throw TrustedDayReflectionError.undoUnavailable }
                if original.2 { state.retiredRecords[original.0]?.undone = true } else { state.records[original.0]?.undone = true }
                next = original.1.beforeProposal
            }
            let receipt = TrustedDayReflectionReceipt(operationID: capability.id, proposalID: stored.id, decision: decision, before: before, after: next.state, sourceWasChanged: false)
            try makeRecordSlot(&state)
            let sequence = state.nextSequence; state.nextSequence += 1
            state.proposals[stored.id] = next; state.capabilities[capability.id] = nil; state.records[capability.id] = .init(receipt: receipt, intent: intent, sequence: sequence, beforeProposal: stored, afterProposal: next, undone: false)
            return receipt
        }
    }

    private func validate(_ input: TrustedDayReflectionInput, now: Date) throws {
        try input.authority.validate(at: now)
        guard input.startsAt < input.endsAt, input.startsAt >= input.authority.issuedAt, input.endsAt <= input.authority.expiresAt, Set(input.planItems.map(\.id)).count == input.planItems.count, input.planItems.allSatisfy({ $0.reviewedPlanDigest == input.authority.planDigest && !$0.sourceEvidenceDigest.isEmpty }) else { throw TrustedDayReflectionError.invalidAuthority }
        let duration = input.endsAt.timeIntervalSince(input.startsAt)
        let limit: TimeInterval = input.window == .daily ? 36 * 3_600 : 8 * 86_400
        guard duration <= limit else { throw TrustedDayReflectionError.outsideWindow }
        if let checkIn = input.explicitCheckIn { guard checkIn.observedAt >= input.startsAt, checkIn.observedAt <= input.endsAt, checkIn.note.utf8.count <= 240 else { throw TrustedDayReflectionError.reviewRequired } }
    }

    private func transaction<T>(_ body: (inout ReflectionState) throws -> T) throws -> T {
        Self.lock.lock(); defer { Self.lock.unlock() }
        guard var state = read() else { throw TrustedDayReflectionError.corruptStore }
        let old = state; let result = try body(&state)
        guard write(state) else { _ = old; throw TrustedDayReflectionError.writeFailed }; return result
    }
    private func write(_ state: ReflectionState) -> Bool {
        if failNextWrite { failNextWrite = false; return false }
        guard let data = try? JSONEncoder().encode(state) else { return false }
        let tag = Data(HMAC<SHA256>.authenticationCode(for: data, using: key))
        guard let output = try? JSONEncoder().encode(ReflectionEnvelope(schema: Self.schema, data: data, tag: tag)) else { return false }
        do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); try output.write(to: url, options: .atomic); return true } catch { return false }
    }
    private func read() -> ReflectionState? {
        guard let raw = try? Data(contentsOf: url), let envelope = try? JSONDecoder().decode(ReflectionEnvelope.self, from: raw), envelope.schema == Self.schema, HMAC<SHA256>.isValidAuthenticationCode(envelope.tag, authenticating: envelope.data, using: key), let state = try? JSONDecoder().decode(ReflectionState.self, from: envelope.data) else { return nil }
        return state
    }
    private func makeRecordSlot(_ state: inout ReflectionState) throws {
        guard state.records.count >= Self.maxActive else { return }
        guard terminalCount(state) < Self.maxRetired,
              let victim = state.records.keys.sorted(by: { $0.uuidString < $1.uuidString }).first,
              let record = state.records.removeValue(forKey: victim) else { throw TrustedDayReflectionError.capacity }
        state.retiredRecords[victim] = record
    }
    private func retireExpiredCapabilities(_ state: inout ReflectionState, now: Date) {
        let expired = state.capabilities.values.filter { now >= $0.expiresAt }.map(\.id).sorted { $0.uuidString < $1.uuidString }
        for id in expired {
            guard terminalCount(state) < Self.maxRetired else { return }
            state.capabilities[id] = nil; state.retiredUnusedIDs.insert(id)
        }
    }
    private func terminalCount(_ state: ReflectionState) -> Int {
        state.retiredRecords.count + state.retiredUnusedIDs.count
    }
    private func capability(_ value: ReflectionCapability) -> TrustedDayReflectionCapability { .init(id: value.id, intent: value.intent, expiresAt: value.expiresAt, tag: value.tag) }
    private func capTag(id: UUID, intent: Data, expires: Date) -> Data { Data(HMAC<SHA256>.authenticationCode(for: reflectionDigest([Data(id.uuidString.utf8), intent, Data(expires.timeIntervalSinceReferenceDate.description.utf8)]), using: key)) }
    private func checked(_ value: TrustedDayReflectionCheckIn?) -> TrustedDayReflectionCheckIn? { value }
    private func reflectionIntent(_ input: TrustedDayReflectionInput) -> Data {
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let items = (try? encoder.encode(input.planItems.sorted { $0.id.uuidString < $1.id.uuidString })) ?? Data()
        let checkIn = (try? encoder.encode(input.explicitCheckIn)) ?? Data()
        let focus = (try? encoder.encode(input.authority.focus.sorted { $0.operationID.uuidString < $1.operationID.uuidString })) ?? Data()
        return reflectionDigest([input.authority.planDigest, input.authority.sourceDigest, Data(input.window.rawValue.utf8), Data(input.startsAt.timeIntervalSinceReferenceDate.description.utf8), Data(input.endsAt.timeIntervalSinceReferenceDate.description.utf8), Data(input.authority.timeZoneIdentifier.utf8), items, checkIn, focus])
    }
}

private func reflectionDigest(_ values: [Data]) -> Data {
    var data = Data(); for value in values { var length = UInt64(value.count).bigEndian; data.append(Data(bytes: &length, count: MemoryLayout<UInt64>.size)); data.append(value) }; return Data(SHA256.hash(data: data))
}
