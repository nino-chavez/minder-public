import CryptoKit
import Darwin
import Foundation

/// TD-56 accepts one literal selection only. It has no inbox, thread history,
/// call-recording, source-write, or provider runtime.
enum TrustedDayFollowUpMaterialKind: String, Codable, CaseIterable, Sendable { case selectedNote, selectedText, transcriptExcerpt, documentExcerpt, sourceSummary, message, threadExcerpt, callNote }
enum TrustedDayFollowUpRetention: Codable, Equatable, Sendable { case deleteAfterDerivation; case retainUntil(Date) }
enum TrustedDayFollowUpClassification: String, Codable, Sendable { case actionable, nonAction, ambiguous }
enum TrustedDayFollowUpReview: String, Codable, Sendable { case edit, accept, reject, discard, correct }
enum TrustedDayFollowUpState: String, Codable, Sendable { case proposed, accepted, rejected, discarded, corrected, undone }

struct TrustedDayFollowUpMaterial: Codable, Equatable, Sendable {
    /// `kind` is explicit so call notes never collapse into a thread excerpt.
    /// `envelope` is passed to TD-63 reconciliation before TD-56 can derive.
    let kind: TrustedDayFollowUpMaterialKind; let envelope: SelectedCommunicationEnvelope
    var literalText: String { envelope.boundary.literalText }
    var startOffset: Int { envelope.boundary.startOffset }; var endOffset: Int { envelope.boundary.endOffset }
    func isCurrent(at now: Date) -> Bool { envelope.consent.affirmative && envelope.consent.grantedAt <= now && now < envelope.consent.expiresAt }
}
/// An exact TD-55 lifecycle proof. Its initializer is intentionally file-private;
/// only an adapter that already owns the immutable source snapshot/evidence may
/// provide it to follow-up derivation.
struct TrustedDayFollowUpCommitmentAuthority: Sendable {
    fileprivate let snapshot: CommitmentLifecycleSnapshot; fileprivate let authority: CommitmentLifecycleExactOccurrenceAuthority
    fileprivate let sourceSnapshot: SourceSnapshot; fileprivate let evidence: SourceEvidence
    fileprivate init(snapshot: CommitmentLifecycleSnapshot, authority: CommitmentLifecycleExactOccurrenceAuthority, sourceSnapshot: SourceSnapshot, evidence: SourceEvidence) { self.snapshot = snapshot; self.authority = authority; self.sourceSnapshot = sourceSnapshot; self.evidence = evidence }
    fileprivate func validate() throws { try CommitmentLifecycleValidator.validate(snapshot, authority: authority, sourceSnapshot: sourceSnapshot, evidence: evidence) }
}
/// Non-communication selected material uses the same literal-selection proof,
/// but deliberately cannot be constructed by a feature caller.
struct TrustedDayFollowUpLocalSelectionAuthority: Sendable { fileprivate let digest: String; fileprivate let kind: TrustedDayFollowUpMaterialKind; fileprivate let issuedAt, expiresAt: Date; fileprivate init(digest: String, kind: TrustedDayFollowUpMaterialKind, issuedAt: Date, expiresAt: Date) { self.digest = digest; self.kind = kind; self.issuedAt = issuedAt; self.expiresAt = expiresAt } }

