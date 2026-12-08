import Foundation

enum CommitmentLifecycleValidationError: Error, Equatable, Sendable {
    case blankIdentity
    case invalidTime
    case invalidRecurrence
    case invalidParticipantState
    case invalidChronology
    case duplicateMaterialReference
    case invalidMaterialReference
    case sourceLinkMismatch
    case staleEvidence
    case unavailableEvidence
    case unsupportedEvidence
    case runtimeUnavailable
    case authorityMismatch
}

enum CommitmentLifecycleValidator {
    static func validate(
        _ snapshot: CommitmentLifecycleSnapshot,
        authority: CommitmentLifecycleExactOccurrenceAuthority,
        sourceSnapshot: SourceSnapshot,
        evidence: SourceEvidence
    ) throws {
        guard authority.identity == snapshot.identity,
              authority.sourceSnapshotID == sourceSnapshot.id else {
            throw CommitmentLifecycleValidationError.authorityMismatch
        }
        try validateIdentity(snapshot.identity)
        try validateTime(snapshot.time)
        if let proposed = snapshot.proposedNewTime { try validateTime(proposed) }
        try validateRecurrence(snapshot)
        try validateParticipantState(snapshot)
        try validateChronology(snapshot)
        try validateMaterials(snapshot)
        try validateSourceLinks(snapshot)
        try validateEvidence(snapshot, sourceSnapshot: sourceSnapshot, evidence: evidence)
    }

    private static func validateIdentity(_ identity: CommitmentLifecycleIdentity) throws {
        guard !identity.sourceID.rawValue.isEmpty,
              !identity.accountID.isEmpty,
              !identity.calendarID.isEmpty,
              !identity.recordID.isEmpty,
              !identity.occurrenceID.rawValue.isEmpty,
              !identity.sourceVersion.isEmpty else {
            throw CommitmentLifecycleValidationError.blankIdentity
        }
    }

    private static func validateTime(_ time: CommitmentLifecycleTime) throws {
        switch time {
        case let .allDay(localDate, timeZoneID):
            guard !localDate.isEmpty, !timeZoneID.isEmpty, TimeZone(identifier: timeZoneID) != nil else {
                throw CommitmentLifecycleValidationError.invalidTime
            }
        case let .timed(start, end, timeZoneID):
            guard start < end, !timeZoneID.isEmpty, TimeZone(identifier: timeZoneID) != nil else {
                throw CommitmentLifecycleValidationError.invalidTime
            }
        }
    }

    private static func validateRecurrence(_ snapshot: CommitmentLifecycleSnapshot) throws {
        switch snapshot.recurrence {
        case .single:
            guard snapshot.identity.seriesID == nil else { throw CommitmentLifecycleValidationError.invalidRecurrence }
        case let .seriesMember(seriesID, originalOccurrenceID), let .exception(seriesID, originalOccurrenceID):
            guard !seriesID.isEmpty,
                  !originalOccurrenceID.rawValue.isEmpty,
                  snapshot.identity.seriesID == seriesID else {
                throw CommitmentLifecycleValidationError.invalidRecurrence
            }
        }
    }

    private static func validateParticipantState(_ snapshot: CommitmentLifecycleSnapshot) throws {
        guard !(snapshot.participantRole == .organizer && snapshot.rsvp != .notApplicable) else {
            throw CommitmentLifecycleValidationError.invalidParticipantState
        }
        guard !(snapshot.participantRole == .unknown && snapshot.rsvp != .notApplicable) else {
            throw CommitmentLifecycleValidationError.invalidParticipantState
        }
    }

    private static func validateChronology(_ snapshot: CommitmentLifecycleSnapshot) throws {
        guard snapshot.observedAt >= snapshot.rsvpObservedAt ?? .distantPast,
              snapshot.observedAt >= snapshot.proposedNewTimeObservedAt ?? .distantPast else {
            throw CommitmentLifecycleValidationError.invalidChronology
        }
        if snapshot.proposedNewTime != nil {
            guard snapshot.participantRole == .invitee,
                  snapshot.proposedNewTimeObservedAt != nil,
                  snapshot.rsvpObservedAt != nil,
                  snapshot.rsvpObservedAt! <= snapshot.proposedNewTimeObservedAt! else {
                throw CommitmentLifecycleValidationError.invalidChronology
            }
        } else if snapshot.proposedNewTimeObservedAt != nil {
            throw CommitmentLifecycleValidationError.invalidChronology
        }
    }

    private static func validateMaterials(_ snapshot: CommitmentLifecycleSnapshot) throws {
        let materials = [snapshot.conferenceReference, snapshot.notesReference].compactMap { $0 } + snapshot.attachmentReferences
        let references = materials.map(\.opaqueReference)
        guard Set(references).count == references.count else { throw CommitmentLifecycleValidationError.duplicateMaterialReference }
        guard materials.allSatisfy({ !$0.opaqueReference.isEmpty && !$0.metadataType.isEmpty && !$0.sourceVersion.isEmpty }) else {
            throw CommitmentLifecycleValidationError.invalidMaterialReference
        }
        guard materials.allSatisfy({ $0.binding == snapshot.identity && $0.sourceVersion == snapshot.identity.sourceVersion }) else {
            throw CommitmentLifecycleValidationError.invalidMaterialReference
        }
    }

    private static func validateSourceLinks(_ snapshot: CommitmentLifecycleSnapshot) throws {
        guard !snapshot.sourceLinks.isEmpty,
              snapshot.sourceLinks.allSatisfy({ $0.binding == snapshot.identity && !$0.opaqueReference.isEmpty }) else {
            throw CommitmentLifecycleValidationError.sourceLinkMismatch
        }
    }

    private static func validateEvidence(
        _ snapshot: CommitmentLifecycleSnapshot,
        sourceSnapshot: SourceSnapshot,
        evidence: SourceEvidence
    ) throws {
        guard sourceSnapshot.permissionState == .authorized,
              sourceSnapshot.refreshState == .current,
              sourceSnapshot.completeness == .complete,
              sourceSnapshot.issueReason == nil,
              sourceSnapshot.evidenceIDs.contains(evidence.id) else {
            throw CommitmentLifecycleValidationError.unavailableEvidence
        }
        guard sourceSnapshot.adapterKind == .calendar,
              sourceSnapshot.configuredScope.exactSourceIdentity == snapshot.identity.sourceID,
              sourceSnapshot.sourceVersion == snapshot.identity.sourceVersion,
              evidence.id == snapshot.identity.evidenceID,
              evidence.exactSourceIdentity == snapshot.identity.sourceID,
              evidence.occurrenceIdentity == snapshot.identity.occurrenceID,
              evidence.recordKind == .calendarEvent,
              evidence.sourceVersion == snapshot.identity.sourceVersion,
              evidence.observedAt == snapshot.observedAt else {
            throw CommitmentLifecycleValidationError.unavailableEvidence
        }
        guard sourceSnapshot.observedAt == snapshot.observedAt,
              evidence.observedAt <= snapshot.observedAt else {
            throw CommitmentLifecycleValidationError.staleEvidence
        }
    }
}
