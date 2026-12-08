import CryptoKit
import Foundation

/// Feature-off, value-only retrieval over one reviewed Trusted Day projection.
///
/// The contract deliberately has no provider, model, persistence, navigation,
/// or source-mutation dependency. Release has no authority issuer. The DEBUG
/// issuer exists only for deterministic fixtures.
enum TrustedDayRetrieval {
    enum RecordKind: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
        case commitment
        case task
        case trip
        case preparation
        case sourceFact
    }

    enum PrivacyTreatment: String, Codable, Equatable, Sendable {
        case visible
        case privateRecord
        case excludedFromView
    }

    enum Availability: String, Codable, Equatable, Sendable {
        case current
        case incomplete
        case unavailable
        case excluded
        case revoked
        case stale
    }

    enum Field: String, CaseIterable, Codable, Equatable, Hashable, Sendable {
        case label
        case publicSnippet
        case category
    }

    struct ExactIdentity: Codable, Equatable, Hashable, Sendable {
        let kind: RecordKind
        let sourceID: OpaqueSourceIdentity
        let accountID: String
        let objectID: String
        let revision: String
        let occurrenceID: OpaqueOccurrenceIdentity

        fileprivate var key: String {
            TrustedDayRetrieval.digest([
                kind.rawValue,
                sourceID.rawValue,
                accountID,
                objectID,
                revision,
                occurrenceID.rawValue
            ])
        }

        fileprivate var isWellFormed: Bool {
            TrustedDayRetrieval.isBoundedIdentifier(sourceID.rawValue)
                && TrustedDayRetrieval.isBoundedIdentifier(accountID)
                && TrustedDayRetrieval.isBoundedIdentifier(objectID)
                && TrustedDayRetrieval.isBoundedIdentifier(revision)
                && TrustedDayRetrieval.isBoundedIdentifier(occurrenceID.rawValue)
        }
    }

    struct ExactRecordRoute: Codable, Equatable, Sendable {
        let identity: ExactIdentity
        let configuredScopeID: ConfiguredSourceScopeID
        let dayViewID: DayViewID
        let projectionID: UUID
        let generationID: UUID
    }

    struct Evidence: Equatable, Sendable {
        let configuredScopeID: ConfiguredSourceScopeID
        let sourceSnapshotID: UUID
        let sourceVersion: String
        let evidenceID: SourceEvidenceID
        let observedAt: Date
        let validUntil: Date
        let completeness: ViewCompleteness
        let currentness: Availability
        let selectedDayViewID: DayViewID
        let projectionID: UUID
    }

    struct Record: Equatable, Sendable {
        let identity: ExactIdentity
        let configuredScopeID: ConfiguredSourceScopeID
        let evidence: Evidence
        let privacy: PrivacyTreatment
        /// Only explicitly indexed, display-safe fields may be present. A
        /// private, excluded, incomplete, unavailable, revoked, or stale
        /// placeholder must carry no text.
        let allowedFields: [Field: String]
    }

    /// One exact read receipt per selected scope. A complete, current scope may
    /// intentionally contain no records; that is how no-match differs from a
    /// missing or incomplete read.
    struct SourceCoverage: Equatable, Sendable {
        let configuredScopeID: ConfiguredSourceScopeID
        let sourceID: OpaqueSourceIdentity
        let accountID: String
        let sourceSnapshotID: UUID
        let sourceVersion: String
        let observedAt: Date
        let validUntil: Date
        let completeness: ViewCompleteness
        let currentness: Availability
        let selectedDayViewID: DayViewID
        let projectionID: UUID
        let recordIdentities: Set<ExactIdentity>
        let evidenceIDs: Set<SourceEvidenceID>
    }

    /// A semantic system may return only rank metadata for an exact current
    /// record and exact indexed fields. It cannot carry text or widen the
    /// deterministic result set.
    struct SemanticCandidate: Equatable, Sendable {
        let identity: ExactIdentity
        let fields: Set<Field>
        let indexedValuesDigest: String
        let generationID: UUID
        let score: Int
    }

    struct Query: Equatable, Sendable {
        enum Mode: Equatable, Sendable {
            case exact(ExactIdentity)
            case scoped(kind: RecordKind?)
            case search(kind: RecordKind?, terms: [String], fields: Set<Field>)
        }

        let id: UUID
        let selectedScopeIDs: Set<ConfiguredSourceScopeID>
        let selectedDayViewID: DayViewID
        let projectionID: UUID
        let generationID: UUID
        let mode: Mode
        let authorizedSemanticFields: Set<Field>
        let semanticCandidates: [SemanticCandidate]

        init(
            id: UUID,
            selectedScopeIDs: Set<ConfiguredSourceScopeID>,
            selectedDayViewID: DayViewID,
            projectionID: UUID,
            generationID: UUID,
            mode: Mode,
            authorizedSemanticFields: Set<Field> = [],
            semanticCandidates: [SemanticCandidate] = []
        ) {
            self.id = id
            self.selectedScopeIDs = selectedScopeIDs
            self.selectedDayViewID = selectedDayViewID
            self.projectionID = projectionID
            self.generationID = generationID
            self.mode = mode
            self.authorizedSemanticFields = authorizedSemanticFields
            self.semanticCandidates = semanticCandidates
        }
    }

    struct ScopeState: Equatable, Sendable {
        let configuredScopeID: ConfiguredSourceScopeID
        let sourceID: OpaqueSourceIdentity?
        let accountID: String?
        let availability: Availability
        let observedAt: Date?
        let validUntil: Date?
    }

    enum Rejection: Error, Equatable, Sendable {
        case disabled
        case runtimeUnavailable
        case malformedAuthority
        case malformedQuery
        case malformedInvalidation
        case replay
        case collision
        case unavailable(Availability)
    }

    enum Outcome: Equatable, Sendable {
        case noMatch(scopeStates: [ScopeState])
        case unavailable(scopeStates: [ScopeState])
        case matches([Match], scopeStates: [ScopeState])
    }

    struct Match: Equatable, Sendable {
        let identity: ExactIdentity
        let kind: RecordKind
        let configuredScopeID: ConfiguredSourceScopeID
        let evidence: Evidence
        let route: ExactRecordRoute
        let deterministicFields: [Field: String]
        let matchedFields: Set<Field>
        let semanticRankedFields: Set<Field>
        let semanticScore: Int?
    }

    enum Invalidation: Equatable, Sendable {
        case deletion(ExactIdentity)
        case permissionRevoked(ConfiguredSourceScopeID)
        case scopeExcluded(ConfiguredSourceScopeID)
        case retentionDeleted(ConfiguredSourceScopeID)
        case sourceReplaced(sourceID: OpaqueSourceIdentity, priorRevision: String)
        case viewChanged(DayViewID)
        case accountChanged(prior: String, current: String)
        case reset
    }

    struct Scope: Equatable, Sendable {
        let projectionID: UUID
        let dayViewID: DayViewID
        let selectedScopeIDs: Set<ConfiguredSourceScopeID>
        let generatedAt: Date
        let expiresAt: Date

        fileprivate var isWellFormed: Bool {
            projectionID != Self.zeroUUID
                && dayViewID.rawValue != Self.zeroUUID
                && !selectedScopeIDs.isEmpty
                && selectedScopeIDs.count <= 64
                && selectedScopeIDs.allSatisfy {
                    TrustedDayRetrieval.isBoundedIdentifier($0.rawValue)
                }
                && TrustedDayRetrieval.isFinite(generatedAt)
                && TrustedDayRetrieval.isFinite(expiresAt)
                && generatedAt < expiresAt
        }

        fileprivate static let zeroUUID = UUID(
            uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
        )
    }

    /// Opaque, one-use authority. Its shared seal owns the source material and
    /// clears it when claimed, so copied Authority values cannot create a
    /// second independent index or retain a second retrieval cache.
    struct Authority: @unchecked Sendable {
        fileprivate let seal: AuthoritySeal
    }

    /// Every Index copy points to the same mutable state. Invalidation removes
    /// cached records and coverage from that shared state before rotating its
    /// generation, so retaining an old value cannot recover removed content.
    struct Index: @unchecked Sendable {
        fileprivate let state: SharedState
        fileprivate let scope: Scope
        fileprivate let generation: UUID

        var generationID: UUID { generation }
        var selectedScopeIDs: Set<ConfiguredSourceScopeID> { scope.selectedScopeIDs }
        var selectedDayViewID: DayViewID { scope.dayViewID }
        var projectionID: UUID { scope.projectionID }
    }

    fileprivate struct AuthorityPayload {
        let scope: Scope
        let coverages: [SourceCoverage]
        let records: [Record]
        let generation: UUID
    }

    fileprivate final class AuthoritySeal: @unchecked Sendable {
        private let lock = NSLock()
        private var payload: AuthorityPayload?

        init(payload: AuthorityPayload) {
            self.payload = payload
        }

        func claim() throws -> AuthorityPayload {
            lock.lock()
            defer { lock.unlock() }
            guard let payload else { throw Rejection.replay }
            self.payload = nil
            return payload
        }
    }

    fileprivate struct UnavailableScope {
        let configuredScopeID: ConfiguredSourceScopeID
        let sourceID: OpaqueSourceIdentity?
        let accountID: String?
        let availability: Availability
    }

    fileprivate struct StateSnapshot {
        let scope: Scope
        let generation: UUID
        let records: [Record]
        let coverages: [ConfiguredSourceScopeID: SourceCoverage]
        let unavailableScopes: [ConfiguredSourceScopeID: UnavailableScope]
    }

    fileprivate final class SharedState: @unchecked Sendable {
        private let lock = NSLock()
        private let scope: Scope
        private var generation: UUID
        private var records: [String: Record]
        private var coverages: [ConfiguredSourceScopeID: SourceCoverage]
        private var unavailableScopes: [ConfiguredSourceScopeID: UnavailableScope] = [:]
        /// Query IDs remain consumed across invalidations. Rotation must not
        /// turn a prior replay into a fresh command.
        private var consumedQueries: [UUID: String] = [:]

        init(payload: AuthorityPayload) {
            scope = payload.scope
            generation = payload.generation
            records = Dictionary(uniqueKeysWithValues: payload.records.map { ($0.identity.key, $0) })
            coverages = Dictionary(uniqueKeysWithValues: payload.coverages.map { ($0.configuredScopeID, $0) })
        }

        func snapshot(expectedGeneration: UUID) throws -> StateSnapshot {
            lock.lock()
            defer { lock.unlock() }
            guard generation == expectedGeneration else {
                throw Rejection.unavailable(.stale)
            }
            return StateSnapshot(
                scope: scope,
                generation: generation,
                records: records.values.sorted { $0.identity.key < $1.identity.key },
                coverages: coverages,
                unavailableScopes: unavailableScopes
            )
        }

        func consume(expectedGeneration: UUID, id: UUID, digest: String) throws {
            lock.lock()
            defer { lock.unlock() }
            guard generation == expectedGeneration else {
                throw Rejection.unavailable(.stale)
            }
            if let prior = consumedQueries[id] {
                throw prior == digest ? Rejection.replay : Rejection.collision
            }
            consumedQueries[id] = digest
        }

        func invalidate(expectedGeneration: UUID, event: Invalidation) throws -> UUID {
            lock.lock()
            defer { lock.unlock() }
            guard generation == expectedGeneration else {
                throw Rejection.unavailable(.stale)
            }

            switch event {
            case let .deletion(identity):
                guard let removed = records.removeValue(forKey: identity.key),
                      removed.identity == identity,
                      let coverage = coverages[removed.configuredScopeID] else {
                    throw Rejection.malformedInvalidation
                }
                coverages[removed.configuredScopeID] = replacing(
                    coverage,
                    recordIdentities: coverage.recordIdentities.subtracting([removed.identity]),
                    evidenceIDs: coverage.evidenceIDs.subtracting([removed.evidence.evidenceID])
                )

            case let .permissionRevoked(scopeID):
                try removeScope(scopeID, as: .revoked)

            case let .scopeExcluded(scopeID):
                try removeScope(scopeID, as: .excluded)

            case let .retentionDeleted(scopeID):
                try removeScope(scopeID, as: .unavailable)

            case let .sourceReplaced(sourceID, priorRevision):
                guard TrustedDayRetrieval.isBoundedIdentifier(sourceID.rawValue),
                      TrustedDayRetrieval.isBoundedIdentifier(priorRevision) else {
                    throw Rejection.malformedInvalidation
                }
                let affected = coverages.values.filter {
                    $0.sourceID == sourceID && $0.sourceVersion == priorRevision
                }.map(\.configuredScopeID)
                guard !affected.isEmpty else { throw Rejection.malformedInvalidation }
                for scopeID in affected { try removeScope(scopeID, as: .stale) }

            case let .viewChanged(nextViewID):
                guard nextViewID.rawValue != Scope.zeroUUID,
                      nextViewID != scope.dayViewID else {
                    throw Rejection.malformedInvalidation
                }
                removeEveryScope(as: .stale)

            case let .accountChanged(prior, current):
                guard TrustedDayRetrieval.isBoundedIdentifier(prior),
                      TrustedDayRetrieval.isBoundedIdentifier(current),
                      prior != current else {
                    throw Rejection.malformedInvalidation
                }
                let affected = coverages.values.filter { $0.accountID == prior }.map(\.configuredScopeID)
                guard !affected.isEmpty else { throw Rejection.malformedInvalidation }
                for scopeID in affected { try removeScope(scopeID, as: .unavailable) }

            case .reset:
                removeEveryScope(as: .unavailable)
            }

            generation = UUID()
            return generation
        }

        private func removeScope(
            _ scopeID: ConfiguredSourceScopeID,
            as availability: Availability
        ) throws {
            guard let coverage = coverages.removeValue(forKey: scopeID) else {
                throw Rejection.malformedInvalidation
            }
            records = records.filter { $0.value.configuredScopeID != scopeID }
            unavailableScopes[scopeID] = .init(
                configuredScopeID: scopeID,
                sourceID: coverage.sourceID,
                accountID: coverage.accountID,
                availability: availability
            )
        }

        private func removeEveryScope(as availability: Availability) {
            for scopeID in scope.selectedScopeIDs {
                let coverage = coverages[scopeID]
                let prior = unavailableScopes[scopeID]
                unavailableScopes[scopeID] = .init(
                    configuredScopeID: scopeID,
                    sourceID: coverage?.sourceID ?? prior?.sourceID,
                    accountID: coverage?.accountID ?? prior?.accountID,
                    availability: availability
                )
            }
            records.removeAll(keepingCapacity: false)
            coverages.removeAll(keepingCapacity: false)
        }
    }

    static func makeIndex(featureEnabled: Bool, authority: Authority?) throws -> Index {
        guard featureEnabled else { throw Rejection.disabled }
        guard let authority else { throw Rejection.runtimeUnavailable }
        let payload = try authority.seal.claim()
        try validate(payload)
        let state = SharedState(payload: payload)
        return .init(state: state, scope: payload.scope, generation: payload.generation)
    }

    /// Invalidates shared cached material first, then returns the only Index
    /// value bound to the new generation. All previously copied values fail
    /// closed as stale.
    static func invalidating(_ index: Index, event: Invalidation) throws -> Index {
        let next = try index.state.invalidate(expectedGeneration: index.generation, event: event)
        return .init(state: index.state, scope: index.scope, generation: next)
    }

    /// Derives rank metadata from exact indexed values. The helper cannot add
    /// text, an identity, or a field that is absent from the current index.
    static func semanticCandidate(
        for identity: ExactIdentity,
        fields: Set<Field>,
        score: Int,
        in index: Index
    ) throws -> SemanticCandidate {
        let snapshot = try index.state.snapshot(expectedGeneration: index.generation)
        guard !fields.isEmpty,
              (-1_000_000...1_000_000).contains(score),
              let record = snapshot.records.first(where: { $0.identity == identity }),
              record.privacy == .visible,
              record.evidence.currentness == .current,
              record.evidence.completeness == .current,
              fields.allSatisfy({ record.allowedFields[$0] != nil }) else {
            throw Rejection.malformedQuery
        }
        return .init(
            identity: identity,
            fields: fields,
            indexedValuesDigest: indexedValuesDigest(record: record, fields: fields),
            generationID: snapshot.generation,
            score: score
        )
    }

    static func query(_ query: Query, in index: Index, now: Date) throws -> (Outcome, Index) {
        let snapshot = try index.state.snapshot(expectedGeneration: index.generation)
        guard isFinite(now),
              now >= snapshot.scope.generatedAt,
              now < snapshot.scope.expiresAt else {
            throw Rejection.unavailable(.stale)
        }
        try validate(query, against: snapshot)

        let candidateRecords = snapshot.records.filter {
            query.selectedScopeIDs.contains($0.configuredScopeID)
                && doesMatch(query.mode, record: $0)
        }
        let deterministicRecords = candidateRecords.filter { isDisplayable($0, now: now) }
        try validateSemanticCandidates(
            query.semanticCandidates,
            against: deterministicRecords,
            query: query,
            generation: snapshot.generation
        )

        let scopeStates = scopeStates(
            for: query,
            candidateRecords: candidateRecords,
            snapshot: snapshot,
            now: now
        )
        let ranking = Dictionary(uniqueKeysWithValues: query.semanticCandidates.map { ($0.identity, $0) })
        let matches = deterministicRecords
            .sorted { lhs, rhs in
                let leftScore = ranking[lhs.identity]?.score
                let rightScore = ranking[rhs.identity]?.score
                if leftScore != rightScore { return (leftScore ?? Int.min) > (rightScore ?? Int.min) }
                return lhs.identity.key < rhs.identity.key
            }
            .map {
                match(
                    for: $0,
                    query: query,
                    scope: snapshot.scope,
                    generation: snapshot.generation,
                    candidate: ranking[$0.identity]
                )
            }

        try index.state.consume(
            expectedGeneration: index.generation,
            id: query.id,
            digest: queryDigest(query)
        )

        if !matches.isEmpty { return (.matches(matches, scopeStates: scopeStates), index) }
        if scopeStates.contains(where: { $0.availability != .current }) {
            return (.unavailable(scopeStates: scopeStates), index)
        }
        return (.noMatch(scopeStates: scopeStates), index)
    }

    private static func validate(_ payload: AuthorityPayload) throws {
        guard payload.scope.isWellFormed,
              payload.generation != Scope.zeroUUID,
              payload.coverages.count <= 64,
              payload.records.count <= 10_000 else {
            throw Rejection.malformedAuthority
        }

        let coverageScopes = payload.coverages.map(\.configuredScopeID)
        guard coverageScopes.count == Set(coverageScopes).count,
              Set(coverageScopes) == payload.scope.selectedScopeIDs,
              payload.records.allSatisfy({ payload.scope.selectedScopeIDs.contains($0.configuredScopeID) }) else {
            throw Rejection.malformedAuthority
        }

        let identityKeys = payload.records.map(\.identity.key)
        let identities = payload.records.map(\.identity)
        let evidenceIDs = payload.records.map(\.evidence.evidenceID)
        guard identityKeys.count == Set(identityKeys).count,
              identities.count == Set(identities).count,
              evidenceIDs.count == Set(evidenceIDs).count,
              evidenceIDs.allSatisfy({ $0.rawValue != Scope.zeroUUID }) else {
            throw Rejection.malformedAuthority
        }

        let recordsByScope = Dictionary(grouping: payload.records, by: \.configuredScopeID)
        for coverage in payload.coverages {
            guard valid(coverage, in: payload.scope) else {
                throw Rejection.malformedAuthority
            }
            let records = recordsByScope[coverage.configuredScopeID, default: []]
            guard Set(records.map(\.identity)) == coverage.recordIdentities,
                  Set(records.map(\.evidence.evidenceID)) == coverage.evidenceIDs,
                  records.allSatisfy({ valid($0, coverage: coverage, scope: payload.scope) }) else {
                throw Rejection.malformedAuthority
            }
        }
    }

    private static func valid(_ coverage: SourceCoverage, in scope: Scope) -> Bool {
        isBoundedIdentifier(coverage.configuredScopeID.rawValue)
            && isBoundedIdentifier(coverage.sourceID.rawValue)
            && isBoundedIdentifier(coverage.accountID)
            && coverage.sourceSnapshotID != Scope.zeroUUID
            && isBoundedIdentifier(coverage.sourceVersion)
            && isFinite(coverage.observedAt)
            && isFinite(coverage.validUntil)
            && coverage.observedAt <= scope.generatedAt
            && coverage.observedAt < coverage.validUntil
            && coverage.validUntil > scope.generatedAt
            && coverage.selectedDayViewID == scope.dayViewID
            && coverage.projectionID == scope.projectionID
            && coverage.recordIdentities.count == coverage.evidenceIDs.count
            && coverage.recordIdentities.count <= 10_000
            && coverage.recordIdentities.allSatisfy(\.isWellFormed)
            && coverage.evidenceIDs.allSatisfy { $0.rawValue != Scope.zeroUUID }
    }

    private static func valid(_ record: Record, coverage: SourceCoverage, scope: Scope) -> Bool {
        guard record.identity.isWellFormed,
              record.configuredScopeID == coverage.configuredScopeID,
              record.identity.sourceID == coverage.sourceID,
              record.identity.accountID == coverage.accountID,
              record.identity.revision == coverage.sourceVersion,
              record.evidence.configuredScopeID == coverage.configuredScopeID,
              record.evidence.sourceSnapshotID == coverage.sourceSnapshotID,
              record.evidence.sourceVersion == coverage.sourceVersion,
              record.evidence.observedAt == coverage.observedAt,
              record.evidence.validUntil == coverage.validUntil,
              record.evidence.completeness == coverage.completeness,
              record.evidence.currentness == coverage.currentness,
              record.evidence.selectedDayViewID == scope.dayViewID,
              record.evidence.projectionID == scope.projectionID else {
            return false
        }

        let mayCarryText = record.privacy == .visible
            && coverage.currentness == .current
            && coverage.completeness == .current
        if mayCarryText {
            return !record.allowedFields.isEmpty
                && record.allowedFields.values.allSatisfy(isBoundedText)
        }
        return record.allowedFields.isEmpty
    }

    private static func validate(_ query: Query, against snapshot: StateSnapshot) throws {
        guard query.id != Scope.zeroUUID,
              !query.selectedScopeIDs.isEmpty,
              query.selectedScopeIDs.count <= 64,
              query.selectedScopeIDs.isSubset(of: snapshot.scope.selectedScopeIDs),
              query.selectedScopeIDs.allSatisfy({ isBoundedIdentifier($0.rawValue) }),
              query.selectedDayViewID == snapshot.scope.dayViewID,
              query.projectionID == snapshot.scope.projectionID,
              query.generationID == snapshot.generation else {
            throw Rejection.malformedQuery
        }

        switch query.mode {
        case let .exact(identity):
            guard identity.isWellFormed,
                  query.authorizedSemanticFields.isEmpty,
                  query.semanticCandidates.isEmpty else {
                throw Rejection.malformedQuery
            }

        case .scoped:
            break

        case let .search(_, terms, fields):
            let normalized = terms.compactMap(normalize)
            guard !terms.isEmpty,
                  terms.count <= 8,
                  normalized.count == terms.count,
                  Set(normalized).count == normalized.count,
                  !fields.isEmpty,
                  terms.allSatisfy({ $0.utf8.count <= 256 }) else {
                throw Rejection.malformedQuery
            }
        }

        let candidateKeys = query.semanticCandidates.map(\.identity.key)
        guard candidateKeys.count == Set(candidateKeys).count,
              query.semanticCandidates.allSatisfy({ candidate in
                  candidate.identity.isWellFormed
                      && !candidate.fields.isEmpty
                      && candidate.fields.isSubset(of: query.authorizedSemanticFields)
                      && candidate.generationID == snapshot.generation
                      && isSHA256(candidate.indexedValuesDigest)
                      && (-1_000_000...1_000_000).contains(candidate.score)
              }) else {
            throw Rejection.malformedQuery
        }
    }

    private static func validateSemanticCandidates(
        _ candidates: [SemanticCandidate],
        against records: [Record],
        query: Query,
        generation: UUID
    ) throws {
        let byIdentity = Dictionary(uniqueKeysWithValues: records.map { ($0.identity, $0) })
        guard candidates.allSatisfy({ candidate in
            guard candidate.generationID == generation,
                  let record = byIdentity[candidate.identity],
                  candidate.fields.isSubset(of: query.authorizedSemanticFields),
                  candidate.fields.allSatisfy({ record.allowedFields[$0] != nil }) else {
                return false
            }
            return candidate.indexedValuesDigest == indexedValuesDigest(
                record: record,
                fields: candidate.fields
            )
        }) else {
            throw Rejection.malformedQuery
        }
    }

    private static func scopeStates(
        for query: Query,
        candidateRecords: [Record],
        snapshot: StateSnapshot,
        now: Date
    ) -> [ScopeState] {
        var states = query.selectedScopeIDs.map { scopeID -> ScopeState in
            if let unavailable = snapshot.unavailableScopes[scopeID] {
                return .init(
                    configuredScopeID: scopeID,
                    sourceID: unavailable.sourceID,
                    accountID: unavailable.accountID,
                    availability: unavailable.availability,
                    observedAt: nil,
                    validUntil: nil
                )
            }
            guard let coverage = snapshot.coverages[scopeID] else {
                return .init(
                    configuredScopeID: scopeID,
                    sourceID: nil,
                    accountID: nil,
                    availability: .unavailable,
                    observedAt: nil,
                    validUntil: nil
                )
            }
            return .init(
                configuredScopeID: scopeID,
                sourceID: coverage.sourceID,
                accountID: coverage.accountID,
                availability: availability(for: coverage, now: now),
                observedAt: coverage.observedAt,
                validUntil: coverage.validUntil
            )
        }

        if case .exact = query.mode,
           let record = candidateRecords.first,
           let position = states.firstIndex(where: {
               $0.configuredScopeID == record.configuredScopeID
           }) {
            let exactAvailability: Availability
            if record.privacy == .excludedFromView {
                exactAvailability = .excluded
            } else if record.privacy == .privateRecord {
                exactAvailability = .unavailable
            } else if record.evidence.currentness != .current {
                exactAvailability = record.evidence.currentness
            } else if record.evidence.completeness != .current {
                exactAvailability = .incomplete
            } else if record.evidence.observedAt > now || record.evidence.validUntil <= now {
                exactAvailability = .stale
            } else {
                exactAvailability = states[position].availability
            }
            let prior = states[position]
            states[position] = .init(
                configuredScopeID: prior.configuredScopeID,
                sourceID: prior.sourceID,
                accountID: prior.accountID,
                availability: exactAvailability,
                observedAt: prior.observedAt,
                validUntil: prior.validUntil
            )
        }

        return states.sorted { $0.configuredScopeID.rawValue < $1.configuredScopeID.rawValue }
    }

    private static func availability(for coverage: SourceCoverage, now: Date) -> Availability {
        if coverage.observedAt > now || coverage.validUntil <= now { return .stale }
        if coverage.currentness != .current { return coverage.currentness }
        if coverage.completeness != .current { return .incomplete }
        return .current
    }

    private static func doesMatch(_ mode: Query.Mode, record: Record) -> Bool {
        switch mode {
        case let .exact(identity):
            return record.identity == identity

        case let .scoped(kind):
            return kind.map { record.identity.kind == $0 } ?? true

        case let .search(kind, terms, fields):
            guard kind.map({ record.identity.kind == $0 }) ?? true,
                  let normalizedTerms = normalizedTerms(terms) else {
                return false
            }
            return normalizedTerms.allSatisfy { term in
                fields.contains { field in
                    normalize(record.allowedFields[field] ?? "")?.contains(term) == true
                }
            }
        }
    }

    private static func isDisplayable(_ record: Record, now: Date) -> Bool {
        record.privacy == .visible
            && record.evidence.currentness == .current
            && record.evidence.completeness == .current
            && record.evidence.observedAt <= now
            && record.evidence.validUntil > now
    }

    private static func match(
        for record: Record,
        query: Query,
        scope: Scope,
        generation: UUID,
        candidate: SemanticCandidate?
    ) -> Match {
        let matched: Set<Field>
        switch query.mode {
        case let .search(_, terms, fields):
            matched = Set(fields.filter { field in
                terms.contains { term in
                    guard let normalizedTerm = normalize(term),
                          let value = normalize(record.allowedFields[field] ?? "") else {
                        return false
                    }
                    return value.contains(normalizedTerm)
                }
            })
        default:
            matched = []
        }
        return .init(
            identity: record.identity,
            kind: record.identity.kind,
            configuredScopeID: record.configuredScopeID,
            evidence: record.evidence,
            route: .init(
                identity: record.identity,
                configuredScopeID: record.configuredScopeID,
                dayViewID: scope.dayViewID,
                projectionID: scope.projectionID,
                generationID: generation
            ),
            deterministicFields: record.allowedFields,
            matchedFields: matched,
            semanticRankedFields: candidate?.fields ?? [],
            semanticScore: candidate?.score
        )
    }

    private static func replacing(
        _ coverage: SourceCoverage,
        recordIdentities: Set<ExactIdentity>,
        evidenceIDs: Set<SourceEvidenceID>
    ) -> SourceCoverage {
        .init(
            configuredScopeID: coverage.configuredScopeID,
            sourceID: coverage.sourceID,
            accountID: coverage.accountID,
            sourceSnapshotID: coverage.sourceSnapshotID,
            sourceVersion: coverage.sourceVersion,
            observedAt: coverage.observedAt,
            validUntil: coverage.validUntil,
            completeness: coverage.completeness,
            currentness: coverage.currentness,
            selectedDayViewID: coverage.selectedDayViewID,
            projectionID: coverage.projectionID,
            recordIdentities: recordIdentities,
            evidenceIDs: evidenceIDs
        )
    }

    private static func indexedValuesDigest(record: Record, fields: Set<Field>) -> String {
        let values = fields.sorted { $0.rawValue < $1.rawValue }.flatMap { field in
            [field.rawValue, record.allowedFields[field] ?? ""]
        }
        return digest([record.identity.key] + values)
    }

    private static func queryDigest(_ query: Query) -> String {
        let mode: [String]
        switch query.mode {
        case let .exact(identity):
            mode = ["exact", identity.key]
        case let .scoped(kind):
            mode = ["scoped", kind?.rawValue ?? "all"]
        case let .search(kind, terms, fields):
            mode = ["search", kind?.rawValue ?? "all"]
                + (normalizedTerms(terms) ?? []).sorted()
                + fields.map(\.rawValue).sorted()
        }
        let candidates = query.semanticCandidates
            .sorted { $0.identity.key < $1.identity.key }
            .flatMap {
                [$0.identity.key]
                    + $0.fields.map(\.rawValue).sorted()
                    + [$0.indexedValuesDigest, $0.generationID.uuidString, String($0.score)]
            }
        return digest(
            [
                query.selectedDayViewID.rawValue.uuidString,
                query.projectionID.uuidString,
                query.generationID.uuidString
            ]
                + query.selectedScopeIDs.map(\.rawValue).sorted()
                + mode
                + query.authorizedSemanticFields.map(\.rawValue).sorted()
                + candidates
        )
    }

    private static func normalizedTerms(_ terms: [String]) -> [String]? {
        let normalized = terms.compactMap(normalize)
        return normalized.count == terms.count ? normalized : nil
    }

    private nonisolated static func normalize(_ value: String) -> String? {
        let locale = Locale(identifier: "en_US_POSIX")
        let normalized = value
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: locale)
            .lowercased(with: locale)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
        return normalized.isEmpty ? nil : normalized
    }

    fileprivate static func digest(_ values: [String]) -> String {
        let bytes = values.reduce(into: Data()) { data, value in
            let encoded = Data(value.utf8)
            var length = UInt64(encoded.count).bigEndian
            withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
            data.append(encoded)
        }
        return SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { $0.isHexDigit }
    }

    private static func isBoundedIdentifier(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && trimmed == value && value.utf8.count <= 512
    }

    private nonisolated static func isBoundedText(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && value.utf8.count <= 4_096
    }

    private static func isFinite(_ date: Date) -> Bool {
        date.timeIntervalSinceReferenceDate.isFinite
    }
}

enum TrustedDayRetrievalRuntimeAuthority {
    static func unavailable() -> TrustedDayRetrieval.Authority? { nil }
}

#if DEBUG
enum TrustedDayRetrievalFixtureAuthorityIssuer {
    static func issue(
        scope: TrustedDayRetrieval.Scope,
        coverages: [TrustedDayRetrieval.SourceCoverage],
        records: [TrustedDayRetrieval.Record],
        generation: UUID
    ) -> TrustedDayRetrieval.Authority {
        let payload = TrustedDayRetrieval.AuthorityPayload(
            scope: scope,
            coverages: coverages,
            records: records,
            generation: generation
        )
        return .init(seal: .init(payload: payload))
    }
}
#endif
