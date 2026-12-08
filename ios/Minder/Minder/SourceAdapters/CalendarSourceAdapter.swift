import Foundation

/// The observed state of one configured EventKit calendar. It is supplied by an
/// existing EventKit reader; this adapter never owns the event store or asks for access.
enum CalendarSourceReadState {
    case current([CalendarEventSnapshot])
    case refreshing
    case stale
    case failed
    case removed
    case unsupported
}

struct CalendarSourceAdapter: TrustedDaySourceReading {
    let calendar: CalendarChoice
    let permissionState: SourcePermissionState
    let readState: CalendarSourceReadState
    let lastSuccessfulObservationAt: Date?

    var configuredScope: ConfiguredSourceScope {
        calendar.trustedDayConfiguredScope
    }

    func readSource(at observedAt: Date) -> SourceAdapterReadResult {
        let health = sourceHealth(for: readState, permissionState: permissionState)
        let evidence: [SourceEvidence]
        if case let .current(records) = readState, permissionState == .authorized {
            evidence = records
                .filter { $0.calendarIdentifier == calendar.id }
                .map { self.evidence(from: $0, observedAt: observedAt) }
                .sorted { $0.id.rawValue.uuidString < $1.id.rawValue.uuidString }
        } else {
            evidence = []
        }

        let snapshot = SourceSnapshot(
            id: StableSourceIdentifier.uuid(seed: "snapshot|\(configuredScope.id.rawValue)|\(observedAt.timeIntervalSince1970)|\(health.refreshState.rawValue)|\(health.issueReason?.rawValue ?? "none")"),
            adapterKind: .calendar,
            configuredScope: configuredScope,
            permissionState: permissionState,
            refreshState: health.refreshState,
            completeness: health.completeness,
            observedAt: observedAt,
            lastSuccessfulObservationAt: health.isCurrent ? observedAt : lastSuccessfulObservationAt,
            retainedEvidencePolicy: health.retainedEvidencePolicy,
            issueReason: health.issueReason,
            recoveryRoute: health.recoveryRoute(for: configuredScope),
            sourceVersion: "calendar-source-adapter-v1",
            evidenceIDs: evidence.map(\.id)
        )
        return SourceAdapterReadResult(snapshot: snapshot, evidence: evidence)
    }

    private func evidence(from event: CalendarEventSnapshot, observedAt: Date) -> SourceEvidence {
        let occurrenceIdentity = event.canonicalOccurrenceKey
        let sourceVersion = "calendar-event-v1:\(StableSourceIdentifier.fingerprint(seed: [event.calendarIdentifier, event.calendarItemIdentifier, String(event.start.timeIntervalSince1970), String(event.end.timeIntervalSince1970), event.title, event.location ?? "", String(event.isCanceled)].joined(separator: "|")))"
        let fields = calendarFields(for: event, observedAt: observedAt, sourceVersion: sourceVersion)
        return SourceEvidence(
            id: SourceEvidenceID(rawValue: StableSourceIdentifier.uuid(seed: "evidence|\(occurrenceIdentity)|\(sourceVersion)")),
            configuredSourceScopeID: configuredScope.id,
            exactSourceIdentity: configuredScope.exactSourceIdentity,
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: occurrenceIdentity),
            recordKind: .calendarEvent,
            fieldEvidence: fields,
            observedAt: observedAt,
            sourceVersion: sourceVersion
        )
    }

    private func calendarFields(for event: CalendarEventSnapshot, observedAt: Date, sourceVersion: String) -> [FieldEvidence] {
        var fields = [
            field(.title, .text(event.title.isEmpty ? "Untitled event" : event.title), visibility: .activeView, observedAt: observedAt, sourceVersion: sourceVersion),
            field(.start, .instant(event.start), visibility: .activeView, observedAt: observedAt, sourceVersion: sourceVersion),
            field(.end, .instant(event.end), visibility: .activeView, observedAt: observedAt, sourceVersion: sourceVersion),
            field(.status, .boolean(event.isCanceled), visibility: .sourceInspectionOnly, observedAt: observedAt, sourceVersion: sourceVersion)
        ]
        if let location = event.location?.trimmingCharacters(in: .whitespacesAndNewlines), !location.isEmpty {
            fields.append(field(.location, .text(location), visibility: .sourceInspectionOnly, observedAt: observedAt, sourceVersion: sourceVersion))
        }
        return fields
    }

    private func field(
        _ meaning: SourceFieldMeaning,
        _ value: SourceFieldValue,
        visibility: FieldVisibility,
        observedAt: Date,
        sourceVersion: String
    ) -> FieldEvidence {
        let reference = "calendar-field|\(configuredScope.id.rawValue)|\(meaning.rawValue)"
        return FieldEvidence(
            meaning: meaning,
            kind: .sourceField,
            opaqueFieldReference: reference,
            valueFingerprint: StableSourceIdentifier.fingerprint(seed: "\(reference)|\(String(describing: value))"),
            value: value,
            visibility: visibility,
            observedAt: observedAt,
            sourceVersion: sourceVersion
        )
    }
}

