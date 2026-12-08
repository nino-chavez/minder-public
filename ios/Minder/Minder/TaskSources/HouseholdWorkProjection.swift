import CryptoKit
import Foundation
#if DEBUG
import Security
import Darwin
#endif

/// Test-only authority. Release deliberately has no key and no issuer until a
/// device-held selected-list boundary owns durable key material.
private enum HouseholdWorkSealVerifier {
    #if DEBUG
    private static let key = SymmetricKey(data: Data("Minder.HouseholdWork.fixture.v1.only".utf8))

    static func seal(_ material: String) -> String {
        HMAC<SHA256>.authenticationCode(for: Data(material.utf8), using: key)
            .map { String(format: "%02x", $0) }
            .joined()
    }

    static func verify(_ seal: String, material: String) -> Bool {
        guard let bytes = Data(hexadecimalString: seal) else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(bytes, authenticating: Data(material.utf8), using: key)
    }

    #else
    static func verify(_: String, material _: String) -> Bool { false }
    #endif
}

#if DEBUG
private extension Data {
    init?(hexadecimalString: String) {
        guard hexadecimalString.count.isMultiple(of: 2) else { return nil }
        var bytes: [UInt8] = []
        bytes.reserveCapacity(hexadecimalString.count / 2)
        var index = hexadecimalString.startIndex
        while index < hexadecimalString.endIndex {
            let end = hexadecimalString.index(index, offsetBy: 2)
            guard let byte = UInt8(hexadecimalString[index..<end], radix: 16) else { return nil }
            bytes.append(byte)
            index = end
        }
        self.init(bytes)
    }
}
#endif

/// One selected list has exactly one purpose. An item's purpose answers a
/// different question and cannot change how the list is classified.
enum HouseholdWorkListPurpose: String, CaseIterable, Codable, Sendable {
    case personal
    case chores
    case errands
    case shopping
    case packing
    case mealPreparation
    case other
    case unknown
}

enum HouseholdWorkItemPurpose: String, CaseIterable, Codable, Sendable {
    case task
    case reminder
    case purchase
    case pack
    case prepareMeal
    case other
    case unknown
}

enum HouseholdWorkAssignee: Equatable, Sendable {
    case assigned(TaskSourceAssignee)
    case explicitlyUnassigned
}

enum HouseholdWorkCompletion: Equatable, Sendable {
    case open
    case completed(at: Date)
}

enum HouseholdWorkSourceState: Equatable, Sendable {
    case current
    case stale
    case removed
    case lost
    case denied
    case unavailable
}

enum HouseholdWorkCompletionCapability: Equatable, Sendable {
    /// This projection has no source mutation operation. A source adapter's
    /// reported capability is evidence only, never UI authority.
    case readOnly
}

enum HouseholdWorkProjectionOutcome: Equatable, Sendable {
    case projected
    case replay
    case updated
    case collision
    case capacityExceeded
    case unavailable(HouseholdWorkSourceState)
    case rejected
}

struct HouseholdWorkListIdentity: Equatable, Sendable {
    let accountID: OpaqueSourceIdentity
    let sourceID: OpaqueSourceIdentity
    let listID: OpaqueSourceIdentity
    let listLabel: String
    let purpose: HouseholdWorkListPurpose
    let membershipRevision: String
    let sourceVersion: String

    var isWellFormed: Bool {
        [accountID.rawValue, sourceID.rawValue, listID.rawValue, listLabel, membershipRevision, sourceVersion]
            .allSatisfy(HouseholdWorkProjection.safeText)
    }
}

struct HouseholdWorkSelectedView: Equatable, Sendable {
    let identity: HouseholdWorkListIdentity
    let householdMemberIDs: Set<String>

    var isWellFormed: Bool {
        identity.isWellFormed
            && !householdMemberIDs.isEmpty
            && householdMemberIDs.count <= HouseholdWorkProjection.maximumSetMembers
            && householdMemberIDs.allSatisfy(HouseholdWorkProjection.safeText)
    }
}

struct HouseholdWorkOccurrence: Equatable, Sendable {
    let itemID: OpaqueSourceIdentity
    let occurrenceID: OpaqueOccurrenceIdentity
    /// The source's exact item/occurrence revision, not a Minder revision.
    let itemVersion: String
    let recurrenceRuleID: String?
    let recurrenceExceptionID: String?

    var isWellFormed: Bool {
        [itemID.rawValue, occurrenceID.rawValue, itemVersion].allSatisfy(HouseholdWorkProjection.safeText)
            && [recurrenceRuleID, recurrenceExceptionID].compactMap { $0 }.allSatisfy(HouseholdWorkProjection.safeText)
    }
}

struct HouseholdWorkTemporalFacts: Equatable, Sendable {
    let dueAt: Date?
    let doBlock: TaskScheduledBlock?
    let isAllDay: Bool
    let timeZoneIdentifier: String?

    var isWellFormed: Bool {
        guard dueAt.map(HouseholdWorkProjection.finite) ?? true,
              doBlock.map({ HouseholdWorkProjection.finite($0.start) && HouseholdWorkProjection.finite($0.end) && $0.isWellFormed }) ?? true else { return false }
        guard timeZoneIdentifier.map({ TimeZone(identifier: $0) != nil }) ?? true else { return false }
        if isAllDay { return true }
        return (dueAt == nil && doBlock == nil) || (timeZoneIdentifier.flatMap { TimeZone(identifier: $0) } != nil)
    }
}

struct HouseholdWorkCompletionAuthority: Equatable, Sendable {
    let accountID: OpaqueSourceIdentity
    let sourceID: OpaqueSourceIdentity
    let listID: OpaqueSourceIdentity
    /// A declaration supplied by an untrusted read adapter. It deliberately
    /// does not produce a source-write capability in this projection.
    let adapterReportedMayComplete: Bool

    func binds(_ list: HouseholdWorkListIdentity) -> Bool {
        accountID == list.accountID && sourceID == list.sourceID && listID == list.listID
    }
}

