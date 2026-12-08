import CryptoKit
import Foundation

/// Feature-off, value-only intake for one person-selected communication. These
/// values cannot read a mailbox, conversation, call history, or provider.
enum SelectedCommunicationKind: String, Codable, Sendable { case message, threadExcerpt, callNote }

nonisolated struct SelectedCommunicationID: Codable, Hashable, Sendable {
    let rawValue: String
}

struct SelectedCommunicationPointer: Codable, Equatable, Sendable {
    let sourceAppID: SelectedCommunicationID
    let accountID: SelectedCommunicationID
    let conversationID: SelectedCommunicationID
    let itemID: SelectedCommunicationID
}

/// The literal text and offsets supplied by the person. There is no model-made
/// expansion to the rest of the item, thread, inbox, or call recording.
struct SelectedCommunicationBoundary: Codable, Equatable, Sendable {
    let kind: SelectedCommunicationKind
    let itemID: SelectedCommunicationID
    let startOffset: Int
    let endOffset: Int
    let literalText: String
}

struct SelectedCommunicationLinkBack: Codable, Equatable, Sendable {
    /// An app-owned opaque route, never a provider URL, title, participant, or content.
    let opaqueRouteID: SelectedCommunicationID
}

struct SelectedCommunicationConsent: Codable, Equatable, Sendable {
    let consentID: SelectedCommunicationID
    let affirmative: Bool
    let grantedAt: Date
    let expiresAt: Date
}

struct SelectedCommunicationEnvelope: Codable, Equatable, Sendable {
    let operationID: SelectedCommunicationID
    let pointer: SelectedCommunicationPointer
    let boundary: SelectedCommunicationBoundary
    let linkBack: SelectedCommunicationLinkBack?
    let consent: SelectedCommunicationConsent
}

/// Opaque, exact-selection authority. Production issuance is deliberately absent.
struct SelectedCommunicationSelectionAuthority: Equatable, Sendable {
    let authorityID: SelectedCommunicationID
    let envelopeDigest: String
    let issuedAt: Date
    let expiresAt: Date

    init(authorityID: SelectedCommunicationID, envelopeDigest: String, issuedAt: Date, expiresAt: Date) {
        self.authorityID = authorityID
        self.envelopeDigest = envelopeDigest
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
    }

    static func runtimeAuthority() -> SelectedCommunicationSelectionAuthority? { nil }
}

#if DEBUG
/// Test-only issuer. It is not a source integration or production authority.
enum SelectedCommunicationFixtureAuthorityIssuer {
    static func issue(envelope: SelectedCommunicationEnvelope, authorityID: SelectedCommunicationID, issuedAt: Date, expiresAt: Date) -> SelectedCommunicationSelectionAuthority {
        .init(authorityID: authorityID, envelopeDigest: SelectedCommunicationCanonical.digest(envelope), issuedAt: issuedAt, expiresAt: expiresAt)
    }
}
#endif

enum SelectedCommunicationReviewDecision: String, Codable, Sendable { case correct, discard, save }
enum SelectedCommunicationDraftStatus: String, Codable, Sendable { case pendingReview, corrected, discarded, saved, deleted }

struct SelectedCommunicationDraft: Codable, Equatable, Sendable {
    let operationID: SelectedCommunicationID
    let pointer: SelectedCommunicationPointer
    let boundary: SelectedCommunicationBoundary?
    let linkBack: SelectedCommunicationLinkBack
    let contentDigest: String
    let retentionExpiresAt: Date
    let status: SelectedCommunicationDraftStatus
    let correctionText: String?
}

struct SelectedCommunicationState: Codable, Equatable, Sendable {
    var operations: [SelectedCommunicationID: String] = [:]
    /// New operations that matched an already accepted exact selection. Keeping
    /// their digest makes a retry idempotent instead of turning into a collision.
    var deduplicatedOperations: [SelectedCommunicationID: String] = [:]
    var authorityUses: [SelectedCommunicationID: String] = [:]
    var consentUses: [SelectedCommunicationID: String] = [:]
    var dedupeKeys: Set<String> = []
    var operationPointers: [SelectedCommunicationID: SelectedCommunicationPointer] = [:]
    var drafts: [SelectedCommunicationID: SelectedCommunicationDraft] = [:]