private struct CalendarSourceHealth {
    let refreshState: SourceRefreshState
    let completeness: SourceCompleteness
    let issueReason: SourceIssueReason?
    let retainedEvidencePolicy: RetainedEvidencePolicy
    let recoveryKind: SourceRecoveryRouteKind

    var isCurrent: Bool {
        refreshState == .current && completeness == .complete && issueReason == nil
    }

    func recoveryRoute(for scope: ConfiguredSourceScope) -> SourceRecoveryRoute {
        guard recoveryKind != .none else { return .none }
        return .action(kind: recoveryKind, opaqueRouteID: "trusted-day-source:\(scope.id.rawValue):\(recoveryKind.rawValue)")
    }
}

private func sourceHealth(
    for readState: CalendarSourceReadState,
    permissionState: SourcePermissionState
) -> CalendarSourceHealth {
    switch permissionState {
    case .denied, .restricted:
        return .init(refreshState: .failed, completeness: .unavailable, issueReason: .permissionDenied, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .openSettings)
    case .revoked:
        return .init(refreshState: .failed, completeness: .unavailable, issueReason: .permissionRevoked, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .openSettings)
    case .notRequested:
        return .init(refreshState: .unsupported, completeness: .unavailable, issueReason: .unsupported, retainedEvidencePolicy: .doNotDisplay, recoveryKind: .openSettings)
    case .unavailable:
        return .init(refreshState: .failed, completeness: .unavailable, issueReason: .unavailable, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .retryRefresh)
    case .authorized:
        break
    }

    return switch readState {
    case .current:
        .init(refreshState: .current, completeness: .complete, issueReason: nil, retainedEvidencePolicy: .doNotDisplay, recoveryKind: .none)
    case .refreshing:
        .init(refreshState: .refreshing, completeness: .partial, issueReason: nil, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .viewSource)
    case .stale:
        .init(refreshState: .stale, completeness: .partial, issueReason: .stale, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .retryRefresh)
    case .failed:
        .init(refreshState: .failed, completeness: .unavailable, issueReason: .refreshFailed, retainedEvidencePolicy: .labeledLastKnown, recoveryKind: .retryRefresh)
    case .removed:
        .init(refreshState: .removed, completeness: .unavailable, issueReason: .removed, retainedEvidencePolicy: .doNotDisplay, recoveryKind: .reconfigureSource)
    case .unsupported:
        .init(refreshState: .unsupported, completeness: .unavailable, issueReason: .unsupported, retainedEvidencePolicy: .doNotDisplay, recoveryKind: .reconfigureSource)
    }
}

private enum StableSourceIdentifier {
    static func uuid(seed: String) -> UUID {
        let first = fnv1a64(seed)
        let second = fnv1a64("trusted-day|\(seed)")
        let value = String(format: "%016llx%016llx", first, second)
        let uuidString = "\(value.prefix(8))-\(value.dropFirst(8).prefix(4))-\(value.dropFirst(12).prefix(4))-\(value.dropFirst(16).prefix(4))-\(value.dropFirst(20))"
        // The format is assembled from exactly 32 hexadecimal characters above.
        return UUID(uuidString: uuidString)!
    }

    static func fingerprint(seed: String) -> String {
        String(format: "%016llx", fnv1a64(seed))
    }

    private static func fnv1a64(_ seed: String) -> UInt64 {
        seed.utf8.reduce(UInt64(1_469_598_103_934_665_603)) { hash, byte in
            (hash ^ UInt64(byte)) &* 1_099_511_628_211
        }
    }
}