struct HouseholdWorkItem: Equatable, Sendable {
    let occurrence: HouseholdWorkOccurrence
    let title: String
    let itemPurpose: HouseholdWorkItemPurpose
    let assignee: HouseholdWorkAssignee
    let temporal: HouseholdWorkTemporalFacts
    let completion: HouseholdWorkCompletion
    let completionAuthority: HouseholdWorkCompletionAuthority
    let provenance: TaskSourceProvenance
    /// An update must name the exact generation it replaces. It is never
    /// inferred from a title, source, or current ledger entry.
    let priorGenerationID: String?
}

struct HouseholdWorkCard: Equatable, Sendable {
    let identity: String
    let generationID: String
    let list: HouseholdWorkListIdentity
    let item: HouseholdWorkItem
    let sourceState: HouseholdWorkSourceState
    let completionCapability: HouseholdWorkCompletionCapability
    let digest: String
}

struct HouseholdWorkProjectionResult: Equatable, Sendable {
    let outcome: HouseholdWorkProjectionOutcome
    let cards: [HouseholdWorkCard]
    /// Opaque identities omitted by a complete, later selected-list snapshot.
    /// They are surfaced explicitly so a caller cannot silently hide loss.
    let removedIdentities: [String]
    let unknowns: [String]
}

/// Terminal pagination and a source-authoritative count are both required
/// before an omission may become a removal.
struct HouseholdWorkTerminalSnapshotEvidence: Equatable, Sendable {
    let terminalPageReached: Bool
    let authoritativeItemCount: Int

    var isWellFormed: Bool { terminalPageReached && authoritativeItemCount >= 0 }
}

/// A sealed completeness assertion issued by the selected-list ingestion
/// boundary. It is bound to one list, list revision, and snapshot sequence;
/// it is not a Boolean an untrusted adapter can attach to an arbitrary page.
struct HouseholdWorkCompletenessCapability: Equatable, Sendable {
    let accountID: OpaqueSourceIdentity
    let sourceID: OpaqueSourceIdentity
    let listID: OpaqueSourceIdentity
    let membershipRevision: String
    let sourceVersion: String
    let snapshotID: String
    let sequence: UInt64
    let terminalEvidence: HouseholdWorkTerminalSnapshotEvidence
    let itemIdentitySetDigest: String
    let pageResponseChainDigest: String
    fileprivate let seal: String

    fileprivate func binds(_ list: HouseholdWorkListIdentity, snapshotID: String, sequence: UInt64, itemIdentities: Set<String>, pageResponseChainDigest: String) -> Bool {
        guard terminalEvidence.isWellFormed,
              terminalEvidence.authoritativeItemCount == itemIdentities.count,
              accountID == list.accountID,
              sourceID == list.sourceID,
              listID == list.listID,
              membershipRevision == list.membershipRevision,
              sourceVersion == list.sourceVersion,
              self.snapshotID == snapshotID,
              self.sequence == sequence,
              itemIdentitySetDigest == HouseholdWorkProjection.identitySetDigest(itemIdentities),
              self.pageResponseChainDigest == pageResponseChainDigest else { return false }
        return HouseholdWorkSealVerifier.verify(seal, material: HouseholdWorkProjection.completenessMaterial(
            accountID: accountID,
            sourceID: sourceID,
            listID: listID,
            membershipRevision: membershipRevision,
            sourceVersion: sourceVersion,
            snapshotID: snapshotID,
            sequence: sequence,
            terminalEvidence: terminalEvidence,
            itemIdentitySetDigest: itemIdentitySetDigest,
            pageResponseChainDigest: pageResponseChainDigest
        ))
    }
}

enum HouseholdWorkSnapshotCompleteness: Equatable, Sendable {
    /// The normal fail-closed state until a production selected-list issuer
    /// can present a bound capability.
    case unavailable
    case sealed(HouseholdWorkCompletenessCapability)
}

/// A monotonic read of exactly one selected list. It can project visible items
/// without completeness evidence, but only a sealed capability permits removals.
struct HouseholdWorkSelectedListSnapshot: Equatable, Sendable {
    let snapshotID: String
    let sequence: UInt64
    let itemIdentities: Set<String>
    let pageResponseChainDigest: String
    let completeness: HouseholdWorkSnapshotCompleteness

    var isWellFormed: Bool {
        sequence > 0
            && HouseholdWorkProjection.safeText(snapshotID)
            && HouseholdWorkProjection.safeText(pageResponseChainDigest)
            && itemIdentities.count <= HouseholdWorkProjection.maximumSnapshotItems
            && itemIdentities.allSatisfy(HouseholdWorkProjection.safeText)
    }
}

/// Codable bounded state lets a caller preserve exact replay/update decisions
/// across a relaunch without retaining source content or issuing a source write.
struct HouseholdWorkProjectionLedger: Codable, Equatable, Sendable {
    static let persistenceVersion = 1
    struct Entry: Codable, Equatable, Sendable {
        let generationID: String
        let digest: String
    }

    struct ActiveSnapshot: Codable, Equatable, Sendable {
        let snapshotID: String
        let sequence: UInt64
        let listDigest: String
        let entries: [String: Entry]

        var isWellFormed: Bool {
            sequence > 0
                && HouseholdWorkProjection.safeText(snapshotID)
                && HouseholdWorkProjection.safeText(listDigest)
                && entries.allSatisfy {
                    HouseholdWorkProjection.safeText($0.key)
                        && HouseholdWorkProjection.safeText($0.value.generationID)
                        && HouseholdWorkProjection.safeText($0.value.digest)
                }
        }
    }

    let persistenceVersion: Int
    let maximumEntries: Int
    /// A ledger is permanently scoped to its first selected list. A caller
    /// needs a distinct ledger for another list.
    fileprivate var selectedListScopeDigest: String?
    fileprivate var activeSnapshot: ActiveSnapshot?
    fileprivate var persistenceSeal: String

    init(maximumEntries: Int = 128, selectedListScopeDigest: String? = nil, activeSnapshot: ActiveSnapshot? = nil, persistenceSeal: String = "") {
        self.persistenceVersion = Self.persistenceVersion
        self.maximumEntries = maximumEntries
        self.selectedListScopeDigest = selectedListScopeDigest
        self.activeSnapshot = activeSnapshot
        self.persistenceSeal = persistenceSeal
    }