    init(operations: [SelectedCommunicationID: String] = [:], deduplicatedOperations: [SelectedCommunicationID: String] = [:], authorityUses: [SelectedCommunicationID: String] = [:], consentUses: [SelectedCommunicationID: String] = [:], dedupeKeys: Set<String> = [], operationPointers: [SelectedCommunicationID: SelectedCommunicationPointer] = [:], drafts: [SelectedCommunicationID: SelectedCommunicationDraft] = [:]) {
        self.operations = operations
        self.deduplicatedOperations = deduplicatedOperations
        self.authorityUses = authorityUses
        self.consentUses = consentUses
        self.dedupeKeys = dedupeKeys
        self.operationPointers = operationPointers
        self.drafts = drafts
    }

    /// Decoding is a persistence boundary: expired raw literals and corrections
    /// are removed before the restored state can be returned to a caller.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            operations: try values.decodeIfPresent([SelectedCommunicationID: String].self, forKey: .operations) ?? [:],
            deduplicatedOperations: try values.decodeIfPresent([SelectedCommunicationID: String].self, forKey: .deduplicatedOperations) ?? [:],
            authorityUses: try values.decodeIfPresent([SelectedCommunicationID: String].self, forKey: .authorityUses) ?? [:],
            consentUses: try values.decodeIfPresent([SelectedCommunicationID: String].self, forKey: .consentUses) ?? [:],
            dedupeKeys: try values.decodeIfPresent(Set<String>.self, forKey: .dedupeKeys) ?? [],
            operationPointers: try values.decodeIfPresent([SelectedCommunicationID: SelectedCommunicationPointer].self, forKey: .operationPointers) ?? [:],
            drafts: try values.decodeIfPresent([SelectedCommunicationID: SelectedCommunicationDraft].self, forKey: .drafts) ?? [:]
        )
        self = purged(at: .now)
    }

    static func reload(_ data: Data, now: Date) throws -> SelectedCommunicationState {
        try JSONDecoder().decode(Self.self, from: data).purged(at: now)
    }

    fileprivate func purged(at now: Date) -> SelectedCommunicationState {
        var next = self
        for (operationID, draft) in drafts where draft.retentionExpiresAt <= now {
            next.drafts[operationID] = .init(operationID: draft.operationID, pointer: draft.pointer, boundary: nil, linkBack: draft.linkBack, contentDigest: draft.contentDigest, retentionExpiresAt: draft.retentionExpiresAt, status: .deleted, correctionText: nil)
        }
        return next
    }
}

enum SelectedCommunicationRejection: Error, Equatable, Sendable {
    case featureOff, invalidEnvelope, missingLinkBack, invalidAuthority, expiredAuthority
    case consentNotYetGranted, consentExpired, authorityReplay, operationCollision, consentReplay, consentCollision, duplicateSelection
    case missingDraft, invalidDecision, expiredRetention
}

enum SelectedCommunicationIntakeResult: Equatable, Sendable {
    case accepted(SelectedCommunicationDraft)
    case deduplicated
    case replay(SelectedCommunicationDraft)
    case rejected(SelectedCommunicationRejection)
}

enum SelectedCommunicationIntake {
    static let maximumAuthorityLifetime: TimeInterval = 15 * 60
    static let maximumRetention: TimeInterval = 24 * 60 * 60

