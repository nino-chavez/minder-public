import Foundation

/// The only conversion from an adapter-owned source read into offline source
/// provenance. Account identity is deliberately supplied by that source owner;
/// this type never derives it from a display name, a view, or device state.
struct TrustedDayOfflineSourceProvenance: Equatable, Sendable {
    let accountID: String
    let source: OfflineContinuitySourceState
    let evidence: [SourceEvidenceID: OfflineContinuityProvenance]

    init?(accountID: String, read: SourceAdapterReadResult, expiresAt: Date) {
        let snapshot = read.snapshot
        guard !accountID.isEmpty,
              snapshot.permissionState == .authorized,
              snapshot.refreshState == .current,
              snapshot.completeness == .complete,
              snapshot.retainedEvidencePolicy == .doNotDisplay,
              snapshot.issueReason == nil,
              snapshot.observedAt <= expiresAt,
              Set(read.evidence.map(\.id)) == Set(snapshot.evidenceIDs),
              read.evidence.allSatisfy({ $0.configuredSourceScopeID == snapshot.configuredScope.id && $0.exactSourceIdentity == snapshot.configuredScope.exactSourceIdentity && $0.sourceVersion == snapshot.sourceVersion }) else { return nil }

        self.accountID = accountID
        let scopeID = snapshot.configuredScope.id.rawValue
        let sourceID = snapshot.configuredScope.exactSourceIdentity.rawValue
        let snapshotID = snapshot.id.uuidString
        let evidenceVersion = snapshot.contractVersion.rawValue
        source = .init(accountID: accountID, sourceID: sourceID, scopeID: scopeID, snapshotID: snapshotID, observedAt: snapshot.observedAt, expiresAt: expiresAt, coverage: .complete, permission: .authorized, sourceVersion: snapshot.sourceVersion, evidenceVersion: evidenceVersion)
        let provenance = OfflineContinuityProvenance(accountID: accountID, sourceID: sourceID, scopeID: scopeID, snapshotID: snapshotID, sourceVersion: snapshot.sourceVersion, evidenceVersion: evidenceVersion)
        evidence = Dictionary(uniqueKeysWithValues: read.evidence.map { ($0.id, provenance) })
    }
}

/// A fail-closed sealing boundary. It accepts values only after their adapter
/// owner has supplied exact provenance. Projection code cannot manufacture
/// source identity, evidence versions, or view membership here.
struct TrustedTodayOfflineCheckpointAssembler {
    struct Input: Sendable {
        let contractCommit: String
        let createdAt: Date
        let expectedViewIDs: Set<String>
        let sources: [TrustedDayOfflineSourceProvenance]
        let payloads: [OfflineContinuityProjectionPayload]
        let views: [OfflineContinuityDayView]
    }

    static func assemble(_ input: Input, runtime: TrustedDayOfflineTransportRuntime) -> OfflineContinuityCheckpoint? {
        guard input.expectedViewIDs == Set(input.views.map(\.viewID)),
              input.expectedViewIDs.contains("All"),
              Set(input.sources.map { $0.source.scopeID }).count == input.sources.count else { return nil }
        let knownEvidence = input.sources.reduce(into: Set<OfflineContinuityProvenance>()) { result, source in
            result.formUnion(source.evidence.values)
        }
        let values = input.payloads.flatMap(\.values) + input.views.flatMap { $0.payloads.flatMap(\.values) }
        // A complete selected Calendar may honestly contain no events. Empty
        // typed payloads are therefore valid; any rendered value still needs
        // exact source evidence and cannot appear from an empty source.
        guard values.allSatisfy({ knownEvidence.contains($0.provenance) }) else { return nil }
        let checkpointInput = OfflineContinuityCheckpointInput(contractCommit: input.contractCommit, createdAt: input.createdAt, sources: input.sources.map(\.source), payloads: input.payloads, views: input.views)
        return runtime.checkpoint(input: checkpointInput)
    }
}