    private enum CodingKeys: String, CodingKey {
        case persistenceVersion, maximumEntries, selectedListScopeDigest, activeSnapshot, persistenceSeal
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        persistenceVersion = try container.decode(Int.self, forKey: .persistenceVersion)
        maximumEntries = try container.decode(Int.self, forKey: .maximumEntries)
        selectedListScopeDigest = try container.decodeIfPresent(String.self, forKey: .selectedListScopeDigest)
        activeSnapshot = try container.decodeIfPresent(ActiveSnapshot.self, forKey: .activeSnapshot)
        persistenceSeal = try container.decode(String.self, forKey: .persistenceSeal)
        guard isWellFormed else {
            throw DecodingError.dataCorruptedError(forKey: .persistenceSeal, in: container, debugDescription: "Household work ledger is tampered or malformed")
        }
    }

    var isWellFormed: Bool {
        persistenceVersion == Self.persistenceVersion
            && maximumEntries > 0 && maximumEntries <= 1_024
            && (selectedListScopeDigest.map(HouseholdWorkProjection.safeText) ?? true)
            && (activeSnapshot == nil || selectedListScopeDigest != nil)
            && (activeSnapshot.map { $0.entries.count <= maximumEntries && $0.isWellFormed } ?? true)
            && HouseholdWorkSealVerifier.verify(persistenceSeal, material: HouseholdWorkProjection.ledgerMaterial(self))
    }
}

#if DEBUG
/// Keychain-witnessed fixture persistence uses a recoverable two-phase commit:
/// stage envelope, record pending witness, replace envelope atomically, then
/// finalize the witness. The Keychain witness makes file replay detectable.
enum HouseholdWorkFixturePersistence {
    private static let inProcessLock = NSLock()
    enum Fault: Equatable {
        case beforeWitness
        case afterPendingBeforeReplace
        case afterReplaceBeforeFinalize
        case afterFinalizeBeforeStageCleanup
    }

    enum CleanupFault: Equatable {
        case beforeEnvelopeDeletion
        case beforePendingDeletion
        case beforeWitnessDeletion
    }

    private struct Envelope: Codable, Equatable {
        let version: Int
        let namespaceDigest: String
        let envelopePathDigest: String
        let scopeDigest: String
        let sequence: UInt64
        let ledgerSeal: String
        let checkpointSeal: String
        let ledger: HouseholdWorkProjectionLedger
        let envelopeSeal: String
    }

    private struct Commit: Codable, Equatable {
        let namespaceDigest: String
        let envelopePathDigest: String
        let scopeDigest: String
        let sequence: UInt64
        let envelopeDigest: String
        let ledgerSeal: String
    }

    private struct Witness: Codable, Equatable {
        let version: Int
        let current: Commit?
        let pending: Commit?
        let seal: String
    }

    static func persist(_ ledger: HouseholdWorkProjectionLedger, envelopeURL: URL, namespace: String, fault: Fault? = nil) throws -> Data {
        try withCriticalSection(envelopeURL: envelopeURL) {
            try persistLocked(ledger, envelopeURL: envelopeURL, namespace: namespace, fault: fault)
        }
    }

    private static func persistLocked(_ ledger: HouseholdWorkProjectionLedger, envelopeURL: URL, namespace: String, fault: Fault?) throws -> Data {
        guard ledger.isWellFormed,
              let scope = ledger.selectedListScopeDigest,
              let sequence = ledger.activeSnapshot?.sequence,
              HouseholdWorkProjection.safeText(namespace) else {
            throw CocoaError(.fileWriteInvalidFileName)
        }
        let bindingNamespaceDigest = namespaceDigest(namespace)
        let bindingPathDigest = envelopePathDigest(envelopeURL)
        let witness = try readWitness(envelopeURL: envelopeURL)
        // A ledger file without its Keychain witness has no authenticated
        // lineage. A trusted reset must remove both artifacts before this path
        // may establish a new scope.
        if witness.current == nil,
           witness.pending == nil,
           FileManager.default.fileExists(atPath: envelopeURL.path) {
            throw CocoaError(.fileWriteFileExists)
        }
        if let current = witness.current {
            guard current.namespaceDigest == bindingNamespaceDigest,
                  current.envelopePathDigest == bindingPathDigest,
                  current.scopeDigest == scope,
                  sequence > current.sequence || (sequence == current.sequence && ledger.persistenceSeal == current.ledgerSeal) else {
                throw CocoaError(.fileWriteFileExists)
            }
        }
        // A pending checkpoint is authenticated lineage too. Do not replace it
        // with a later or different scope before recovery makes it current.
        if let pending = witness.pending {
            guard pending.namespaceDigest == bindingNamespaceDigest,
                  pending.envelopePathDigest == bindingPathDigest,
                  pending.scopeDigest == scope,
                  pending.sequence == sequence,
                  pending.ledgerSeal == ledger.persistenceSeal else {
                throw CocoaError(.fileWriteFileExists)
            }
        }
        if FileManager.default.fileExists(atPath: envelopeURL.path) {
            let existing = try loadEnvelope(at: envelopeURL)
            guard existing.namespaceDigest == bindingNamespaceDigest,
                  existing.envelopePathDigest == bindingPathDigest else { throw CocoaError(.fileWriteFileExists) }
        }
        let checkpoint = checkpointMaterial(version: 1, scopeDigest: scope, sequence: sequence, ledgerSeal: ledger.persistenceSeal)
        let checkpointSeal = HouseholdWorkSealVerifier.seal(checkpoint)
        let unsigned = Envelope(version: 1, namespaceDigest: bindingNamespaceDigest, envelopePathDigest: bindingPathDigest, scopeDigest: scope, sequence: sequence, ledgerSeal: ledger.persistenceSeal, checkpointSeal: checkpointSeal, ledger: ledger, envelopeSeal: "")
        let envelope = Envelope(version: unsigned.version, namespaceDigest: unsigned.namespaceDigest, envelopePathDigest: unsigned.envelopePathDigest, scopeDigest: unsigned.scopeDigest, sequence: unsigned.sequence, ledgerSeal: unsigned.ledgerSeal, checkpointSeal: unsigned.checkpointSeal, ledger: unsigned.ledger, envelopeSeal: HouseholdWorkSealVerifier.seal(envelopeMaterial(unsigned)))
        let encoded = try JSONEncoder().encode(envelope)
        let commit = Commit(namespaceDigest: bindingNamespaceDigest, envelopePathDigest: bindingPathDigest, scopeDigest: scope, sequence: sequence, envelopeDigest: digest(encoded), ledgerSeal: ledger.persistenceSeal)
        let stagedURL = stagingURL(for: envelopeURL)
        try encoded.write(to: stagedURL, options: .atomic)
        if fault == .beforeWitness {
            try removeIfPresent(stagedURL)
            throw CocoaError(.fileWriteUnknown)
        }
        try writeWitness(Witness(version: 1, current: witness.current, pending: commit, seal: ""), envelopeURL: envelopeURL)
        if fault == .afterPendingBeforeReplace { throw CocoaError(.fileWriteUnknown) }
        try encoded.write(to: envelopeURL, options: .atomic)
        if fault == .afterReplaceBeforeFinalize { throw CocoaError(.fileWriteUnknown) }
        try writeWitness(Witness(version: 1, current: commit, pending: nil, seal: ""), envelopeURL: envelopeURL)
        if fault == .afterFinalizeBeforeStageCleanup { throw CocoaError(.fileWriteUnknown) }
        try removeIfPresent(stagedURL)
        return encoded
    }