struct TrustedDayFollowUpEvidence: Codable, Equatable, Sendable { let startOffset, endOffset: Int; let digest: Data }
struct TrustedDayFollowUpTextField: Codable, Equatable, Sendable { let value: String?; let evidence: [TrustedDayFollowUpEvidence]; let uncertain: Bool }
struct TrustedDayFollowUpDateField: Codable, Equatable, Sendable { let value: Date?; let evidence: [TrustedDayFollowUpEvidence]; let uncertain: Bool }
struct TrustedDayFollowUpDraft: Codable, Equatable, Sendable {
    let classification: TrustedDayFollowUpClassification; let task, decision, owner: TrustedDayFollowUpTextField; let date: TrustedDayFollowUpDateField
    /// A command can only be created by TD-30's typed human-reviewed contract.
    let providerAction: ReviewedProviderActionCommand?
}
struct TrustedDayFollowUpProposal: Codable, Equatable, Sendable {
    let id: UUID; let sourceCommitment: CommitmentLifecycleIdentity; let materialKind: TrustedDayFollowUpMaterialKind; let materialDigest: Data; let draft: TrustedDayFollowUpDraft; var state: TrustedDayFollowUpState; let correctionOf: UUID?
}
enum TrustedDayFollowUpReceiptKind: String, Codable, Sendable { case derive, review, handoff, result, undo }
struct TrustedDayFollowUpReceipt: Codable, Equatable, Sendable { let operationID: UUID; let digest: Data; let before, after: TrustedDayFollowUpProposal?; let kind: TrustedDayFollowUpReceiptKind; let sequence: Int; let undone: Bool; let recordedAt: Date }
/// This capability is issued and sealed by this store. A structurally similar
/// caller-created value cannot pass `recordActionResult` because its operation
/// receipt and digest must already exist in the sealed journal.
struct TrustedDayFollowUpActionHandoff: Codable, Equatable, Sendable { let operationID: UUID; let proposalID: UUID; let command: ReviewedProviderActionCommand; let reviewedAt: Date; let authorityDigest: Data }
/// A TD-56 action receipt records a reviewed TD-30 handoff result.  It never
/// performs the handoff; in particular, an uncertain provider result is only a
/// durable fact for later human recovery and is never treated as applied.
struct TrustedDayFollowUpActionReceipt: Codable, Equatable, Sendable { let operationID: UUID; let requestDigest: Data; let handoff: TrustedDayFollowUpActionHandoff; let result: ReviewedProviderActionResult; let recordedAt: Date; let correctionOf: UUID?; var isApplied: Bool { false } }
enum TrustedDayFollowUpError: Error, Equatable, Sendable { case unavailable, invalidMaterial, staleOrUnavailableEvidence, invalidDraft, silentAssignment, invalidReview, replay, collision, undoUnavailable, corruptStore, deletedStore, wrongKey, writeFailed, boundsExceeded, invalidActionHandoff, invalidActionResult }

struct TrustedDayFollowUpSeal { fileprivate let key: SymmetricKey }
struct TrustedDayFollowUpClock: Sendable { let now: @Sendable () -> Date }
#if DEBUG
enum TrustedDayFollowUpFixtureIssuer { static func seal() -> TrustedDayFollowUpSeal { .init(key: .init(size: .bits256)) }; static func clock(_ date: Date) -> TrustedDayFollowUpClock { .init(now: { date }) }; static func commitment(snapshot: CommitmentLifecycleSnapshot, authority: CommitmentLifecycleExactOccurrenceAuthority, sourceSnapshot: SourceSnapshot, evidence: SourceEvidence) -> TrustedDayFollowUpCommitmentAuthority { .init(snapshot: snapshot, authority: authority, sourceSnapshot: sourceSnapshot, evidence: evidence) }; static func localSelection(material: TrustedDayFollowUpMaterial, now: Date) -> TrustedDayFollowUpLocalSelectionAuthority { .init(digest: (try? ProviderActionContract.digest(material.envelope)) ?? "", kind: material.kind, issuedAt: now, expiresAt: now.addingTimeInterval(900)) } }
#endif

/// A compacted operation remains an exact, non-reissuable identity.  It retains
/// only reviewed proposal/result data, never a selected-material body.
private struct TD56RetiredOperation: Codable { let receipt: TrustedDayFollowUpReceipt; let handoff: TrustedDayFollowUpActionHandoff?; let action: TrustedDayFollowUpActionReceipt? }
private struct TD56State: Codable { var epoch = 0; var nextSequence = 1; var proposals: [UUID: TrustedDayFollowUpProposal] = [:]; var receipts: [UUID: TrustedDayFollowUpReceipt] = [:]; var retired: [UUID: TD56RetiredOperation] = [:]; var raw: [UUID: TrustedDayFollowUpMaterial] = [:]; var actions: [UUID: TrustedDayFollowUpActionReceipt] = [:]; var handoffs: [UUID: TrustedDayFollowUpActionHandoff] = [:] }
private struct TD56Envelope: Codable { let schema: Int; let tag: Data; let payload: Data }
private struct TD56DeriveBinding: Codable { let operationID, proposalID: UUID; let commitment: CommitmentLifecycleIdentity; let material: TrustedDayFollowUpMaterial; let retention: TrustedDayFollowUpRetention; let draft: TrustedDayFollowUpDraft }
private struct TD56ReviewBinding: Codable { let operationID, proposalID: UUID; let before: TrustedDayFollowUpProposal; let decision: TrustedDayFollowUpReview; let replacement: TrustedDayFollowUpDraft? }
private struct TD56HandoffBinding: Codable { let operationID, proposalID: UUID; let proposal: TrustedDayFollowUpProposal; let command: ReviewedProviderActionCommand }
private struct TD56ActionBinding: Codable { let operationID: UUID; let handoff: TrustedDayFollowUpActionHandoff; let result: ReviewedProviderActionResult; let correctionOf: UUID? }

