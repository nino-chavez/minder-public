import Foundation
import CryptoKit

/// Feature-off contract for reconciling Minder-owned state between one person's
/// devices. It deliberately contains no account, provider, network, or source-record type.
nonisolated enum PersonalSyncEntityKind: String, CaseIterable, Codable, Equatable, Sendable {
    case minderActivity
    case dayView
    case reviewedRelationship
    case overlay
    case preparationRoutine
    case readinessProfile
    case receipt
    case preference
}

nonisolated struct PersonalSyncScopeID: Codable, Equatable, Hashable, Sendable {
    let opaqueValue: String

    init(opaqueValue: String) {
        self.opaqueValue = opaqueValue
    }
}

nonisolated struct PersonalSyncDeviceID: Codable, Equatable, Hashable, Sendable {
    let opaqueValue: String

    init(opaqueValue: String) {
        self.opaqueValue = opaqueValue
    }
}

nonisolated struct PersonalSyncOperationID: Codable, Equatable, Hashable, Sendable {
    let opaqueValue: String

    init(opaqueValue: String) {
        self.opaqueValue = opaqueValue
    }
}

nonisolated struct PersonalSyncRevision: Codable, Equatable, Sendable {
    let counter: Int
    let deviceID: PersonalSyncDeviceID
}

nonisolated struct PersonalSyncField: Codable, Equatable, Sendable {
    let value: String?
    let revision: PersonalSyncRevision
    /// A changed existing field is valid only when it explicitly descends from
    /// the local revision it observed. Device ordering is not causal evidence.
    let baseRevision: PersonalSyncRevision?

    init(value: String?, revision: PersonalSyncRevision, baseRevision: PersonalSyncRevision? = nil) {
        self.value = value
        self.revision = revision
        self.baseRevision = baseRevision
    }
}

nonisolated struct PersonalSyncRecord: Codable, Equatable, Sendable {
    let entityKind: PersonalSyncEntityKind
    let opaqueLocalID: String
    var fields: [String: PersonalSyncField]
    var deletionRevision: PersonalSyncRevision?
    /// Revisions observed before a delete. A delete must name every live field
    /// it replaces, so a concurrent edit cannot be silently discarded.
    var deletionBaseRevisions: [String: PersonalSyncRevision]

    init(
        entityKind: PersonalSyncEntityKind,
        opaqueLocalID: String,
        fields: [String: PersonalSyncField],
        deletionRevision: PersonalSyncRevision? = nil,
        deletionBaseRevisions: [String: PersonalSyncRevision] = [:]
    ) {
        self.entityKind = entityKind
        self.opaqueLocalID = opaqueLocalID
        self.fields = fields
        self.deletionRevision = deletionRevision
        self.deletionBaseRevisions = deletionBaseRevisions
    }

    var identity: String { "\(entityKind.rawValue):\(opaqueLocalID)" }
}

nonisolated struct PersonalSyncOperationDigest: Codable, Equatable, Hashable, Sendable {
    let opaqueValue: String
}

nonisolated struct PersonalSyncMutation: Codable, Equatable, Sendable {
    nonisolated enum Kind: String, Codable, Equatable, Sendable {
        case upsert
        case delete
        case restore
    }

    let kind: Kind
    let record: PersonalSyncRecord

    init(kind: Kind, record: PersonalSyncRecord) {
        self.kind = kind
        self.record = record
    }
}

nonisolated struct PersonalSyncEnvelope: Codable, Equatable, Sendable {
    static let schemaVersion = 1

    let schemaVersion: Int
    let scopeID: PersonalSyncScopeID
    let originDeviceID: PersonalSyncDeviceID
    let operationID: PersonalSyncOperationID
    let mutations: [PersonalSyncMutation]

    init(
        scopeID: PersonalSyncScopeID,
        originDeviceID: PersonalSyncDeviceID,
        operationID: PersonalSyncOperationID,
        mutations: [PersonalSyncMutation],
        schemaVersion: Int = Self.schemaVersion
    ) {
        self.schemaVersion = schemaVersion
        self.scopeID = scopeID
        self.originDeviceID = originDeviceID
        self.operationID = operationID
        self.mutations = mutations
    }
}

