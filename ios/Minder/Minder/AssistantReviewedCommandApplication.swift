import Foundation
import SwiftData

/// Private idempotency link. It contains no reviewed content or source material.
@Model
final class AssistantReviewedCommandApplication {
    @Attribute(.unique) var requestID: UUID
    var proposalID: UUID
    var minderActivityID: UUID

    init(requestID: UUID, proposalID: UUID, minderActivityID: UUID) {
        self.requestID = requestID
        self.proposalID = proposalID
        self.minderActivityID = minderActivityID
    }
}

/// The persisted, exact capability to undo one Assistant-created Minder activity.
/// It deliberately contains only local IDs: it cannot name or mutate a Calendar,
/// provider, or Trip record.
struct AssistantReviewedCommandUndoReceipt: Equatable, Identifiable {
    let requestID: UUID
    let proposalID: UUID
    let minderActivityID: UUID

    var id: UUID { minderActivityID }
}

@MainActor
enum AssistantReviewedCommandApplicationStore {
    struct SavedApplication {
        let activity: MinderActivity
        let audit: AssistantReviewAuditRecord
    }

    static func apply(
        _ command: AssistantReviewedCommand,
        in context: ModelContext,
        now: Date = .now
    ) throws -> MinderActivity {
        try applyAndRecord(command, in: context, now: now).activity
    }

    static func undo(
        requestID: UUID,
        proposalID: UUID,
        in context: ModelContext,
        persist: @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) throws {
        let applications = try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>())
        let audits = try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>())
        let activities = try context.fetch(FetchDescriptor<MinderActivity>())
        let matchingApplications = applications.filter { $0.requestID == requestID }
        let matchingAudits = audits.filter { $0.requestID == requestID }
        guard matchingApplications.count <= 1, matchingAudits.count <= 1 else { throw AssistantReviewedCommandApplicationError.requestIdentityCollision }
        guard let application = matchingApplications.first, application.proposalID == proposalID else { throw AssistantReviewedCommandApplicationError.requestIdentityCollision }
        guard matchingAudits.first.map({ $0.proposalID == proposalID }) ?? true else { throw AssistantReviewedCommandApplicationError.requestIdentityCollision }
        do {
            if let activity = activities.first(where: { $0.id == application.minderActivityID }) { context.delete(activity) }
            context.delete(application)
            if let audit = matchingAudits.first { context.delete(audit) }
            try persist(context)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Creates the reviewed activity, its idempotency marker, and minimized
    /// audit record as one local SwiftData save. If that save fails, the
    /// context rolls back all three pending objects before the caller can retry.
    static func applyAndRecord(
        _ command: AssistantReviewedCommand,
        in context: ModelContext,
        now: Date = .now,
        makeAudit: @MainActor (AssistantReviewedCommand, Date) throws -> AssistantReviewAuditRecord = { command, savedAt in
            AssistantReviewAuditStore.makeSavedRecord(command, savedAt: savedAt)
        },
        persist: @MainActor (ModelContext) throws -> Void = { try $0.save() }
    ) throws -> SavedApplication {
        do {
            // Fetch and identity validation happen before this store inserts or
            // updates anything. Once mutation begins, the single catch below
            // restores the context on every error path, not only save failures.
            let applications = try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>())
            let audits = try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>())
            let activities = try context.fetch(FetchDescriptor<MinderActivity>())
            let existingApplication = applications.first { $0.requestID == command.requestID }
            let existingAudit = audits.first { $0.requestID == command.requestID }

            if let existingApplication, existingApplication.proposalID != command.proposalID {
                throw AssistantReviewedCommandApplicationError.requestIdentityCollision
            }
            if let existingAudit, existingAudit.proposalID != command.proposalID {
                throw AssistantReviewedCommandApplicationError.requestIdentityCollision
            }

            let activityID = existingApplication?.minderActivityID ?? UUID()
            let activity: MinderActivity
            var hasPendingChanges = false
            if let existing = activities.first(where: { $0.id == activityID }) {
                activity = existing
            } else {
                activity = try MinderActivityStore.apply(
                    command.activityDraft(),
                    to: nil,
                    in: context,
                    newActivityID: activityID,
                    now: now,
                    saving: false
                )
                hasPendingChanges = true
            }

            if existingApplication == nil {
                context.insert(
                    AssistantReviewedCommandApplication(
                        requestID: command.requestID,
                        proposalID: command.proposalID,
                        minderActivityID: activity.id
                    )
                )
                hasPendingChanges = true
            }

            let audit: AssistantReviewAuditRecord
            if let existingAudit {
                audit = existingAudit
            } else {
                audit = try makeAudit(command, now)
                context.insert(audit)
                hasPendingChanges = true
            }

            guard hasPendingChanges else { return .init(activity: activity, audit: audit) }
            try persist(context)
            return .init(activity: activity, audit: audit)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Derives the exact persisted Undo capability for a Minder-owned activity.
    /// A damaged or ambiguous lineage is not offered as an action; the mutating
    /// `undo` method repeats these checks immediately before it changes anything.
    static func undoReceipt(
        for minderActivityID: UUID,
        applications: [AssistantReviewedCommandApplication],
        audits: [AssistantReviewAuditRecord]
    ) -> AssistantReviewedCommandUndoReceipt? {
        let candidates = applications.filter { $0.minderActivityID == minderActivityID }
        guard candidates.count == 1, let application = candidates.first else { return nil }
        let matchingApplications = applications.filter { $0.requestID == application.requestID }
        let matchingAudits = audits.filter { $0.requestID == application.requestID }
        guard matchingApplications.count == 1,
              matchingApplications.first?.proposalID == application.proposalID,
              matchingAudits.count == 1,
              matchingAudits.first?.proposalID == application.proposalID else {
            return nil
        }
        return AssistantReviewedCommandUndoReceipt(
            requestID: application.requestID,
            proposalID: application.proposalID,
            minderActivityID: application.minderActivityID
        )
    }
}

enum AssistantReviewedCommandApplicationError: Error, Equatable {
    case requestIdentityCollision
}