    static func reconcile(
        _ envelope: SelectedCommunicationEnvelope,
        authority: SelectedCommunicationSelectionAuthority?,
        into state: SelectedCommunicationState,
        now: Date
    ) -> (SelectedCommunicationState, SelectedCommunicationIntakeResult) {
        let current = state.purged(at: now)
        guard let authority else { return (current, .rejected(.featureOff)) }
        guard valid(envelope) else { return (current, .rejected(envelope.linkBack == nil ? .missingLinkBack : .invalidEnvelope)) }
        let digest = SelectedCommunicationCanonical.digest(envelope)
        guard authority.issuedAt <= now, now < authority.expiresAt, authority.expiresAt <= authority.issuedAt.addingTimeInterval(maximumAuthorityLifetime), authority.envelopeDigest == digest else {
            return (current, .rejected(authority.expiresAt <= now ? .expiredAuthority : .invalidAuthority))
        }
        guard envelope.consent.grantedAt <= now else { return (current, .rejected(.consentNotYetGranted)) }
        guard now < envelope.consent.expiresAt else { return (current, .rejected(.consentExpired)) }
        if let previous = current.operations[envelope.operationID] {
            guard previous == digest, let draft = current.drafts[envelope.operationID] else { return (current, .rejected(.operationCollision)) }
            return (current, .replay(draft))
        }
        if let previous = current.deduplicatedOperations[envelope.operationID] {
            return previous == digest ? (current, .deduplicated) : (current, .rejected(.operationCollision))
        }
        if let previous = current.authorityUses[authority.authorityID] { return (current, .rejected(previous == digest ? .authorityReplay : .invalidAuthority)) }
        if let previous = current.consentUses[envelope.consent.consentID] { return (current, .rejected(previous == digest ? .consentReplay : .consentCollision)) }

        let dedupeKey = SelectedCommunicationCanonical.dedupeKey(envelope)
        var next = current
        next.authorityUses[authority.authorityID] = digest
        next.consentUses[envelope.consent.consentID] = digest
        guard !next.dedupeKeys.contains(dedupeKey) else {
            next.deduplicatedOperations[envelope.operationID] = digest
            next.operationPointers[envelope.operationID] = envelope.pointer
            return (next, .deduplicated)
        }
        next.operations[envelope.operationID] = digest
        next.operationPointers[envelope.operationID] = envelope.pointer
        let draft = SelectedCommunicationDraft(operationID: envelope.operationID, pointer: envelope.pointer, boundary: envelope.boundary, linkBack: envelope.linkBack!, contentDigest: SelectedCommunicationCanonical.contentDigest(envelope.boundary.literalText), retentionExpiresAt: envelope.consent.expiresAt, status: .pendingReview, correctionText: nil)
        next.dedupeKeys.insert(dedupeKey)
        next.drafts[envelope.operationID] = draft
        return (next, .accepted(draft))
    }

    static func decide(
        _ decision: SelectedCommunicationReviewDecision,
        operationID: SelectedCommunicationID,
        correctionText: String? = nil,
        into state: SelectedCommunicationState,
        now: Date
    ) -> (SelectedCommunicationState, SelectedCommunicationIntakeResult) {
        let current = state.purged(at: now)
        guard var draft = current.drafts[operationID] else { return (current, .rejected(.missingDraft)) }
        guard draft.status != .deleted else { return (current, .accepted(draft)) }
        guard draft.status == .pendingReview || draft.status == .corrected else { return (current, .rejected(.invalidDecision)) }
        var next = current
        switch decision {
        case .correct:
            guard let correctionText, !correctionText.isEmpty else { return (current, .rejected(.invalidDecision)) }
            draft = .init(operationID: draft.operationID, pointer: draft.pointer, boundary: draft.boundary, linkBack: draft.linkBack, contentDigest: draft.contentDigest, retentionExpiresAt: draft.retentionExpiresAt, status: .corrected, correctionText: correctionText)
        case .discard:
            draft = discarded(draft)
        case .save:
            draft = .init(operationID: draft.operationID, pointer: draft.pointer, boundary: nil, linkBack: draft.linkBack, contentDigest: draft.contentDigest, retentionExpiresAt: draft.retentionExpiresAt, status: .saved, correctionText: draft.correctionText)
        }
        next.drafts[operationID] = draft
        return (next, .accepted(draft))
    }

    static func delete(operationID: SelectedCommunicationID, from state: SelectedCommunicationState) -> (SelectedCommunicationState, SelectedCommunicationIntakeResult) {
        let current = state.purged(at: .now)
        guard let draft = current.drafts[operationID] else { return (current, .rejected(.missingDraft)) }
        if draft.status == .deleted { return (current, .accepted(draft)) }
        var next = current
        let deletedDraft = deleted(draft)
        next.drafts[operationID] = deletedDraft
        return (next, .accepted(deletedDraft))
    }

