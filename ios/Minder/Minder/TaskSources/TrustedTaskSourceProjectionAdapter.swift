import CryptoKit
import Foundation

/// Converts sealed, exact selected-list receipts into a source-neutral,
/// unmounted task projection. It never reads a provider or writes a source.
/// Central Today composition remains a separate, explicit integration step.
struct TrustedTaskSourceProjectionAdapter {
    private struct UnderlyingSelection: Hashable {
        let accountIdentity: OpaqueSourceIdentity
        let sourceIdentity: OpaqueSourceIdentity
        let listIdentity: OpaqueSourceIdentity

        init(_ selection: TaskSourceSelection) {
            accountIdentity = selection.accountIdentity
            sourceIdentity = selection.sourceIdentity
            listIdentity = selection.listIdentity
        }
    }

    struct ConfiguredScope: Equatable, Sendable {
        let selection: TaskSourceSelection

        var isWellFormed: Bool {
            selection.isWellFormed && selection.bindsConfiguredScope && selection.usesCorrectDisclosure
        }
    }

    struct Projection: Equatable, Sendable {
        let configuredScope: ConfiguredSourceScope
        let sourceVersion: String
        let observedAt: Date
        let evidence: [SourceEvidence]
        let cards: [TrustedTaskTodayCard]
    }

    struct DurableReceipt: Equatable, Sendable {
        let issuerID: String
        let selection: TaskSourceSelection
        let sourceVersion: String
        let observedAt: Date
        let batchDigest: String
        let issuedAt: Date
        let expiresAt: Date

        fileprivate init(issuerID: String, selection: TaskSourceSelection, sourceVersion: String, observedAt: Date, batchDigest: String, issuedAt: Date, expiresAt: Date) {
            self.issuerID = issuerID
            self.selection = selection
            self.sourceVersion = sourceVersion
            self.observedAt = observedAt
            self.batchDigest = batchDigest
            self.issuedAt = issuedAt
            self.expiresAt = expiresAt
        }

        fileprivate var isWellFormed: Bool {
            !issuerID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && selection.isWellFormed
                && selection.bindsConfiguredScope
                && selection.usesCorrectDisclosure
                && !sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                && observedAt.timeIntervalSinceReferenceDate.isFinite
                && issuedAt.timeIntervalSinceReferenceDate.isFinite
                && expiresAt.timeIntervalSinceReferenceDate.isFinite
                && observedAt <= issuedAt
                && issuedAt < expiresAt
                && !batchDigest.isEmpty
        }
    }

    struct VerifiedSnapshot: Equatable, Sendable {
        let receipt: DurableReceipt
        let batch: TaskSourceReadBatch

        fileprivate init(receipt: DurableReceipt, batch: TaskSourceReadBatch) {
            self.receipt = receipt
            self.batch = batch
        }

        fileprivate func isValid(at now: Date) -> Bool {
            now.timeIntervalSinceReferenceDate.isFinite
                && receipt.isWellFormed
                && receipt.issuedAt <= now
                && now < receipt.expiresAt
        }
    }

    /// Intentionally empty until a production authority owns device-key
    /// issuance and explicit central runtime composition.
    enum RuntimeAuthority {
        static func currentSnapshots() -> [VerifiedSnapshot] {
            guard let payload = TaskSourceLocalAuthority.currentValidatedPayload() else { return [] }
            return snapshots(from: payload)
        }

        /// The only production entry point. It delegates persistence and all
        /// exact-set/HMAC/high-water validation to the local authority, then
        /// seals the returned opaque payload in this file.
        static func acceptReviewedOutputs(
            _ outputs: [TaskSourceAdapterOutput],
            configuredScopes: [ConfiguredScope],
            now: Date,
            expiresAt: Date
        ) -> Result<[VerifiedSnapshot], TaskSourceLocalAuthorityError> {
            switch TaskSourceLocalAuthority.persistReviewedOutputs(reviewedOutputs: outputs, configuredScopes: configuredScopes, now: now, expiresAt: expiresAt) {
            case let .success(payload): return .success(snapshots(from: payload))
            case let .failure(error): return .failure(error)
            }
        }

        private static func snapshots(from payload: TaskSourceAuthorityValidatedPayload) -> [VerifiedSnapshot] {
            guard payload.issuedAt < payload.expiresAt else { return [] }
            let batches = payload.batches
            let snapshots = batches.compactMap { batch -> VerifiedSnapshot? in
                guard batch.isWellFormed,
                      batch.adapterObservation.permission == .authorized,
                      batch.adapterObservation.refresh == .current,
                      batch.adapterObservation.issue == nil,
                      batch.observedAt <= payload.issuedAt,
                      batch.items.allSatisfy({ $0.identity.sourceVersion == $0.provenance.sourceVersion }) else { return nil }
                let versions = Set(batch.items.map { $0.identity.sourceVersion })
                guard versions.count <= 1 else { return nil }
                let version = versions.first ?? "empty-current-batch"
                let receipt = DurableReceipt(
                    issuerID: "task-source-local-v1",
                    selection: batch.selection,
                    sourceVersion: version,
                    observedAt: batch.observedAt,
                    batchDigest: canonicalBatchDigest(batch),
                    issuedAt: payload.issuedAt,
                    expiresAt: payload.expiresAt
                )
                return .init(receipt: receipt, batch: batch)
            }
            return snapshots.count == batches.count ? snapshots : []
        }

