import Foundation

/// Exact identity and revision supplied by the authoritative local projection.
/// A review can never resolve a target from its visible title.
struct IntelligenceReviewTarget: Hashable, Equatable {
    let identity: AssistantExactTargetIdentity
    let version: String

    init(identity: AssistantExactTargetIdentity, version: String) {
        self.identity = identity
        self.version = version
    }
}

extension IntelligenceReviewTarget {
    var auditKind: String {
        switch identity {
        case .intakeEnvelope: "intakeEnvelope"
        case .uncommittedDraft: "uncommittedDraft"
        case .importedActivity: "importedActivity"
        case .minderActivity: "minderActivity"
        case .tripSegment: "tripSegment"
        }
    }

    var auditOpaqueID: String {
        switch identity {
        case let .intakeEnvelope(id), let .uncommittedDraft(id), let .minderActivity(id), let .tripSegment(id):
            id.uuidString
        case let .importedActivity(identity):
            identity.occurrenceKey
        }
    }
}
