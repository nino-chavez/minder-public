import Foundation

/// Read-only lifecycle facts for one exact provider occurrence. This is not a
/// calendar record and cannot express a provider write.
struct CommitmentLifecycleSnapshot: Codable, Equatable, Sendable {
    let identity: CommitmentLifecycleIdentity
    let titleFingerprint: String
    let providerState: CommitmentLifecycleProviderState
    let recurrence: CommitmentLifecycleRecurrence
    let time: CommitmentLifecycleTime
    let participantRole: CommitmentLifecycleParticipantRole
    let rsvp: CommitmentLifecycleRSVP
    let rsvpObservedAt: Date?
    let proposedNewTime: CommitmentLifecycleTime?
    let proposedNewTimeObservedAt: Date?
    let availability: CommitmentLifecycleAvailability
    let locationReference: String?
    let conferenceReference: CommitmentLifecycleMaterialReference?
    let notesReference: CommitmentLifecycleMaterialReference?
    let attachmentReferences: [CommitmentLifecycleMaterialReference]
    let sourceLinks: [CommitmentLifecycleSourceLink]
    let observedAt: Date

    init(
        identity: CommitmentLifecycleIdentity,
        titleFingerprint: String,
        providerState: CommitmentLifecycleProviderState,
        recurrence: CommitmentLifecycleRecurrence,
        time: CommitmentLifecycleTime,
        participantRole: CommitmentLifecycleParticipantRole,
        rsvp: CommitmentLifecycleRSVP,
        rsvpObservedAt: Date?,
        proposedNewTime: CommitmentLifecycleTime?,
        proposedNewTimeObservedAt: Date?,
        availability: CommitmentLifecycleAvailability,
        locationReference: String?,
        conferenceReference: CommitmentLifecycleMaterialReference?,
        notesReference: CommitmentLifecycleMaterialReference?,
        attachmentReferences: [CommitmentLifecycleMaterialReference],
        sourceLinks: [CommitmentLifecycleSourceLink],
        observedAt: Date
    ) {
        self.identity = identity
        self.titleFingerprint = titleFingerprint
        self.providerState = providerState
        self.recurrence = recurrence
        self.time = time
        self.participantRole = participantRole
        self.rsvp = rsvp
        self.rsvpObservedAt = rsvpObservedAt
        self.proposedNewTime = proposedNewTime
        self.proposedNewTimeObservedAt = proposedNewTimeObservedAt
        self.availability = availability
        self.locationReference = locationReference
        self.conferenceReference = conferenceReference
        self.notesReference = notesReference
        self.attachmentReferences = attachmentReferences
        self.sourceLinks = sourceLinks
        self.observedAt = observedAt
    }
}

enum CommitmentLifecycleMinderRelationship: String, Codable, CaseIterable, Equatable, Sendable {
    case none
    case reviewedRelated
    case reviewedSeparate
}

/// The only lifecycle result is a local presentation relationship. It is kept
/// separate from provider facts and cannot become a provider action.
struct CommitmentLifecycleMinderState: Codable, Equatable, Sendable {
    let relationship: CommitmentLifecycleMinderRelationship
    let reviewReceiptID: DecisionReceiptID?
}

enum CommitmentLifecycleProviderAction: Codable, Equatable, Sendable {
    /// An explicit handoff target only. It does not fetch, mutate, or dispatch.
    case sourceHandoff(opaqueReference: String)
}

enum CommitmentLifecycleProjection: Equatable, Sendable {
    case disabled
    case ready(snapshot: CommitmentLifecycleSnapshot, minderState: CommitmentLifecycleMinderState)
}