        static func accepts(_ issuerID: String) -> Bool {
            if issuerID == "task-source-local-v1" { return true }
#if DEBUG
            return issuerID == "task-source-fixture-v1"
#else
            return false
#endif
        }
    }

    static func project(
        verifiedSnapshots: [VerifiedSnapshot],
        configuredScopes: [ConfiguredScope],
        now: Date
    ) -> [Projection] {
        let configured = Dictionary(grouping: configuredScopes, by: { $0.selection.configuredScope.id })
        let snapshots = Dictionary(grouping: verifiedSnapshots, by: { $0.receipt.selection.configuredScope.id })
        guard configured.values.allSatisfy({ $0.count == 1 }),
              snapshots.values.allSatisfy({ $0.count == 1 }),
              Set(configuredScopes.map { UnderlyingSelection($0.selection) }).count == configuredScopes.count,
              Set(configured.keys) == Set(snapshots.keys) else { return [] }

        var projections: [Projection] = []
        for snapshot in verifiedSnapshots {
            guard snapshot.isValid(at: now),
                  RuntimeAuthority.accepts(snapshot.receipt.issuerID),
                  let configuredScope = configured[snapshot.receipt.selection.configuredScope.id]?.first,
                  configuredScope.isWellFormed,
                  configuredScope.selection == snapshot.receipt.selection,
                  snapshot.batch.isWellFormed,
                  snapshot.batch.selection == snapshot.receipt.selection,
                  snapshot.batch.observedAt == snapshot.receipt.observedAt,
                  snapshot.receipt.batchDigest == canonicalBatchDigest(snapshot.batch),
                  snapshot.batch.items.allSatisfy({ $0.identity.sourceVersion == snapshot.receipt.sourceVersion && $0.provenance.sourceVersion == snapshot.receipt.sourceVersion }),
                  snapshot.receipt.selection.configuredScope.adapterKind == .reminders || snapshot.receipt.selection.configuredScope.adapterKind == .taskProvider else { return [] }

            var evidence: [SourceEvidence] = []
            var cards: [TrustedTaskTodayCard] = []
            for item in snapshot.batch.items {
                evidence.append(sourceEvidence(item))
                if let value = card(item) { cards.append(value) }
            }
            guard Set(evidence.map(\.id)).count == evidence.count,
                  Set(cards.map(\.stableID)).count == cards.count else { return [] }
            projections.append(.init(configuredScope: snapshot.receipt.selection.configuredScope, sourceVersion: snapshot.receipt.sourceVersion, observedAt: snapshot.receipt.observedAt, evidence: evidence, cards: cards))
        }
        return projections
    }

    /// The only bridge into central Today composition. It accepts the same
    /// sealed snapshots as `project`, never raw adapter arrays, and turns any
    /// missing, changed, expired, or colliding receipt into no source rows.
    static func sourceRows(
        verifiedSnapshots: [VerifiedSnapshot],
        configuredScopes: [ConfiguredScope],
        now: Date
    ) -> [TrustedProjectionRuntimeAssembler.SourceRows] {
        let projections = project(
            verifiedSnapshots: verifiedSnapshots,
            configuredScopes: configuredScopes,
            now: now
        )
        guard projections.count == configuredScopes.count else { return [] }
        return projections.map { projection in
            let records = projection.cards.map { card in
                TrustedTodayProjector.Record(
                    item: .importedTask(card),
                    evidenceID: card.evidenceID,
                    configuredSourceScopeID: card.configuredSourceScopeID,
                    person: card.assigneeLabel,
                    category: nil,
                    kind: card.recordKind
                )
            }
            let snapshot = SourceSnapshot(
                id: stableSnapshotID(scope: projection.configuredScope.id, sourceVersion: projection.sourceVersion),
                adapterKind: projection.configuredScope.adapterKind,
                configuredScope: projection.configuredScope,
                permissionState: .authorized,
                refreshState: .current,
                completeness: .complete,
                observedAt: projection.observedAt,
                lastSuccessfulObservationAt: projection.observedAt,
                retainedEvidencePolicy: .doNotDisplay,
                issueReason: nil,
                recoveryRoute: .action(kind: .viewSource, opaqueRouteID: projection.configuredScope.id.rawValue),
                sourceVersion: projection.sourceVersion,
                evidenceIDs: projection.evidence.map(\.id)
            )
            return .init(readResult: .init(snapshot: snapshot, evidence: projection.evidence), records: records)
        }
    }