nonisolated struct PersonalSyncState: Codable, Equatable, Sendable {
    let scopeID: PersonalSyncScopeID
    var activeDevices: Set<PersonalSyncDeviceID>
    var removedDevices: Set<PersonalSyncDeviceID>
    var records: [String: PersonalSyncRecord]
    var appliedOperations: [PersonalSyncOperationID: PersonalSyncOperationDigest]

    init(
        scopeID: PersonalSyncScopeID,
        activeDevices: Set<PersonalSyncDeviceID>,
        removedDevices: Set<PersonalSyncDeviceID> = [],
        records: [String: PersonalSyncRecord] = [:],
        appliedOperations: [PersonalSyncOperationID: PersonalSyncOperationDigest] = [:]
    ) {
        self.scopeID = scopeID
        self.activeDevices = activeDevices
        self.removedDevices = removedDevices
        self.records = records
        self.appliedOperations = appliedOperations
    }
}

nonisolated enum PersonalSyncRejection: Error, Equatable, Sendable {
    case unsupportedSchema(Int)
    case scopeChanged
    case removedDevice
    case unknownDevice
    case duplicateRecordMutation
    case concurrentFieldConflict(recordID: String, field: String)
    case invalidDelete(recordID: String)
    case invalidRestore(recordID: String)
    case invalidOpaqueIdentifier
    case invalidFieldKey(recordID: String)
    case negativeRevision(recordID: String)
    case revisionDeviceMismatch(recordID: String)
    case operationIDCollision
    case invalidState
}

nonisolated struct PersonalSyncReconcileResult: Equatable, Sendable {
    nonisolated enum Status: Equatable, Sendable {
        case applied
        case replay
        case localFallback(PersonalSyncRejection)
    }

    let state: PersonalSyncState
    let status: Status
    let mergedRecordIDs: [String]
}

/// A v0 value existed only as an in-memory handoff. Migration is explicit so a
/// future persisted-store migration cannot silently reinterpret fields.
nonisolated struct PersonalSyncLegacyRecord: Codable, Equatable, Sendable {
    let entityKind: PersonalSyncEntityKind
    let opaqueLocalID: String
    let payload: String
}

nonisolated enum PersonalSyncMigration {
    static func migrateV0(
        _ legacy: PersonalSyncLegacyRecord,
        deviceID: PersonalSyncDeviceID
    ) -> PersonalSyncRecord {
        PersonalSyncRecord(
            entityKind: legacy.entityKind,
            opaqueLocalID: legacy.opaqueLocalID,
            fields: ["payload": PersonalSyncField(value: legacy.payload, revision: .init(counter: 0, deviceID: deviceID))]
        )
    }
}