/// This store is the only durable TD-56 truth. The raw envelope is held only
/// while review needs it; every receipt is digest-only and has no raw content.
final class TrustedDayCommitmentFollowUpStore {
    private static let lock = NSLock(); private static let schema = 4; private static let maxRecords = 256; private static let maxRetiredOperations = 512; private static let maximumRawRetention: TimeInterval = 24 * 60 * 60
    private let url: URL; private let seal: TrustedDayFollowUpSeal; private let clock: TrustedDayFollowUpClock; private var state: TD56State; private var failNextWrite = false
    private init(url: URL, seal: TrustedDayFollowUpSeal, clock: TrustedDayFollowUpClock, state: TD56State) { self.url = url; self.seal = seal; self.clock = clock; self.state = state }
    static func unavailable() -> TrustedDayCommitmentFollowUpStore? { nil }
    static func create(url: URL, seal: TrustedDayFollowUpSeal, clock: TrustedDayFollowUpClock) -> TrustedDayCommitmentFollowUpStore? { lock.lock(); defer { lock.unlock() }; try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); return try? withFileLock(url) { guard !FileManager.default.fileExists(atPath: url.path) else { return nil }; let value = TrustedDayCommitmentFollowUpStore(url: url, seal: seal, clock: clock, state: .init()); return value.persist() ? value : nil } }
    static func open(url: URL, seal: TrustedDayFollowUpSeal, clock: TrustedDayFollowUpClock) -> TrustedDayCommitmentFollowUpStore? { lock.lock(); defer { lock.unlock() }; guard let state = read(url, key: seal.key) else { return nil }; return .init(url: url, seal: seal, clock: clock, state: state) }
    /// Test seam: the next persistence attempt fails before any file replacement.
    func injectNextWriteFailure() { Self.lock.lock(); defer { Self.lock.unlock() }; failNextWrite = true }
    /// Explicitly starts a new bounded journal epoch.  Only terminal proposals
    /// with no provider-result receipt are eligible; pending, accepted, action,
    /// and raw-review records remain durable.  A caller must retry a rejected
    /// admission with a new operation ID after compaction, rather than having a
    /// normal day silently become permanently full.
    func compactHistory() throws { try mutate { state in
        let removable = state.proposals.values
            .filter { proposal in
                switch proposal.state { case .rejected, .discarded, .undone: return !state.actions.values.contains { $0.handoff.proposalID == proposal.id }; default: return false }
            }
            .sorted { left, right in
                let leftDate = state.receipts.values.filter { $0.after?.id == left.id }.map(\.recordedAt).min() ?? .distantPast
                let rightDate = state.receipts.values.filter { $0.after?.id == right.id }.map(\.recordedAt).min() ?? .distantPast
                return leftDate < rightDate
            }
        guard !removable.isEmpty else { throw TrustedDayFollowUpError.boundsExceeded }
        let removeIDs = Set(removable.prefix(max(1, removable.count / 2)).map(\.id))
        state.proposals = state.proposals.filter { !removeIDs.contains($0.key) }
        state.raw = state.raw.filter { !removeIDs.contains($0.key) }
        try Self.retire(state: &state, receiptIDs: Set(state.receipts.compactMap { removeIDs.contains($0.value.after?.id ?? $0.value.before?.id ?? UUID()) ? $0.key : nil }))
        state.receipts = state.receipts.filter { _, receipt in !removeIDs.contains(receipt.after?.id ?? receipt.before?.id ?? UUID()) }
        state.epoch += 1
    } }

    func derive(operationID: UUID, proposalID: UUID = UUID(), commitment: TrustedDayFollowUpCommitmentAuthority, material: TrustedDayFollowUpMaterial, selectionAuthority: SelectedCommunicationSelectionAuthority?, localAuthority: TrustedDayFollowUpLocalSelectionAuthority?, selectionState: SelectedCommunicationState, retention: TrustedDayFollowUpRetention, draft: TrustedDayFollowUpDraft) throws -> TrustedDayFollowUpProposal {
        let digest = try Self.digest(TD56DeriveBinding(operationID: operationID, proposalID: proposalID, commitment: commitment.snapshot.identity, material: material, retention: retention, draft: draft))
        return try mutate { state in
            if let receipt = Self.receipt(operationID, in: state) { guard receipt.digest == digest, let prior = receipt.after, !receipt.undone else { throw TrustedDayFollowUpError.collision }; return prior }
            let now = clock.now(); try commitment.validate()
            switch material.kind {
            case .message, .threadExcerpt, .callNote:
                let selected = SelectedCommunicationIntake.reconcile(material.envelope, authority: selectionAuthority, into: selectionState, now: now)
                guard case let .accepted(accepted) = selected.1, accepted.boundary?.kind == material.envelope.boundary.kind, accepted.contentDigest == Self.hex(Self.contentDigest(material.literalText)) else { throw TrustedDayFollowUpError.unavailable }
            case .selectedNote, .selectedText, .transcriptExcerpt, .documentExcerpt, .sourceSummary:
                guard let localAuthority, localAuthority.kind == material.kind, localAuthority.issuedAt <= now, now < localAuthority.expiresAt, localAuthority.expiresAt <= localAuthority.issuedAt.addingTimeInterval(900), localAuthority.digest == (try? ProviderActionContract.digest(material.envelope)) else { throw TrustedDayFollowUpError.unavailable }
            }
            try validate(material: material, commitment: commitment.snapshot, retention: retention, draft: draft, now: now)
            // Capacity is epoch-bounded. Terminal history is compacted before a
            // new request is refused, so an ordinary day cannot brick itself.
            if state.proposals.count >= Self.maxRecords || state.receipts.count >= Self.maxRecords { try Self.compact(&state) }
            guard state.proposals.count < Self.maxRecords, state.receipts.count < Self.maxRecords else { throw TrustedDayFollowUpError.boundsExceeded }
            let proposal = TrustedDayFollowUpProposal(id: proposalID, sourceCommitment: commitment.snapshot.identity, materialKind: material.kind, materialDigest: Self.contentDigest(material.literalText), draft: draft, state: .proposed, correctionOf: nil)
            guard state.proposals[proposalID] == nil else { throw TrustedDayFollowUpError.collision }
            state.proposals[proposalID] = proposal
            // Raw content cannot survive a derivation unless a named retention window needs it.
            if case let .retainUntil(until) = retention, until > now { state.raw[proposalID] = material }
            let sequence = state.nextSequence; state.nextSequence += 1
            state.receipts[operationID] = .init(operationID: operationID, digest: digest, before: nil, after: proposal, kind: .derive, sequence: sequence, undone: false, recordedAt: now)
            return proposal
        }
    }
    func review(operationID: UUID, proposalID: UUID, decision: TrustedDayFollowUpReview, replacement: TrustedDayFollowUpDraft? = nil, commitment: TrustedDayFollowUpCommitmentAuthority? = nil) throws -> TrustedDayFollowUpProposal {
        return try mutate { state in
            if let receipt = Self.receipt(operationID, in: state) {
                guard let recordedBefore = receipt.before ?? receipt.after else { throw TrustedDayFollowUpError.collision }
                let digest = try Self.digest(TD56ReviewBinding(operationID: operationID, proposalID: proposalID, before: recordedBefore, decision: decision, replacement: replacement))
                guard receipt.digest == digest, let prior = receipt.after, !receipt.undone else { throw TrustedDayFollowUpError.collision }
                return prior
            }
            let now = clock.now()
            guard let before = state.proposals[proposalID], before.state == .proposed || before.state == .corrected else { throw TrustedDayFollowUpError.invalidReview }
            // Accepting creates a new durable claim. Re-check the exact
            // occurrence and source evidence at that point, not just derive.
            if decision == .accept {
                guard let commitment, commitment.snapshot.identity == before.sourceCommitment else { throw TrustedDayFollowUpError.staleOrUnavailableEvidence }
                try commitment.validate()
            }
            let digest = try Self.digest(TD56ReviewBinding(operationID: operationID, proposalID: proposalID, before: before, decision: decision, replacement: replacement))
            var after = before
            switch decision {
            case .edit, .correct:
                guard let replacement, let material = state.raw[proposalID] else { throw TrustedDayFollowUpError.invalidReview }; try Self.validate(draft: replacement, material: material)
                after = .init(id: before.id, sourceCommitment: before.sourceCommitment, materialKind: before.materialKind, materialDigest: before.materialDigest, draft: replacement, state: .corrected, correctionOf: before.id)
            case .accept: after.state = .accepted
            case .reject: after.state = .rejected
            case .discard: after.state = .discarded
            }
            state.proposals[proposalID] = after
            // Corrected review needs the literal selection for evidence checks;
            // accepted/rejected/discarded selections are purged immediately.
            if decision != .edit && decision != .correct { state.raw.removeValue(forKey: proposalID) }
            let sequence = state.nextSequence; state.nextSequence += 1
            state.receipts[operationID] = .init(operationID: operationID, digest: digest, before: before, after: after, kind: .review, sequence: sequence, undone: false, recordedAt: now)
            return after
        }
    }
    func undo(operationID: UUID) throws -> TrustedDayFollowUpProposal? { try mutate { state in guard var receipt = state.receipts[operationID] else { throw TrustedDayFollowUpError.undoUnavailable }; if receipt.undone { return receipt.before }; guard receipt.kind != .handoff && receipt.kind != .result, let affected = receipt.after?.id ?? receipt.before?.id, !state.actions.values.contains(where: { $0.handoff.proposalID == affected }) else { throw TrustedDayFollowUpError.undoUnavailable }; if let before = receipt.before { state.proposals[before.id] = before } else if let after = receipt.after { state.proposals.removeValue(forKey: after.id); state.raw.removeValue(forKey: after.id) }; receipt = .init(operationID: receipt.operationID, digest: receipt.digest, before: receipt.before, after: receipt.after, kind: receipt.kind, sequence: receipt.sequence, undone: true, recordedAt: receipt.recordedAt); state.receipts[operationID] = receipt; return receipt.before } }
    func proposal(id: UUID) throws -> TrustedDayFollowUpProposal { try mutate(readOnly: true) { state in guard let value = state.proposals[id] else { throw TrustedDayFollowUpError.unavailable }; return value } }
    func hasRawMaterial(id: UUID) throws -> Bool { try mutate(readOnly: true) { $0.raw[id] != nil } }
    func reviewedAction(operationID: UUID, proposalID: UUID, commitment: TrustedDayFollowUpCommitmentAuthority) throws -> TrustedDayFollowUpActionHandoff {
        try mutate { state in
            let now = clock.now()
            guard let proposal = state.proposals[proposalID], proposal.state == .accepted, proposal.sourceCommitment == commitment.snapshot.identity else { throw TrustedDayFollowUpError.invalidActionHandoff }
            try commitment.validate()
            guard let command = proposal.draft.providerAction else { throw TrustedDayFollowUpError.invalidActionHandoff }
            let digest = try Self.digest(TD56HandoffBinding(operationID: operationID, proposalID: proposalID, proposal: proposal, command: command))
            if let existing = state.handoffs[operationID] {
                guard existing.proposalID == proposalID, existing.authorityDigest == digest else { throw TrustedDayFollowUpError.collision }
                return existing
            }
            if let retired = state.retired[operationID] {
                guard retired.receipt.digest == digest, let handoff = retired.handoff else { throw TrustedDayFollowUpError.collision }
                return handoff
            }
            guard state.receipts[operationID] == nil, command.isExecutable(at: now), command.target.exactSourceID == proposal.sourceCommitment.sourceID.rawValue, command.target.exactRecordID == proposal.sourceCommitment.recordID, command.target.occurrenceID == proposal.sourceCommitment.occurrenceID.rawValue, command.target.sourceVersion == proposal.sourceCommitment.sourceVersion else { throw TrustedDayFollowUpError.invalidActionHandoff }
            let handoff = TrustedDayFollowUpActionHandoff(operationID: operationID, proposalID: proposalID, command: command, reviewedAt: now, authorityDigest: digest)
            state.handoffs[operationID] = handoff
            let sequence = state.nextSequence; state.nextSequence += 1
            state.receipts[operationID] = .init(operationID: operationID, digest: digest, before: proposal, after: proposal, kind: .handoff, sequence: sequence, undone: false, recordedAt: now)
            return handoff
        }
    }
    func recordActionResult(operationID: UUID, handoff: TrustedDayFollowUpActionHandoff, result: ReviewedProviderActionResult, commitment: TrustedDayFollowUpCommitmentAuthority, correctionOf: UUID? = nil) throws -> TrustedDayFollowUpActionReceipt {
        let requestDigest = try Self.digest(TD56ActionBinding(operationID: operationID, handoff: handoff, result: result, correctionOf: correctionOf))
        return try mutate { state in
            if let prior = state.actions[operationID] ?? state.retired[operationID]?.action { guard prior.requestDigest == requestDigest else { throw TrustedDayFollowUpError.collision }; return prior }
            let now = clock.now()
            if state.actions.count >= Self.maxRecords { try Self.compactResolvedActions(&state) }
            guard state.actions.count < Self.maxRecords, state.handoffs[handoff.operationID] == handoff, state.receipts[handoff.operationID]?.kind == .handoff, let proposal = state.proposals[handoff.proposalID], proposal.state == .accepted, proposal.sourceCommitment == commitment.snapshot.identity, handoff.command.isExecutable(at: now), result.isValid(comparedWith: handoff.command.target.sourceVersion) else { throw TrustedDayFollowUpError.invalidActionResult }
            try commitment.validate()
            if let correctionOf { guard let original = state.actions[correctionOf], original.handoff.proposalID == handoff.proposalID else { throw TrustedDayFollowUpError.invalidActionResult } }
            let receipt = TrustedDayFollowUpActionReceipt(operationID: operationID, requestDigest: requestDigest, handoff: handoff, result: result, recordedAt: now, correctionOf: correctionOf)
            state.actions[operationID] = receipt
            let sequence = state.nextSequence; state.nextSequence += 1
            state.receipts[operationID] = .init(operationID: operationID, digest: requestDigest, before: proposal, after: proposal, kind: .result, sequence: sequence, undone: false, recordedAt: now)
            return receipt
        }
    }

    private func mutate<T>(readOnly: Bool = false, _ body: (inout TD56State) throws -> T) throws -> T { Self.lock.lock(); defer { Self.lock.unlock() }; return try Self.withFileLock(url) { guard let reloaded = Self.read(url, key: seal.key) else { throw FileManager.default.fileExists(atPath: url.path) ? TrustedDayFollowUpError.corruptStore : .deletedStore }; let purged = Self.purge(reloaded, now: clock.now()); state = purged; let old = state; let didPurge = purged.raw.count != reloaded.raw.count; let value = try body(&state); if (!readOnly || didPurge) && !persist() { state = old; throw TrustedDayFollowUpError.writeFailed }; return value } }
    private func persist() -> Bool { if failNextWrite { failNextWrite = false; return false }; guard Self.validate(state), let raw = try? Self.encoder.encode(state) else { return false }; let tag = Data(HMAC<SHA256>.authenticationCode(for: raw, using: seal.key)); guard let file = try? Self.encoder.encode(TD56Envelope(schema: Self.schema, tag: tag, payload: raw)) else { return false }; do { try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true); try file.write(to: url, options: .atomic); return true } catch { return false } }
    private static var encoder: JSONEncoder { let value = JSONEncoder(); value.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]; return value }
    private static func read(_ url: URL, key: SymmetricKey) -> TD56State? { guard let data = try? Data(contentsOf: url), let file = try? JSONDecoder().decode(TD56Envelope.self, from: data), file.schema == schema, HMAC<SHA256>.isValidAuthenticationCode(file.tag, authenticating: file.payload, using: key), let state = try? JSONDecoder().decode(TD56State.self, from: file.payload), validate(state) else { return nil }; return state }
    private static func purge(_ state: TD56State, now: Date) -> TD56State { var next = state; for (id, material) in state.raw where !material.isCurrent(at: now) { next.raw.removeValue(forKey: id) }; return next }
    private static func compact(_ state: inout TD56State) throws {
        let removable = state.proposals.values.filter { proposal in
            (proposal.state == .rejected || proposal.state == .discarded || proposal.state == .undone)
                && !state.actions.values.contains(where: { action in action.handoff.proposalID == proposal.id })
        }.prefix(max(1, state.proposals.count / 2))
        guard !removable.isEmpty else { throw TrustedDayFollowUpError.boundsExceeded }
        let ids = Set(removable.map(\.id))
        let receiptIDs = Set(state.receipts.compactMap { ids.contains($0.value.after?.id ?? $0.value.before?.id ?? UUID()) ? $0.key : nil })
        try retire(state: &state, receiptIDs: receiptIDs)
        state.proposals = state.proposals.filter { !ids.contains($0.key) }; state.raw = state.raw.filter { !ids.contains($0.key) }; state.receipts = state.receipts.filter { !receiptIDs.contains($0.key) }; state.handoffs = state.handoffs.filter { !ids.contains($0.value.proposalID) }; state.epoch += 1
    }
    private static func compactResolvedActions(_ state: inout TD56State) throws {
        let candidates = state.actions.values.filter { receipt in
            if case .uncertain = receipt.result { return false }
            return true
        }.sorted { $0.recordedAt < $1.recordedAt }.prefix(max(1, state.actions.count / 2))
        guard !candidates.isEmpty else { throw TrustedDayFollowUpError.boundsExceeded }
        let ids = Set(candidates.map(\.operationID)); let handoffIDs = Set(candidates.map { $0.handoff.operationID })
        try retire(state: &state, receiptIDs: ids.union(handoffIDs))
        state.actions = state.actions.filter { !ids.contains($0.key) }
        state.handoffs = state.handoffs.filter { !handoffIDs.contains($0.key) }
        state.receipts = state.receipts.filter { !ids.contains($0.key) && !handoffIDs.contains($0.key) }
        state.epoch += 1
    }
    private static func receipt(_ operationID: UUID, in state: TD56State) -> TrustedDayFollowUpReceipt? { state.receipts[operationID] ?? state.retired[operationID]?.receipt }
    private static func retire(state: inout TD56State, receiptIDs: Set<UUID>) throws {
        let receipts = receiptIDs.compactMap { state.receipts[$0] }
        guard !receipts.contains(where: { state.retired[$0.operationID] != nil }), state.retired.count + receipts.count <= maxRetiredOperations else { throw TrustedDayFollowUpError.boundsExceeded }
        for receipt in receipts { state.retired[receipt.operationID] = .init(receipt: receipt, handoff: state.handoffs[receipt.operationID], action: state.actions[receipt.operationID]) }
    }
    private static func validate(_ state: TD56State) -> Bool { state.epoch >= 0 && state.nextSequence > 0 && state.proposals.count <= maxRecords && state.receipts.count <= maxRecords && state.retired.count <= maxRetiredOperations && state.actions.count <= maxRecords && state.proposals.allSatisfy { $0.key == $0.value.id && $0.value.materialDigest.count == 32 } && state.receipts.allSatisfy { $0.key == $0.value.operationID && $0.value.digest.count == 32 && $0.value.sequence > 0 && ($0.value.before?.id == $0.value.after?.id || $0.value.before == nil || $0.value.after == nil) } && state.retired.allSatisfy { key, retired in key == retired.receipt.operationID && retired.receipt.digest.count == 32 && state.receipts[key] == nil && (retired.handoff == nil || retired.receipt.kind == .handoff) && (retired.action == nil || (retired.receipt.kind == .result && retired.action?.operationID == key)) } && Set((Array(state.receipts.values) + state.retired.values.map(\.receipt)).map(\.sequence)).count == state.receipts.count + state.retired.count && state.raw.allSatisfy { state.proposals[$0.key]?.materialDigest == contentDigest($0.value.literalText) } && state.handoffs.allSatisfy { state.receipts[$0.key]?.kind == .handoff && state.proposals[$0.value.proposalID]?.state == .accepted } && state.actions.allSatisfy { $0.key == $0.value.operationID && $0.value.requestDigest.count == 32 && state.handoffs[$0.value.handoff.operationID] == $0.value.handoff && state.receipts[$0.key]?.kind == .result && state.proposals[$0.value.handoff.proposalID]?.state == .accepted } }
    private func validate(material: TrustedDayFollowUpMaterial, commitment: CommitmentLifecycleSnapshot, retention: TrustedDayFollowUpRetention, draft: TrustedDayFollowUpDraft, now: Date) throws { guard material.literalText.utf8.count <= 12_000, material.literalText.unicodeScalars.allSatisfy({ $0.value >= 0x20 || $0.value == 9 || $0.value == 10 }), material.startOffset >= 0, material.endOffset > material.startOffset, material.endOffset <= material.literalText.utf8.count, Self.utf8Boundary(material.startOffset, in: material.literalText), Self.utf8Boundary(material.endOffset, in: material.literalText) else { throw TrustedDayFollowUpError.invalidMaterial }; if case let .retainUntil(until) = retention, until <= now || until > now.addingTimeInterval(Self.maximumRawRetention) { throw TrustedDayFollowUpError.invalidMaterial }; guard material.isCurrent(at: now), commitment.observedAt <= now, commitment.providerState != .canceled else { throw TrustedDayFollowUpError.staleOrUnavailableEvidence }; try Self.validate(draft: draft, material: material) }
    private static func validate(draft: TrustedDayFollowUpDraft, material: TrustedDayFollowUpMaterial) throws {
        let fields = draft.task.evidence + draft.decision.evidence + draft.owner.evidence + draft.date.evidence
        let digest = contentDigest(material.literalText)
        guard fields.allSatisfy({ $0.startOffset >= material.startOffset && $0.endOffset <= material.endOffset && $0.startOffset < $0.endOffset && $0.digest == digest && utf8Boundary($0.startOffset, in: material.literalText) && utf8Boundary($0.endOffset, in: material.literalText) }) else { throw TrustedDayFollowUpError.invalidDraft }
        if draft.owner.value == nil { guard draft.owner.uncertain else { throw TrustedDayFollowUpError.silentAssignment } }
        // A claimed value must be attributable. Empty evidence is allowed only
        // for an explicitly uncertain (therefore non-assertive) field.
        let claimed = [(draft.task.value, draft.task.evidence, draft.task.uncertain), (draft.decision.value, draft.decision.evidence, draft.decision.uncertain), (draft.owner.value, draft.owner.evidence, draft.owner.uncertain)]
        guard claimed.allSatisfy({ $0.0 == nil ? $0.2 : !$0.1.isEmpty }), draft.date.value == nil ? draft.date.uncertain : !draft.date.evidence.isEmpty else { throw TrustedDayFollowUpError.invalidDraft }
        if draft.date.value == nil { guard draft.date.uncertain else { throw TrustedDayFollowUpError.invalidDraft } }
        switch draft.classification {
        case .actionable:
            guard (draft.task.value != nil || draft.decision.value != nil), draft.providerAction == nil || (!draft.owner.uncertain && !draft.date.uncertain) else { throw TrustedDayFollowUpError.invalidDraft }
        case .nonAction, .ambiguous:
            guard draft.providerAction == nil else { throw TrustedDayFollowUpError.invalidDraft }
            if draft.classification == .nonAction { guard draft.task.value == nil, draft.decision.value == nil else { throw TrustedDayFollowUpError.invalidDraft } }
            if draft.classification == .ambiguous { guard draft.owner.uncertain || draft.date.uncertain || draft.task.uncertain || draft.decision.uncertain else { throw TrustedDayFollowUpError.invalidDraft } }
        }
    }
    private static func contentDigest(_ value: String) -> Data { Data(SHA256.hash(data: Data(value.utf8))) }
    private static func hex(_ value: Data) -> String { value.map { String(format: "%02x", $0) }.joined() }
    private static func utf8Boundary(_ offset: Int, in value: String) -> Bool { offset >= 0 && offset <= value.utf8.count && (offset == value.utf8.count || value.utf8.index(value.utf8.startIndex, offsetBy: offset).samePosition(in: value) != nil) }
    private static func digest<T: Encodable>(_ value: T) throws -> Data { Data(SHA256.hash(data: try encoder.encode(value))) }
    private static func withFileLock<T>(_ url: URL, _ body: () throws -> T) throws -> T { let lockURL = url.appendingPathExtension("lock"); let descriptor = Darwin.open(lockURL.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR); guard descriptor >= 0 else { throw TrustedDayFollowUpError.corruptStore }; defer { Darwin.close(descriptor) }; guard Darwin.lockf(descriptor, F_LOCK, 0) == 0 else { throw TrustedDayFollowUpError.corruptStore }; defer { _ = Darwin.lockf(descriptor, F_ULOCK, 0) }; return try body() }
}