    private static func deleted(_ draft: SelectedCommunicationDraft) -> SelectedCommunicationDraft {
        .init(operationID: draft.operationID, pointer: draft.pointer, boundary: nil, linkBack: draft.linkBack, contentDigest: draft.contentDigest, retentionExpiresAt: draft.retentionExpiresAt, status: .deleted, correctionText: nil)
    }

    private static func discarded(_ draft: SelectedCommunicationDraft) -> SelectedCommunicationDraft {
        .init(operationID: draft.operationID, pointer: draft.pointer, boundary: nil, linkBack: draft.linkBack, contentDigest: draft.contentDigest, retentionExpiresAt: draft.retentionExpiresAt, status: .discarded, correctionText: nil)
    }

    private static func valid(_ envelope: SelectedCommunicationEnvelope) -> Bool {
        validID(envelope.operationID) && validPointer(envelope.pointer) && envelope.boundary.itemID == envelope.pointer.itemID && envelope.boundary.startOffset >= 0 && envelope.boundary.endOffset > envelope.boundary.startOffset && envelope.boundary.endOffset <= envelope.boundary.literalText.utf16.count && !envelope.boundary.literalText.isEmpty && envelope.consent.affirmative && validID(envelope.consent.consentID) && envelope.consent.grantedAt <= envelope.consent.expiresAt && envelope.consent.expiresAt <= envelope.consent.grantedAt.addingTimeInterval(maximumRetention) && envelope.linkBack.map { validID($0.opaqueRouteID) } == true
    }

    private static func validPointer(_ pointer: SelectedCommunicationPointer) -> Bool {
        [pointer.sourceAppID, pointer.accountID, pointer.conversationID, pointer.itemID].allSatisfy(validID)
    }

    private nonisolated static func validID(_ value: SelectedCommunicationID) -> Bool {
        !value.rawValue.isEmpty && value.rawValue.count <= 256 && value.rawValue.unicodeScalars.allSatisfy { $0.isASCII && !$0.properties.isWhitespace }
    }
}

enum SelectedCommunicationCanonical {
    static func digest(_ envelope: SelectedCommunicationEnvelope) -> String {
        hash([
            envelope.operationID.rawValue, envelope.pointer.sourceAppID.rawValue, envelope.pointer.accountID.rawValue,
            envelope.pointer.conversationID.rawValue, envelope.pointer.itemID.rawValue, envelope.boundary.kind.rawValue,
            envelope.boundary.itemID.rawValue, String(envelope.boundary.startOffset), String(envelope.boundary.endOffset),
            envelope.boundary.literalText, envelope.linkBack?.opaqueRouteID.rawValue ?? "", envelope.consent.consentID.rawValue,
            envelope.consent.affirmative ? "true" : "false", canonicalDate(envelope.consent.grantedAt), canonicalDate(envelope.consent.expiresAt)
        ])
    }

    static func dedupeKey(_ envelope: SelectedCommunicationEnvelope) -> String {
        hash([envelope.pointer.sourceAppID.rawValue, envelope.pointer.accountID.rawValue, envelope.pointer.conversationID.rawValue, envelope.pointer.itemID.rawValue, envelope.boundary.kind.rawValue, envelope.boundary.itemID.rawValue, String(envelope.boundary.startOffset), String(envelope.boundary.endOffset), envelope.boundary.literalText])
    }

    static func contentDigest(_ text: String) -> String { hash([text]) }

    private static func hash(_ values: [String]) -> String {
        var data = Data()
        for value in values {
            let bytes = Data(value.utf8)
            var length = UInt64(bytes.count).bigEndian
            withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
            data.append(bytes)
        }
        return SHA256.hash(data: data).map {
            let value = String($0, radix: 16)
            return String(repeating: "0", count: max(0, 2 - value.count)) + value
        }.joined()
    }

    private static func canonicalDate(_ date: Date) -> String { String(date.timeIntervalSinceReferenceDate.bitPattern) }
}
