import Foundation
import SwiftData

enum AssistantReviewOutcome: String, Codable, Equatable {
    case saved
    case declined
    case cancelled
}

/// The only serializable view of an audit record, deliberately excluding reviewed content.
struct AssistantReviewAuditEncoding: Codable, Equatable {
    let contractVersion: String
    let requestID: UUID?
    let proposalID: UUID?
    let targetKind: String
    let targetOpaqueID: String
    let task: String?
    let includedFieldNames: [String]
    let appliedFieldNames: [String]
    let consentDecision: String
    let reviewOutcome: String
    let decidedAt: Date
    let savedAt: Date?
}

/// Local explanation metadata. It intentionally has no content, provider, or source fields.
@Model
final class AssistantReviewAuditRecord {
    var id: UUID
    var contractVersion: String
    var requestID: UUID?
    var proposalID: UUID?
    var targetKindRaw: String
    var targetOpaqueID: String
    var taskRaw: String?
    var includedFieldNames: [String]
    var appliedFieldNames: [String]
    var consentDecisionRaw: String
    var reviewOutcomeRaw: String
    var decidedAt: Date
    var savedAt: Date?

    init(
        id: UUID = UUID(),
        contractVersion: String,
        requestID: UUID? = nil,
        proposalID: UUID? = nil,
        target: AssistantExactTargetIdentity,
        task: AssistantBoundedTask? = nil,
        includedFieldNames: [AssistantProposalFieldName] = [],
        appliedFieldNames: [AssistantProposalFieldName] = [],
        consentDecision: AssistantConsentDecision,
        reviewOutcome: AssistantReviewOutcome,
        decidedAt: Date,
        savedAt: Date? = nil
    ) {
        self.id = id
        self.contractVersion = contractVersion
        self.requestID = requestID
        self.proposalID = proposalID
        targetKindRaw = target.auditKind
        targetOpaqueID = target.auditOpaqueID
        taskRaw = task?.rawValue
        self.includedFieldNames = includedFieldNames.map(\.rawValue).sorted()
        self.appliedFieldNames = appliedFieldNames.map(\.rawValue).sorted()
        consentDecisionRaw = consentDecision.rawValue
        reviewOutcomeRaw = reviewOutcome.rawValue
        self.decidedAt = decidedAt
        self.savedAt = savedAt
    }

    var privacySafeEncoding: AssistantReviewAuditEncoding {
        AssistantReviewAuditEncoding(
            contractVersion: contractVersion,
            requestID: requestID,
            proposalID: proposalID,
            targetKind: targetKindRaw,
            targetOpaqueID: targetOpaqueID,
            task: taskRaw,
            includedFieldNames: includedFieldNames,
            appliedFieldNames: appliedFieldNames,
            consentDecision: consentDecisionRaw,
            reviewOutcome: reviewOutcomeRaw,
            decidedAt: decidedAt,
            savedAt: savedAt
        )
    }
}

@MainActor
enum AssistantReviewAuditStore {
    static func makeSavedRecord(
        _ command: AssistantReviewedCommand,
        savedAt: Date
    ) -> AssistantReviewAuditRecord {
        AssistantReviewAuditRecord(
            contractVersion: command.contractVersion,
            requestID: command.requestID,
            proposalID: command.proposalID,
            target: command.target,
            task: command.task,
            includedFieldNames: command.includedFieldNames,
            appliedFieldNames: command.appliedFieldNames,
            consentDecision: .consented,
            reviewOutcome: .saved,
            decidedAt: command.reviewedAt,
            savedAt: savedAt
        )
    }

    static func recordSaved(
        _ command: AssistantReviewedCommand,
        in context: ModelContext,
        savedAt: Date = .now
    ) throws -> AssistantReviewAuditRecord {
        try AssistantReviewedCommandApplicationStore.applyAndRecord(
            command,
            in: context,
            now: savedAt
        ).audit
    }

    static func recordMinimalDecision(
        _ decision: AssistantConsentDecision,
        preview: AssistantLocalRequestPreview,
        in context: ModelContext,
        decidedAt: Date = .now
    ) throws {
        guard decision == .declined || decision == .cancelled else { return }
        context.insert(
            AssistantReviewAuditRecord(
                contractVersion: preview.contractVersion,
                target: preview.target,
                consentDecision: decision,
                reviewOutcome: decision == .declined ? .declined : .cancelled,
                decidedAt: decidedAt
            )
        )
        try context.save()
    }
}

private extension AssistantExactTargetIdentity {
    var auditKind: String {
        switch self {
        case .intakeEnvelope: "intakeEnvelope"
        case .uncommittedDraft: "uncommittedDraft"
        case .importedActivity: "importedActivity"
        case .minderActivity: "minderActivity"
        case .tripSegment: "tripSegment"
        }
    }

    var auditOpaqueID: String {
        switch self {
        case let .intakeEnvelope(id), let .uncommittedDraft(id), let .minderActivity(id), let .tripSegment(id):
            id.uuidString
        case let .importedActivity(identity):
            [identity.calendarIdentifier, identity.sourceEventIdentifier, String(identity.occurrenceStart.timeIntervalSinceReferenceDate)].joined(separator: "|")
        }
    }
}