nonisolated enum PersonalSyncReconciler {
    /// Persistence uses this before accepting decoded disk state. It does not
    /// grant runtime identity or activate any transport.
    static func isValidPersistedState(_ state: PersonalSyncState) -> Bool { valid(state) }
    static func reconcile(
        _ envelope: PersonalSyncEnvelope,
        into state: PersonalSyncState
    ) -> PersonalSyncReconcileResult {
        guard valid(state) else {
            return fallback(.invalidState, state: state)
        }
        guard envelope.schemaVersion == PersonalSyncEnvelope.schemaVersion else {
            return fallback(.unsupportedSchema(envelope.schemaVersion), state: state)
        }
        guard envelope.scopeID == state.scopeID else {
            return fallback(.scopeChanged, state: state)
        }
        guard !state.removedDevices.contains(envelope.originDeviceID) else {
            return fallback(.removedDevice, state: state)
        }
        guard state.activeDevices.contains(envelope.originDeviceID) else {
            return fallback(.unknownDevice, state: state)
        }
        guard validOpaqueIdentifier(envelope.scopeID.opaqueValue),
              validOpaqueIdentifier(envelope.originDeviceID.opaqueValue),
              validOpaqueIdentifier(envelope.operationID.opaqueValue) else {
            return fallback(.invalidOpaqueIdentifier, state: state)
        }
        guard let digest = operationDigest(envelope) else {
            return fallback(.operationIDCollision, state: state)
        }
        if let appliedDigest = state.appliedOperations[envelope.operationID] {
            return appliedDigest == digest
                ? .init(state: state, status: .replay, mergedRecordIDs: [])
                : fallback(.operationIDCollision, state: state)
        }
        guard unique(envelope.mutations.map { $0.record.identity }) else {
            return fallback(.duplicateRecordMutation, state: state)
        }

        var next = state
        var mergedIDs: [String] = []
        for mutation in envelope.mutations {
            if !validRecordOpaqueIdentifiers(mutation.record) {
                return fallback(.invalidOpaqueIdentifier, state: state)
            }
            if mutation.record.fields.keys.contains(where: { !validOpaqueIdentifier($0) }) {
                return fallback(.invalidFieldKey(recordID: mutation.record.identity), state: state)
            }
            guard valid(mutation.record, originDeviceID: envelope.originDeviceID) else {
                let key = mutation.record.identity
                if mutation.record.fields.values.contains(where: {
                    $0.revision.counter < 0 || ($0.baseRevision?.counter ?? 0) < 0
                }) || (mutation.record.deletionRevision?.counter ?? 0) < 0 {
                    return fallback(.negativeRevision(recordID: key), state: state)
                }
                return fallback(.revisionDeviceMismatch(recordID: key), state: state)
            }
            switch merge(mutation, into: &next.records) {
            case .success(let id):
                mergedIDs.append(id)
            case .failure(let rejection):
                return fallback(rejection, state: state)
            }
        }
        next.appliedOperations[envelope.operationID] = digest
        return .init(state: next, status: .applied, mergedRecordIDs: mergedIDs.sorted())
    }

    static func removeDevice(_ deviceID: PersonalSyncDeviceID, from state: PersonalSyncState) -> PersonalSyncState {
        var next = state
        next.activeDevices.remove(deviceID)
        next.removedDevices.insert(deviceID)
        return next
    }

    static func resetForAccountChange(
        to newScopeID: PersonalSyncScopeID,
        retainedLocalRecords: [String: PersonalSyncRecord]
    ) -> PersonalSyncState {
        .init(scopeID: newScopeID, activeDevices: [], records: retainedLocalRecords)
    }

    private static func merge(
        _ mutation: PersonalSyncMutation,
        into records: inout [String: PersonalSyncRecord]
    ) -> Result<String, PersonalSyncRejection> {
        let incoming = mutation.record
        let key = incoming.identity
        let current = records[key]

        switch mutation.kind {
        case .delete:
            guard let deletion = incoming.deletionRevision else {
                return .failure(.invalidDelete(recordID: key))
            }
            var next = current ?? incoming
            guard let existingDeletion = next.deletionRevision else {
                guard incoming.fields.isEmpty,
                      incoming.deletionBaseRevisions == next.fields.mapValues(\.revision),
                      incoming.deletionBaseRevisions.values.allSatisfy({ deletion.counter > $0.counter }) else {
                    return .failure(.invalidDelete(recordID: key))
                }
                next.deletionRevision = deletion
                next.deletionBaseRevisions = incoming.deletionBaseRevisions
                records[key] = next
                return .success(key)
            }
            return existingDeletion == deletion && incoming.deletionBaseRevisions == next.deletionBaseRevisions
                ? .success(key)
                : .failure(.invalidDelete(recordID: key))
        case .restore:
            guard let current, let tombstone = current.deletionRevision,
                  !incoming.fields.isEmpty,
                  incoming.fields.values.allSatisfy({
                      $0.baseRevision == tombstone && $0.revision.counter > tombstone.counter
                  }) else {
                return .failure(.invalidRestore(recordID: key))
            }
            var restored = incoming
            restored.deletionRevision = nil
            restored.deletionBaseRevisions = [:]
            records[key] = restored
            return .success(key)
        case .upsert:
            if current?.deletionRevision != nil {
                return .success(key)
            }
            guard current != nil
                || incoming.fields.values.allSatisfy({ $0.baseRevision == nil }) else {
                return .failure(.concurrentFieldConflict(recordID: key, field: "new-record"))
            }
            var merged = current ?? incoming
            if merged.entityKind != incoming.entityKind || merged.opaqueLocalID != incoming.opaqueLocalID {
                return .failure(.duplicateRecordMutation)
            }
            for (field, candidate) in incoming.fields {
                guard let existing = merged.fields[field] else {
                    guard candidate.baseRevision == nil else {
                        return .failure(.concurrentFieldConflict(recordID: key, field: field))
                    }
                    merged.fields[field] = candidate
                    continue
                }
                if candidate.value == existing.value {
                    continue
                }
                guard candidate.baseRevision == existing.revision,
                      candidate.revision.counter > existing.revision.counter else {
                    return .failure(.concurrentFieldConflict(recordID: key, field: field))
                }
                merged.fields[field] = candidate
            }
            records[key] = merged
            return .success(key)
        }
    }

    private static func fallback(
        _ rejection: PersonalSyncRejection,
        state: PersonalSyncState
    ) -> PersonalSyncReconcileResult {
        .init(state: state, status: .localFallback(rejection), mergedRecordIDs: [])
    }

    private static func unique(_ values: [String]) -> Bool {
        Set(values).count == values.count
    }

    private static func valid(_ record: PersonalSyncRecord, originDeviceID: PersonalSyncDeviceID) -> Bool {
        record.fields.values.allSatisfy {
                $0.revision.counter >= 0
                    && ($0.baseRevision?.counter ?? 0) >= 0
                    && $0.revision.deviceID == originDeviceID
            }
            && (record.deletionRevision?.counter ?? 0) >= 0
            && (record.deletionRevision.map { $0.deviceID == originDeviceID } ?? true)
            && record.deletionBaseRevisions.values.allSatisfy {
                $0.counter >= 0 && validOpaqueIdentifier($0.deviceID.opaqueValue)
            }
    }

    private static func validRecordOpaqueIdentifiers(_ record: PersonalSyncRecord) -> Bool {
        validOpaqueIdentifier(record.opaqueLocalID)
            && record.fields.values.allSatisfy {
                validOpaqueIdentifier($0.revision.deviceID.opaqueValue)
                    && ($0.baseRevision.map { validOpaqueIdentifier($0.deviceID.opaqueValue) } ?? true)
            }
            && (record.deletionRevision.map { validOpaqueIdentifier($0.deviceID.opaqueValue) } ?? true)
            && record.deletionBaseRevisions.keys.allSatisfy(validOpaqueIdentifier)
    }

    private static func valid(_ state: PersonalSyncState) -> Bool {
        validOpaqueIdentifier(state.scopeID.opaqueValue)
            && state.activeDevices.isDisjoint(with: state.removedDevices)
            && state.activeDevices.allSatisfy { validOpaqueIdentifier($0.opaqueValue) }
            && state.removedDevices.allSatisfy { validOpaqueIdentifier($0.opaqueValue) }
            && state.records.allSatisfy { key, record in
                key == record.identity && validStoredRecord(record)
            }
            && state.appliedOperations.allSatisfy { operationID, digest in
                validOpaqueIdentifier(operationID.opaqueValue)
                    && validOperationDigest(digest)
            }
    }

    private static func validStoredRecord(_ record: PersonalSyncRecord) -> Bool {
        validRecordOpaqueIdentifiers(record)
            && record.fields.keys.allSatisfy(validOpaqueIdentifier)
            && record.fields.values.allSatisfy { field in
                field.revision.counter >= 0
                    && (field.baseRevision.map { base in
                        base.counter >= 0 && base.counter < field.revision.counter
                    } ?? true)
            }
            && record.deletionBaseRevisions.values.allSatisfy { $0.counter >= 0 }
            && validStoredTombstone(record)
    }

    private static func validStoredTombstone(_ record: PersonalSyncRecord) -> Bool {
        guard let tombstone = record.deletionRevision else {
            return record.deletionBaseRevisions.isEmpty
        }
        return tombstone.counter >= 0
            && record.deletionBaseRevisions == record.fields.mapValues(\.revision)
            && record.deletionBaseRevisions.values.allSatisfy { tombstone.counter > $0.counter }
    }

    private static func operationDigest(_ envelope: PersonalSyncEnvelope) -> PersonalSyncOperationDigest? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(envelope) else { return nil }
        let digest = SHA256.hash(data: data)
        return .init(opaqueValue: digest.map { String(format: "%02x", $0) }.joined())
    }

    private static func validOperationDigest(_ digest: PersonalSyncOperationDigest) -> Bool {
        let bytes = digest.opaqueValue.utf8
        let lowercaseHex = Set("0123456789abcdef".utf8)
        return bytes.count == 64 && bytes.allSatisfy(lowercaseHex.contains)
    }

    private static func validOpaqueIdentifier(_ value: String) -> Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