    static func restore(envelopeURL: URL, namespace: String) throws -> HouseholdWorkProjectionLedger {
        try withCriticalSection(envelopeURL: envelopeURL) {
            try restoreLocked(envelopeURL: envelopeURL, namespace: namespace)
        }
    }

    private static func restoreLocked(envelopeURL: URL, namespace: String) throws -> HouseholdWorkProjectionLedger {
        guard HouseholdWorkProjection.safeText(namespace) else { throw CocoaError(.fileReadCorruptFile) }
        let bindingNamespaceDigest = namespaceDigest(namespace)
        let bindingPathDigest = envelopePathDigest(envelopeURL)
        var witness = try readWitness(envelopeURL: envelopeURL)
        var recoveredPendingDigest: String?
        if let pending = witness.pending {
            let currentData = try? Data(contentsOf: envelopeURL)
            if let currentData, digest(currentData) == pending.envelopeDigest {
                witness = Witness(version: 1, current: pending, pending: nil, seal: "")
                try writeWitness(witness, envelopeURL: envelopeURL)
                recoveredPendingDigest = pending.envelopeDigest
            } else if let stagedData = try? Data(contentsOf: stagingURL(for: envelopeURL)), digest(stagedData) == pending.envelopeDigest {
                try stagedData.write(to: envelopeURL, options: .atomic)
                witness = Witness(version: 1, current: pending, pending: nil, seal: "")
                try writeWitness(witness, envelopeURL: envelopeURL)
                recoveredPendingDigest = pending.envelopeDigest
            } else if let current = witness.current, let currentData, digest(currentData) == current.envelopeDigest {
                witness = Witness(version: 1, current: current, pending: nil, seal: "")
                try writeWitness(witness, envelopeURL: envelopeURL)
            } else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        guard let current = witness.current else { throw CocoaError(.fileReadNoSuchFile) }
        let data = try Data(contentsOf: envelopeURL)
        let envelope = try loadEnvelope(data: data)
        guard current.namespaceDigest == bindingNamespaceDigest,
              current.envelopePathDigest == bindingPathDigest,
              envelope.namespaceDigest == bindingNamespaceDigest,
              envelope.envelopePathDigest == bindingPathDigest,
              current.scopeDigest == envelope.scopeDigest,
              current.sequence == envelope.sequence,
              current.ledgerSeal == envelope.ledgerSeal,
              current.envelopeDigest == digest(data) else { throw CocoaError(.fileReadCorruptFile) }
        if let recoveredPendingDigest,
           let stagedData = try? Data(contentsOf: stagingURL(for: envelopeURL)),
           digest(stagedData) == recoveredPendingDigest {
            try removeIfPresent(stagingURL(for: envelopeURL))
        }
        return envelope.ledger
    }

    /// Deliberately has no state to clear. The next restore must reopen and
    /// authenticate Keychain plus `envelopeURL`, which simulates a new process.
    static func simulateProcessReset() {}

    /// Test-only simulation of a Keychain reset. It intentionally leaves any
    /// envelope behind so the persistence boundary can prove it will not adopt it.
    static func removeWitnessForFixture(envelopeURL: URL) throws {
        try withCriticalSection(envelopeURL: envelopeURL) {
            let status = SecItemDelete(keychainQuery(envelopeURL: envelopeURL) as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else {
                throw CocoaError(.fileWriteUnknown)
            }
        }
    }

    static func cleanup(namespace: String, envelopeURL: URL, fault: CleanupFault? = nil) throws {
        try withCriticalSection(envelopeURL: envelopeURL) {
            try cleanupLocked(namespace: namespace, envelopeURL: envelopeURL, fault: fault)
        }
    }

    private static func cleanupLocked(namespace: String, envelopeURL: URL, fault: CleanupFault?) throws {
        guard HouseholdWorkProjection.safeText(namespace) else { throw CocoaError(.fileWriteInvalidFileName) }
        let hasWitness = try witnessExists(envelopeURL: envelopeURL)
        let expectedNamespace = namespaceDigest(namespace)
        let expectedPath = envelopePathDigest(envelopeURL)
        let stageURL = stagingURL(for: envelopeURL)
        let canonicalData = try? Data(contentsOf: envelopeURL)
        let stagedData = try? Data(contentsOf: stageURL)
        if !hasWitness {
            guard canonicalData == nil, stagedData == nil else { throw CocoaError(.fileWriteNoPermission) }
            return
        }
        let witness = try readWitness(envelopeURL: envelopeURL)
        guard [witness.current, witness.pending].compactMap({ $0 }).allSatisfy({ $0.namespaceDigest == expectedNamespace && $0.envelopePathDigest == expectedPath }) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        let canonicalOwned: Bool
        if let canonicalData {
            let canonicalDigest = digest(canonicalData)
            guard [witness.current, witness.pending].compactMap({ $0 }).contains(where: {
                $0.envelopeDigest == canonicalDigest
            }) else {
                // Retain the witness and both files. Removing the witness here
                // would turn an unauthenticated replacement into orphaned state.
                throw CocoaError(.fileWriteNoPermission)
            }
            canonicalOwned = true
        } else {
            canonicalOwned = false
        }
        let stageOwned: Bool
        if let pending = witness.pending, let stagedData {
            stageOwned = digest(stagedData) == pending.envelopeDigest
        } else {
            stageOwned = stagedData == nil
        }
        guard stageOwned else { throw CocoaError(.fileWriteNoPermission) }
        if fault == .beforeEnvelopeDeletion { throw CocoaError(.fileWriteUnknown) }
        if canonicalOwned { try removeIfPresent(envelopeURL) }
        if fault == .beforePendingDeletion { throw CocoaError(.fileWriteUnknown) }
        try removeIfPresent(stageURL)
        if fault == .beforeWitnessDeletion { throw CocoaError(.fileWriteUnknown) }
        let status = SecItemDelete(keychainQuery(envelopeURL: envelopeURL) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func loadEnvelope(at url: URL) throws -> Envelope {
        try loadEnvelope(data: Data(contentsOf: url))
    }

    private static func loadEnvelope(data: Data) throws -> Envelope {
        let envelope: Envelope
        do {
            envelope = try JSONDecoder().decode(Envelope.self, from: data)
        } catch {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard envelope.version == 1,
              HouseholdWorkProjection.safeText(envelope.namespaceDigest),
              HouseholdWorkProjection.safeText(envelope.envelopePathDigest),
              HouseholdWorkProjection.safeText(envelope.scopeDigest),
              envelope.sequence > 0,
              HouseholdWorkProjection.safeText(envelope.ledgerSeal),
              envelope.ledger.isWellFormed,
              envelope.ledger.selectedListScopeDigest == envelope.scopeDigest,
              envelope.ledger.activeSnapshot?.sequence == envelope.sequence,
              envelope.ledger.persistenceSeal == envelope.ledgerSeal,
              HouseholdWorkSealVerifier.verify(envelope.checkpointSeal, material: checkpointMaterial(version: envelope.version, scopeDigest: envelope.scopeDigest, sequence: envelope.sequence, ledgerSeal: envelope.ledgerSeal)),
              HouseholdWorkSealVerifier.verify(envelope.envelopeSeal, material: envelopeMaterial(Envelope(version: envelope.version, namespaceDigest: envelope.namespaceDigest, envelopePathDigest: envelope.envelopePathDigest, scopeDigest: envelope.scopeDigest, sequence: envelope.sequence, ledgerSeal: envelope.ledgerSeal, checkpointSeal: envelope.checkpointSeal, ledger: envelope.ledger, envelopeSeal: ""))) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return envelope
    }

    private static func readWitness(envelopeURL: URL) throws -> Witness {
        var query = keychainQuery(envelopeURL: envelopeURL)
        query[kSecReturnData] = true
        query[kSecMatchLimit] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return Witness(version: 1, current: nil, pending: nil, seal: HouseholdWorkSealVerifier.seal(witnessMaterial(version: 1, current: nil, pending: nil))) }
        guard status == errSecSuccess, let data = result as? Data else { throw CocoaError(.fileReadUnknown) }
        let witness = try JSONDecoder().decode(Witness.self, from: data)
        guard witness.version == 1,
              HouseholdWorkSealVerifier.verify(witness.seal, material: witnessMaterial(version: witness.version, current: witness.current, pending: witness.pending)) else { throw CocoaError(.fileReadCorruptFile) }
        return witness
    }

    private static func witnessExists(envelopeURL: URL) throws -> Bool {
        let status = SecItemCopyMatching(keychainQuery(envelopeURL: envelopeURL) as CFDictionary, nil)
        if status == errSecSuccess { return true }
        if status == errSecItemNotFound { return false }
        throw CocoaError(.fileReadUnknown)
    }

    private static func writeWitness(_ unsigned: Witness, envelopeURL: URL) throws {
        let witness = Witness(version: unsigned.version, current: unsigned.current, pending: unsigned.pending, seal: HouseholdWorkSealVerifier.seal(witnessMaterial(version: unsigned.version, current: unsigned.current, pending: unsigned.pending)))
        let data = try JSONEncoder().encode(witness)
        let query = keychainQuery(envelopeURL: envelopeURL)
        let attributes: [CFString: Any] = [kSecValueData: data, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        let update = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if update == errSecItemNotFound {
            var add = query
            add[kSecValueData] = data
            add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else { throw CocoaError(.fileWriteUnknown) }
        } else if update != errSecSuccess {
            throw CocoaError(.fileWriteUnknown)
        }
    }

    private static func keychainQuery(envelopeURL: URL) -> [CFString: Any] {
        [kSecClass: kSecClassGenericPassword, kSecAttrService: "Minder.HouseholdWork.fixture.witness.v1", kSecAttrAccount: envelopePathDigest(envelopeURL)]
    }

    private static func stagingURL(for envelopeURL: URL) -> URL { envelopeURL.appendingPathExtension("pending") }
    private static func lockURL(for envelopeURL: URL) -> URL { envelopeURL.appendingPathExtension("lock") }
    private static func namespaceDigest(_ namespace: String) -> String { SHA256.hash(data: Data(namespace.utf8)).map { String(format: "%02x", $0) }.joined() }
    private static func envelopePathDigest(_ url: URL) -> String { SHA256.hash(data: Data(url.standardizedFileURL.path.utf8)).map { String(format: "%02x", $0) }.joined() }

    private static func withCriticalSection<T>(envelopeURL: URL, _ body: () throws -> T) throws -> T {
        inProcessLock.lock()
        defer { inProcessLock.unlock() }
        let url = lockURL(for: envelopeURL)
        let descriptor = open(url.path, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        guard flock(descriptor, LOCK_EX) == 0 else {
            close(descriptor)
            throw CocoaError(.fileWriteUnknown)
        }
        defer {
            _ = flock(descriptor, LOCK_UN)
            _ = close(descriptor)
        }
        return try body()
    }

    private static func removeIfPresent(_ url: URL) throws {
        do {
            try FileManager.default.removeItem(at: url)
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            return
        }
    }
    private static func digest(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }

    private static func witnessMaterial(version: Int, current: Commit?, pending: Commit?) -> String {
        HouseholdWorkProjection.canonical(["fixture-keychain-witness-v1", String(version), commitMaterial(current), commitMaterial(pending)])
    }
    private static func commitMaterial(_ commit: Commit?) -> String {
        guard let commit else { return "nil" }
        return HouseholdWorkProjection.canonical([commit.namespaceDigest, commit.envelopePathDigest, commit.scopeDigest, String(commit.sequence), commit.envelopeDigest, commit.ledgerSeal])
    }

    private static func checkpointMaterial(version: Int, scopeDigest: String, sequence: UInt64, ledgerSeal: String) -> String {
        HouseholdWorkProjection.canonical(["fixture-checkpoint-v1", String(version), scopeDigest, String(sequence), ledgerSeal])
    }

    private static func envelopeMaterial(_ envelope: Envelope) -> String {
        HouseholdWorkProjection.canonical(["fixture-envelope-v1", String(envelope.version), envelope.namespaceDigest, envelope.envelopePathDigest, envelope.scopeDigest, String(envelope.sequence), envelope.ledgerSeal, envelope.checkpointSeal, HouseholdWorkProjection.ledgerMaterial(envelope.ledger)])
    }
}
#endif


enum HouseholdWorkProjection {
    nonisolated static let maximumTextLength = 512
    nonisolated static let maximumSetMembers = 64
    nonisolated static let maximumSnapshotItems = 1_024

    static func project(
        view: HouseholdWorkSelectedView,
        items: [HouseholdWorkItem],
        selection: TaskSourceSelection,
        observation: TaskSourceUntrustedAdapterObservation,
        snapshot: HouseholdWorkSelectedListSnapshot,
        observedAt: Date,
        ledger: HouseholdWorkProjectionLedger
    ) -> (result: HouseholdWorkProjectionResult, ledger: HouseholdWorkProjectionLedger) {
        guard ledger.isWellFormed,
              view.isWellFormed,
              selection.isWellFormed,
              selection.bindsConfiguredScope,
              selection.usesCorrectDisclosure,
              selection.accountIdentity == view.identity.accountID,
              selection.sourceIdentity == view.identity.sourceID,
              selection.listIdentity == view.identity.listID,
              finite(observedAt) else {
            return (empty(.rejected), ledger)
        }
        guard let sourceState = currentState(observation) else {
            return (.init(outcome: .unavailable(unavailableState(observation)), cards: [], removedIdentities: [], unknowns: ["Selected list is not current"]), ledger)
        }
        guard snapshot.isWellFormed else {
            return (empty(.rejected), ledger)
        }
        guard items.count <= ledger.maximumEntries else {
            return (empty(.capacityExceeded), ledger)
        }
        guard items.allSatisfy({ valid($0, in: view, selection: selection, observedAt: observedAt) }) else {
            return (empty(.rejected), ledger)
        }

        let cards = items.map { card($0, list: view.identity, state: sourceState) }.sorted { $0.identity < $1.identity }
        guard Set(cards.map(\.identity)).count == cards.count else { return (empty(.rejected), ledger) }
        let identities = Set(cards.map(\.identity))
        guard snapshot.itemIdentities == identities,
              cards.count <= ledger.maximumEntries else { return (empty(.rejected), ledger) }

        let listDigest = digest(for: view.identity)
        let listScopeDigest = scopeDigest(for: view.identity)
        if let boundScope = ledger.selectedListScopeDigest, boundScope != listScopeDigest {
            return (empty(.rejected), ledger)
        }
        let nextEntries = Dictionary(uniqueKeysWithValues: cards.map { ($0.identity, HouseholdWorkProjectionLedger.Entry(generationID: $0.generationID, digest: $0.digest)) })
        guard nextEntries.count == cards.count else { return (empty(.rejected), ledger) }

        guard let active = ledger.activeSnapshot else {
            guard cards.allSatisfy({ $0.item.priorGenerationID == nil }) else { return (empty(.collision), ledger) }
            var next = ledger
            next.selectedListScopeDigest = listScopeDigest
            next.activeSnapshot = .init(snapshotID: snapshot.snapshotID, sequence: snapshot.sequence, listDigest: listDigest, entries: nextEntries)
            reseal(&next)
            return (.init(outcome: .projected, cards: cards, removedIdentities: [], unknowns: unknowns(cards)), next)
        }
        guard snapshot.sequence >= active.sequence else { return (empty(.rejected), ledger) }
        if snapshot.sequence == active.sequence {
            guard snapshot.snapshotID == active.snapshotID,
                  listDigest == active.listDigest,
                  nextEntries == active.entries,
                  cards.allSatisfy({ $0.item.priorGenerationID == nil }) else { return (empty(.collision), ledger) }
            return (.init(outcome: .replay, cards: cards, removedIdentities: [], unknowns: unknowns(cards)), ledger)
        }

        var changed = false
        for card in cards {
            if let prior = active.entries[card.identity] {
                if prior.generationID == card.generationID {
                    guard prior.digest == card.digest, card.item.priorGenerationID == nil else { return (empty(.collision), ledger) }
                } else {
                    guard card.item.priorGenerationID == prior.generationID else { return (empty(.collision), ledger) }
                    changed = true
                }
            } else {
                guard card.item.priorGenerationID == nil else { return (empty(.collision), ledger) }
                changed = true
            }
        }
        let removed = active.entries.keys.filter { !identities.contains($0) }.sorted()
        if !removed.isEmpty {
            guard case let .sealed(capability) = snapshot.completeness,
                  capability.binds(view.identity, snapshotID: snapshot.snapshotID, sequence: snapshot.sequence, itemIdentities: identities, pageResponseChainDigest: snapshot.pageResponseChainDigest) else {
                return (.init(outcome: .unavailable(.stale), cards: cards, removedIdentities: [], unknowns: unknowns(cards) + ["Selected list completeness is not verified; omissions were retained"]), ledger)
            }
        }
        var next = ledger
        next.selectedListScopeDigest = listScopeDigest
        next.activeSnapshot = .init(snapshotID: snapshot.snapshotID, sequence: snapshot.sequence, listDigest: listDigest, entries: nextEntries)
        reseal(&next)
        let outcome: HouseholdWorkProjectionOutcome = changed || !removed.isEmpty ? .updated : .replay
        return (.init(outcome: outcome, cards: cards, removedIdentities: removed, unknowns: unknowns(cards) + removed.map { "Removed from selected list: \($0)" }), next)
    }

    nonisolated fileprivate static func safeText(_ value: String) -> Bool {
        !value.isEmpty && value.utf8.count <= maximumTextLength
            && value == value.trimmingCharacters(in: .whitespacesAndNewlines)
            && value.unicodeScalars.allSatisfy { $0.properties.generalCategory != .control && $0.properties.generalCategory != .format }
    }

    nonisolated fileprivate static func finite(_ value: Date) -> Bool { value.timeIntervalSinceReferenceDate.isFinite }

    private static func valid(_ item: HouseholdWorkItem, in view: HouseholdWorkSelectedView, selection: TaskSourceSelection, observedAt: Date) -> Bool {
        guard safeText(item.title), item.occurrence.isWellFormed, item.temporal.isWellFormed,
              item.completionAuthority.binds(view.identity),
              item.provenance.configuredScopeID == selection.configuredScope.id,
              item.provenance.sourceIdentity == selection.sourceIdentity,
              item.provenance.sourceVersion == view.identity.sourceVersion,
              finite(item.provenance.observedAt), item.provenance.observedAt <= observedAt,
              item.priorGenerationID.map(safeText) ?? true else { return false }
        if case let .assigned(assignee) = item.assignee,
           (!assignee.isWellFormed
                || !safeText(assignee.opaqueIdentity)
                || !safeText(assignee.displayLabel)
                || !view.householdMemberIDs.contains(assignee.opaqueIdentity)) { return false }
        if case let .completed(at) = item.completion,
           (!finite(at) || at > observedAt) { return false }
        return true
    }

    private static func card(_ item: HouseholdWorkItem, list: HouseholdWorkListIdentity, state: HouseholdWorkSourceState) -> HouseholdWorkCard {
        let identity = hash(canonical([list.accountID.rawValue, list.sourceID.rawValue, list.listID.rawValue, item.occurrence.itemID.rawValue, item.occurrence.occurrenceID.rawValue]))
        let generation = hash(canonical([list.membershipRevision, list.sourceVersion, item.occurrence.itemVersion]))
        let digest = hash(canonical([
            identity, generation, list.listLabel, list.purpose.rawValue,
            item.title, item.itemPurpose.rawValue, assignee(item.assignee), recurrence(item.occurrence), temporal(item.temporal), completion(item.completion),
            authority(item.completionAuthority), provenance(item.provenance)
        ]))
        return .init(identity: identity, generationID: generation, list: list, item: item, sourceState: state, completionCapability: .readOnly, digest: digest)
    }

    private static func currentState(_ value: TaskSourceUntrustedAdapterObservation) -> HouseholdWorkSourceState? {
        value.permission == .authorized && value.refresh == .current && value.issue == nil ? .current : nil
    }

    private static func unavailableState(_ value: TaskSourceUntrustedAdapterObservation) -> HouseholdWorkSourceState {
        switch value.refresh {
        case .stale: .stale
        case .removed: .removed
        case .failed: .lost
        default:
            switch value.permission {
            case .denied, .revoked: .denied
            default: .unavailable
            }
        }
    }

    private static func unknowns(_ cards: [HouseholdWorkCard]) -> [String] {
        cards.flatMap { card in
            var values: [String] = []
            if card.list.purpose == .unknown || card.list.purpose == .other { values.append("List purpose needs review: \(card.list.listLabel)") }
            if card.item.itemPurpose == .unknown || card.item.itemPurpose == .other { values.append("Item purpose needs review: \(card.item.title)") }
            if case .explicitlyUnassigned = card.item.assignee { values.append("Unassigned: \(card.item.title)") }
            return values
        }
    }

    private static func assignee(_ value: HouseholdWorkAssignee) -> String {
        switch value { case let .assigned(value): canonical(["assigned", value.opaqueIdentity, value.displayLabel]); case .explicitlyUnassigned: "unassigned" }
    }
    private static func recurrence(_ value: HouseholdWorkOccurrence) -> String { canonical([value.itemID.rawValue, value.occurrenceID.rawValue, value.itemVersion, value.recurrenceRuleID ?? "nil", value.recurrenceExceptionID ?? "nil"]) }
    private static func temporal(_ value: HouseholdWorkTemporalFacts) -> String { canonical([value.dueAt.map { String($0.timeIntervalSinceReferenceDate) } ?? "nil", value.doBlock.map { String($0.start.timeIntervalSinceReferenceDate) } ?? "nil", value.doBlock.map { String($0.end.timeIntervalSinceReferenceDate) } ?? "nil", value.isAllDay ? "1" : "0", value.timeZoneIdentifier ?? "nil"]) }
    private static func completion(_ value: HouseholdWorkCompletion) -> String { switch value { case .open: "open"; case let .completed(at): "done@\(at.timeIntervalSinceReferenceDate)" } }
    private static func authority(_ value: HouseholdWorkCompletionAuthority) -> String { canonical([value.accountID.rawValue, value.sourceID.rawValue, value.listID.rawValue, value.adapterReportedMayComplete ? "1" : "0"]) }
    private static func provenance(_ value: TaskSourceProvenance) -> String { canonical([value.configuredScopeID.rawValue, value.sourceIdentity.rawValue, value.evidenceID.rawValue.uuidString, String(value.observedAt.timeIntervalSinceReferenceDate), value.sourceVersion]) }
    static func snapshotItemIdentity(list: HouseholdWorkListIdentity, occurrence: HouseholdWorkOccurrence) -> String {
        hash(canonical([list.accountID.rawValue, list.sourceID.rawValue, list.listID.rawValue, occurrence.itemID.rawValue, occurrence.occurrenceID.rawValue]))
    }
    /// Production has no completeness issuer yet. An untrusted adapter cannot
    /// mint a capability by attaching fields to a page response.
    static func productionCompletenessUnavailable() -> HouseholdWorkSnapshotCompleteness { .unavailable }

    #if DEBUG
    /// Fixture-only constructor. It is backed by a file-private HMAC key so
    /// tests exercise verification without exposing a deterministic field seal.
    static func fixtureSealedSnapshot(
        for list: HouseholdWorkListIdentity,
        snapshotID: String,
        sequence: UInt64,
        itemIdentities: Set<String>,
        pageResponseChainDigest: String,
        terminalEvidence: HouseholdWorkTerminalSnapshotEvidence
    ) -> HouseholdWorkSelectedListSnapshot? {
        guard list.isWellFormed,
              safeText(snapshotID),
              safeText(pageResponseChainDigest),
              sequence > 0,
              terminalEvidence.isWellFormed,
              terminalEvidence.authoritativeItemCount == itemIdentities.count,
              itemIdentities.count <= maximumSnapshotItems,
              itemIdentities.allSatisfy(safeText) else { return nil }
        let itemIdentitySetDigest = identitySetDigest(itemIdentities)
        let material = completenessMaterial(
            accountID: list.accountID,
            sourceID: list.sourceID,
            listID: list.listID,
            membershipRevision: list.membershipRevision,
            sourceVersion: list.sourceVersion,
            snapshotID: snapshotID,
            sequence: sequence,
            terminalEvidence: terminalEvidence,
            itemIdentitySetDigest: itemIdentitySetDigest,
            pageResponseChainDigest: pageResponseChainDigest
        )
        let capability = HouseholdWorkCompletenessCapability(
            accountID: list.accountID,
            sourceID: list.sourceID,
            listID: list.listID,
            membershipRevision: list.membershipRevision,
            sourceVersion: list.sourceVersion,
            snapshotID: snapshotID,
            sequence: sequence,
            terminalEvidence: terminalEvidence,
            itemIdentitySetDigest: itemIdentitySetDigest,
            pageResponseChainDigest: pageResponseChainDigest,
            seal: HouseholdWorkSealVerifier.seal(material)
        )
        return .init(snapshotID: snapshotID, sequence: sequence, itemIdentities: itemIdentities, pageResponseChainDigest: pageResponseChainDigest, completeness: .sealed(capability))
    }
    static func fixtureLedger(maximumEntries: Int = 128) -> HouseholdWorkProjectionLedger {
        var ledger = HouseholdWorkProjectionLedger(maximumEntries: maximumEntries)
        reseal(&ledger)
        return ledger
    }
    #endif
    private static func digest(for list: HouseholdWorkListIdentity) -> String { hash(canonical([list.accountID.rawValue, list.sourceID.rawValue, list.listID.rawValue, list.membershipRevision, list.sourceVersion])) }
    private static func scopeDigest(for list: HouseholdWorkListIdentity) -> String { hash(canonical([list.accountID.rawValue, list.sourceID.rawValue, list.listID.rawValue])) }
    fileprivate static func identitySetDigest(_ identities: Set<String>) -> String { hash(canonical(identities.sorted())) }
    fileprivate static func completenessMaterial(accountID: OpaqueSourceIdentity, sourceID: OpaqueSourceIdentity, listID: OpaqueSourceIdentity, membershipRevision: String, sourceVersion: String, snapshotID: String, sequence: UInt64, terminalEvidence: HouseholdWorkTerminalSnapshotEvidence, itemIdentitySetDigest: String, pageResponseChainDigest: String) -> String {
        canonical(["completeness-v1", accountID.rawValue, sourceID.rawValue, listID.rawValue, membershipRevision, sourceVersion, snapshotID, String(sequence), terminalEvidence.terminalPageReached ? "terminal" : "not-terminal", String(terminalEvidence.authoritativeItemCount), itemIdentitySetDigest, pageResponseChainDigest])
    }
    fileprivate static func ledgerMaterial(_ ledger: HouseholdWorkProjectionLedger) -> String {
        let active = ledger.activeSnapshot
        let entries: [String]
        if let active {
            entries = active.entries.keys.sorted().map { key in
                let entry = active.entries[key]!
                return canonical([key, entry.generationID, entry.digest])
            }
        } else {
            entries = []
        }
        let fields: [String] = [
            "ledger-v1",
            String(ledger.persistenceVersion),
            String(ledger.maximumEntries),
            ledger.selectedListScopeDigest ?? "nil",
            active?.snapshotID ?? "nil",
            active.map { String($0.sequence) } ?? "nil",
            active?.listDigest ?? "nil",
            canonical(entries)
        ]
        return canonical(fields)
    }
    fileprivate static func reseal(_ ledger: inout HouseholdWorkProjectionLedger) {
        #if DEBUG
        ledger.persistenceSeal = HouseholdWorkSealVerifier.seal(ledgerMaterial(ledger))
        #else
        ledger.persistenceSeal = ""
        #endif
    }
    fileprivate static func canonical(_ fields: [String]) -> String { fields.map { "\($0.utf8.count):\($0)" }.joined() }
    private static func hash(_ material: String) -> String { SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined() }
    private static func empty(_ outcome: HouseholdWorkProjectionOutcome) -> HouseholdWorkProjectionResult { .init(outcome: outcome, cards: [], removedIdentities: [], unknowns: []) }
}