    private static func stableSnapshotID(scope: ConfiguredSourceScopeID, sourceVersion: String) -> UUID {
        var bytes = Array(SHA256.hash(data: Data("task-source-snapshot|\(scope.rawValue)|\(sourceVersion)".utf8)))
        bytes[6] = (bytes[6] & 0x0F) | 0x50
        bytes[8] = (bytes[8] & 0x3F) | 0x80
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7], bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    private static func card(_ item: TaskSourceItem) -> TrustedTaskTodayCard? {
        guard case .open = item.completion else { return nil }
        let timing: TrustedTaskTodayCard.Timing
        if let block = item.temporalFacts.scheduledBlock {
            timing = .scheduled(block)
        } else if let meeting = item.temporalFacts.meetingStart {
            timing = .meeting(meeting)
        } else if let due = item.temporalFacts.dueAt {
            timing = .due(due)
        } else {
            timing = .unscheduled
        }
        return .init(
            stableID: item.identity.replayKey,
            title: item.displayTitle,
            sourceName: item.identity.selection.configuredScope.displayName,
            configuredSourceScopeID: item.identity.selection.configuredScope.id,
            occurrenceIdentity: item.identity.occurrenceIdentity,
            evidenceID: item.provenance.evidenceID,
            recordKind: item.identity.recordKind,
            timing: timing,
            assigneeLabel: item.assignee?.displayLabel,
            providerStatus: item.providerStatus.opaqueValue
        )
    }

    private static func sourceEvidence(_ item: TaskSourceItem) -> SourceEvidence {
        var fields: [FieldEvidence] = []
        if let due = item.temporalFacts.dueAt {
            fields.append(.init(meaning: .due, kind: .sourceField, opaqueFieldReference: "due", valueFingerprint: item.contentFingerprint, value: .instant(due), visibility: .sourceInspectionOnly, observedAt: item.provenance.observedAt, sourceVersion: item.identity.sourceVersion))
        }
        if let block = item.temporalFacts.scheduledBlock {
            fields.append(.init(meaning: .start, kind: .sourceField, opaqueFieldReference: "scheduled-start", valueFingerprint: item.contentFingerprint, value: .instant(block.start), visibility: .sourceInspectionOnly, observedAt: item.provenance.observedAt, sourceVersion: item.identity.sourceVersion))
            fields.append(.init(meaning: .end, kind: .sourceField, opaqueFieldReference: "scheduled-end", valueFingerprint: item.contentFingerprint, value: .instant(block.end), visibility: .sourceInspectionOnly, observedAt: item.provenance.observedAt, sourceVersion: item.identity.sourceVersion))
        }
        if let meeting = item.temporalFacts.meetingStart {
            fields.append(.init(meaning: .start, kind: .sourceField, opaqueFieldReference: "meeting-start", valueFingerprint: item.contentFingerprint, value: .instant(meeting), visibility: .sourceInspectionOnly, observedAt: item.provenance.observedAt, sourceVersion: item.identity.sourceVersion))
        }
        return .init(id: item.provenance.evidenceID, configuredSourceScopeID: item.provenance.configuredScopeID, exactSourceIdentity: item.provenance.sourceIdentity, occurrenceIdentity: item.identity.occurrenceIdentity, recordKind: item.identity.recordKind, fieldEvidence: fields, observedAt: item.provenance.observedAt, sourceVersion: item.identity.sourceVersion)
    }

    fileprivate static func canonicalBatchDigest(_ batch: TaskSourceReadBatch) -> String {
        let items = batch.items.map(\.canonicalDigest).sorted().joined(separator: ",")
        let material = [batch.selection.configuredScope.id.rawValue, batch.selection.accountIdentity.rawValue, batch.selection.listIdentity.rawValue, batch.selection.sourceIdentity.rawValue, String(batch.observedAt.timeIntervalSinceReferenceDate), items].joined(separator: "\\u{1F}")
        return SHA256.hash(data: Data(material.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

#if DEBUG
enum TrustedTaskSourceFixtureAuthorityIssuer {
    static func issueCurrent(batch: TaskSourceReadBatch, sourceVersion: String, issuedAt: Date, expiresAt: Date) -> TrustedTaskSourceProjectionAdapter.VerifiedSnapshot? {
        guard batch.isWellFormed,
              batch.adapterObservation.permission == .authorized,
              batch.adapterObservation.refresh == .current,
              batch.adapterObservation.issue == nil,
              !sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              batch.observedAt <= issuedAt,
              issuedAt < expiresAt,
              batch.items.allSatisfy({ $0.identity.sourceVersion == sourceVersion && $0.provenance.sourceVersion == sourceVersion }) else { return nil }
        let receipt = TrustedTaskSourceProjectionAdapter.DurableReceipt(issuerID: "task-source-fixture-v1", selection: batch.selection, sourceVersion: sourceVersion, observedAt: batch.observedAt, batchDigest: TrustedTaskSourceProjectionAdapter.canonicalBatchDigest(batch), issuedAt: issuedAt, expiresAt: expiresAt)
        return .init(receipt: receipt, batch: batch)
    }
}
#endif
