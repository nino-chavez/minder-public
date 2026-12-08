import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct AssistantReviewedCommandTests {
    @Test func reviewedCommandDoesNotMutateBeforeExplicitApplication() throws {
        let context = try testContext()
        let command = try command()

        #expect(command.values[.title] == .text("Corrected school pickup"))
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).isEmpty)
    }

    @Test func correctedAndRemovedValuesCreateOneReviewedLocalActivity() throws {
        let context = try testContext()
        let command = try command(title: "Corrected school pickup", location: "", notes: "")

        let activity = try AssistantReviewedCommandApplicationStore.apply(command, in: context)
        try AssistantReviewAuditStore.recordSaved(command, in: context)
        let audit = try #require(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).first)

        #expect(activity.title == "Corrected school pickup")
        #expect(activity.locationName.isEmpty)
        #expect(activity.notes.isEmpty)
        #expect(activity.scheduleKind == .unscheduled)
        #expect(audit.includedFieldNames == ["location", "notes", "start", "title"])
        #expect(audit.appliedFieldNames == ["title"])
    }

    @Test func invalidTargetUnsupportedTypeAndMissingTitleFailClosed() throws {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.initialPreview
        let receipt = fixture.makeConsentedReceipt(for: preview)
        let presentation = AssistantProposalReviewPresentation(preview: preview, receipt: receipt, proposal: fixture.proposal)

        var missingTitle = presentation.initialFields.filter { $0.name != .start }
        let titleIndex = try #require(missingTitle.firstIndex { $0.name == .title })
        missingTitle[titleIndex].value = "   "
        #expect(throws: AssistantReviewedCommandError.missingTitle) {
            try AssistantReviewedCommand(preview: preview, receipt: receipt, proposal: fixture.proposal, editedFields: missingTitle)
        }

        #expect(throws: AssistantReviewedCommandError.unsupportedEditableType(.start)) {
            try AssistantReviewedCommand(preview: preview, receipt: receipt, proposal: fixture.proposal, editedFields: presentation.initialFields)
        }

        let importedPreview = AssistantLocalRequestPreview(
            requestID: UUID(),
            target: .importedActivity(.init(calendarIdentifier: "calendar", sourceEventIdentifier: "event", occurrenceStart: .now)),
            task: .extractTimeAndLocation,
            includedFieldNames: [.title],
            contentFingerprint: .init(value: "opaque"),
            includedContentLength: 1
        )
        let importedReceipt = AssistantLocalConsentReceipt(receiptID: UUID(), preview: importedPreview, decision: .consented, decidedAt: .now)
        let importedProposal = AssistantFixtureProposal(
            proposalID: UUID(),
            contractVersion: importedPreview.contractVersion,
            requestID: importedPreview.requestID,
            target: importedPreview.target,
            task: importedPreview.task,
            fields: [.init(name: .title, candidateValue: .text("Imported title"), evidence: [.localField(.title)], uncertainty: .known, reason: "A local title was found.")],
            overallState: .readyForReview,
            provenance: .localDeterministic(inputFingerprint: importedPreview.contentFingerprint)
        )
        let command = try AssistantReviewedCommand(
            preview: importedPreview,
            receipt: importedReceipt,
            proposal: importedProposal,
            editedFields: [.init(name: .title, value: "Imported title", evidenceSummary: "Selected title")]
        )
        #expect(command.target == importedPreview.target)
    }

    /// ADR-0008: Save from an imported Calendar event is allowed. It creates one
    /// separate Minder activity and never writes the imported occurrence itself,
    /// so no overlay (Minder details) is attached to the source event.
    @Test func savingFromAnImportedEventCreatesASeparateActivityAndLeavesTheSourceUntouched() throws {
        let schema = Schema([
            MinderActivity.self,
            MinderOverlay.self,
            AssistantReviewedCommandApplication.self,
            AssistantReviewAuditRecord.self,
        ])
        let context = ModelContext(try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        ))
        let source = ActivityIdentity(calendarIdentifier: "calendar", sourceEventIdentifier: "event", occurrenceStart: .now)
        let preview = AssistantLocalRequestPreview(
            requestID: UUID(),
            target: .importedActivity(source),
            task: .extractTimeAndLocation,
            includedFieldNames: [.title],
            contentFingerprint: .init(value: "opaque"),
            includedContentLength: 1
        )
        let receipt = AssistantLocalConsentReceipt(receiptID: UUID(), preview: preview, decision: .consented, decidedAt: .now)
        let proposal = AssistantFixtureProposal(
            proposalID: UUID(),
            contractVersion: preview.contractVersion,
            requestID: preview.requestID,
            target: preview.target,
            task: preview.task,
            fields: [.init(name: .title, candidateValue: .text("Imported title"), evidence: [.localField(.title)], uncertainty: .known, reason: "A local title was found.")],
            overallState: .readyForReview,
            provenance: .localDeterministic(inputFingerprint: preview.contentFingerprint)
        )
        let command = try AssistantReviewedCommand(
            preview: preview,
            receipt: receipt,
            proposal: proposal,
            editedFields: [.init(name: .title, value: "Prep for imported event", evidenceSummary: "Selected title")]
        )

        let saved = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)

        try assertExactlyOneReviewedSaveRecord(in: context)
        let activity = try #require(try context.fetch(FetchDescriptor<MinderActivity>()).first)
        #expect(activity.title == "Prep for imported event")
        #expect(try context.fetch(FetchDescriptor<MinderOverlay>()).isEmpty, "The imported occurrence gets no Minder details from this save.")
        #expect(saved.audit.privacySafeEncoding.targetKind == "importedActivity")
    }

    @Test func repeatedSaveUsesRequestAndProposalIdentityExactlyOnce() throws {
        let context = try testContext()
        let command = try command()

        let first = try AssistantReviewedCommandApplicationStore.apply(command, in: context)
        try AssistantReviewAuditStore.recordSaved(command, in: context)
        let second = try AssistantReviewedCommandApplicationStore.apply(command, in: context)
        try AssistantReviewAuditStore.recordSaved(command, in: context)

        #expect(first.id == second.id)
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).count == 1)
    }

    @Test func failedFinalSaveRollsBackEveryReviewedSaveRecordAndAllowsRetry() throws {
        let context = try testContext()
        let command = try command()

        #expect(throws: InjectedPersistenceFailure.self) {
            try AssistantReviewedCommandApplicationStore.applyAndRecord(
                command,
                in: context,
                persist: { _ in throw InjectedPersistenceFailure.failed }
            )
        }
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).isEmpty)

        let retry = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        #expect(retry.activity.title == "Corrected school pickup")
        #expect(retry.audit.requestID == command.requestID)
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).count == 1)
    }

    @Test func auditPreparationFailureRollsBackActivityAndApplicationBeforeAnySave() throws {
        let context = try testContext()
        let command = try command()

        #expect(throws: InjectedPersistenceFailure.self) {
            try AssistantReviewedCommandApplicationStore.applyAndRecord(
                command,
                in: context,
                makeAudit: { _, _ in throw InjectedPersistenceFailure.failed }
            )
        }
        try assertNoReviewedSaveRecords(in: context)

        _ = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        try assertExactlyOneReviewedSaveRecord(in: context)
    }

    @Test func persistenceFailureAfterAuditInsertionRollsBackEveryRecordBeforeRetry() throws {
        let context = try testContext()
        let command = try command()

        #expect(throws: InjectedPersistenceFailure.self) {
            try AssistantReviewedCommandApplicationStore.applyAndRecord(
                command,
                in: context,
                persist: { _ in throw InjectedPersistenceFailure.failed }
            )
        }
        try assertNoReviewedSaveRecords(in: context)

        _ = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        try assertExactlyOneReviewedSaveRecord(in: context)
    }

    @Test func retainedRequestIdentityRestoresOnlyItsOriginalActivityAfterLocalReset() throws {
        let context = try testContext()
        let command = try command()
        let original = try AssistantReviewedCommandApplicationStore.apply(command, in: context)
        context.delete(original)
        try context.save()

        let restored = try AssistantReviewedCommandApplicationStore.apply(command, in: context)

        #expect(restored.id == original.id)
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).count == 1)
    }

    @Test func savedAuditStoresOnlyTheAllowedReviewMetadata() throws {
        let context = try testContext()
        let command = try command()
        _ = try AssistantReviewedCommandApplicationStore.apply(command, in: context)
        try AssistantReviewAuditStore.recordSaved(command, in: context)
        let audit = try #require(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).first)

        #expect(audit.contractVersion == AssistantProposalContract.version)
        #expect(audit.requestID == command.requestID)
        #expect(audit.proposalID == command.proposalID)
        #expect(audit.targetKindRaw == "uncommittedDraft")
        #expect(audit.targetOpaqueID == "D6A7D5E7-6D52-4C54-A9D1-139455C6C4A9")
        #expect(audit.taskRaw == AssistantBoundedTask.extractTimeAndLocation.rawValue)
        #expect(audit.consentDecisionRaw == AssistantConsentDecision.consented.rawValue)
        #expect(audit.reviewOutcomeRaw == AssistantReviewOutcome.saved.rawValue)
        #expect(audit.savedAt != nil)
        let encoded = String(decoding: try JSONEncoder().encode(audit.privacySafeEncoding), as: UTF8.self)
        #expect(!encoded.contains("Corrected school pickup"))
        #expect(!encoded.contains("Corrected north entrance"))
        #expect(!encoded.contains("Bring corrected folder"))
        #expect(!encoded.contains("synthetic-local-fixture-fingerprint"))
    }

    @Test func declineAndCancelRetainOnlyMinimalDecisionEvidence() throws {
        let context = try testContext()
        let preview = AssistantProposalReviewFixture.synthetic.initialPreview

        try AssistantReviewAuditStore.recordMinimalDecision(.declined, preview: preview, in: context)
        try AssistantReviewAuditStore.recordMinimalDecision(.cancelled, preview: preview, in: context)
        let records = try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>())

        #expect(records.map(\.consentDecisionRaw).sorted() == ["cancelled", "declined"])
        for record in records {
            #expect(record.requestID == nil)
            #expect(record.proposalID == nil)
            #expect(record.taskRaw == nil)
            #expect(record.includedFieldNames.isEmpty)
            #expect(record.appliedFieldNames.isEmpty)
            #expect(record.savedAt == nil)
        }
    }

    @Test func activityAndAuditReopenFromFileBackedStore() throws {
        let directory = URL.temporaryDirectory.appending(path: "AssistantReviewedCommand-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "Minder.store")
        let command = try command()

        do {
            let container = try persistentContainer(at: storeURL)
            _ = try AssistantReviewedCommandApplicationStore.apply(command, in: container.mainContext)
            try AssistantReviewAuditStore.recordSaved(command, in: container.mainContext)
        }

        let reopened = try persistentContainer(at: storeURL)
        let activity = try #require(try reopened.mainContext.fetch(FetchDescriptor<MinderActivity>()).first)
        let audit = try #require(try reopened.mainContext.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).first)
        #expect(activity.title == "Corrected school pickup")
        #expect(audit.requestID == command.requestID)
        #expect(audit.proposalID == command.proposalID)
    }

    @Test func durableUndoReceiptReopensAndRemovesOnlyItsExactLocalLineage() throws {
        let directory = URL.temporaryDirectory.appending(path: "AssistantReviewedCommandUndo-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "Minder.store")
        let command = try command()
        let createdActivityID: UUID

        do {
            let container = try persistentContainer(at: storeURL)
            createdActivityID = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: container.mainContext).activity.id
        }

        let reopened = try persistentContainer(at: storeURL)
        let receipt = try #require(AssistantReviewedCommandApplicationStore.undoReceipt(
            for: createdActivityID,
            applications: try reopened.mainContext.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()),
            audits: try reopened.mainContext.fetch(FetchDescriptor<AssistantReviewAuditRecord>())
        ))
        #expect(receipt.requestID == command.requestID)
        #expect(receipt.proposalID == command.proposalID)
        #expect(receipt.minderActivityID == createdActivityID)

        try AssistantReviewedCommandApplicationStore.undo(
            requestID: receipt.requestID,
            proposalID: receipt.proposalID,
            in: reopened.mainContext
        )
        try assertNoReviewedSaveRecords(in: reopened.mainContext)
    }

    @Test func undoRejectsAmbiguousRequestOrProposalLineageBeforeMutation() throws {
        let context = try testContext()
        let command = try command()
        let saved = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        context.insert(AssistantReviewedCommandApplication(
            requestID: command.requestID,
            proposalID: UUID(),
            minderActivityID: UUID()
        ))

        #expect(throws: AssistantReviewedCommandApplicationError.requestIdentityCollision) {
            try AssistantReviewedCommandApplicationStore.undo(
                requestID: command.requestID,
                proposalID: command.proposalID,
                in: context
            )
        }
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).contains { $0.id == saved.activity.id })
    }

    @Test func undoCleansAValidMissingActivityPartialLineage() throws {
        let context = try testContext()
        let command = try command()
        let saved = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        context.delete(saved.activity)
        try context.save()

        try AssistantReviewedCommandApplicationStore.undo(
            requestID: command.requestID,
            proposalID: command.proposalID,
            in: context
        )
        try assertNoReviewedSaveRecords(in: context)
    }

    @Test func undoSaveFailureRollsBackTheExactPersistedLineage() throws {
        let context = try testContext()
        let command = try command()
        let saved = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)

        #expect(throws: InjectedPersistenceFailure.self) {
            try AssistantReviewedCommandApplicationStore.undo(
                requestID: command.requestID,
                proposalID: command.proposalID,
                in: context,
                persist: { _ in throw InjectedPersistenceFailure.failed }
            )
        }
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).contains { $0.id == saved.activity.id })
        try assertExactlyOneReviewedSaveRecord(in: context)
    }

    @Test func staleReviewGatePreventsBothSaveAndUndoStoreMutation() throws {
        let context = try testContext()
        let command = try command()
        var saveMutationCalled = false

        #expect(throws: Error.self) {
            try AssistantProposalReviewMutationGate.perform(revalidate: { "This Day view changed." }) {
                saveMutationCalled = true
                _ = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
            }
        }
        #expect(!saveMutationCalled)
        try assertNoReviewedSaveRecords(in: context)

        _ = try AssistantReviewedCommandApplicationStore.applyAndRecord(command, in: context)
        var undoMutationCalled = false
        #expect(throws: Error.self) {
            try AssistantProposalReviewMutationGate.perform(revalidate: { "This selected item changed." }) {
                undoMutationCalled = true
                try AssistantReviewedCommandApplicationStore.undo(
                    requestID: command.requestID,
                    proposalID: command.proposalID,
                    in: context
                )
            }
        }
        #expect(!undoMutationCalled)
        try assertExactlyOneReviewedSaveRecord(in: context)
    }

    private func command(
        title: String = "Corrected school pickup",
        location: String = "Corrected north entrance",
        notes: String = "Bring corrected folder"
    ) throws -> AssistantReviewedCommand {
        let fixture = AssistantProposalReviewFixture.synthetic
        let preview = fixture.initialPreview
        let receipt = fixture.makeConsentedReceipt(for: preview)
        let presentation = AssistantProposalReviewPresentation(preview: preview, receipt: receipt, proposal: fixture.proposal)
        var editableFields = presentation.initialFields.filter { field in
            field.name != .start
        }
        for index in editableFields.indices {
            switch editableFields[index].name {
            case .title: editableFields[index].value = title
            case .location: editableFields[index].value = location
            case .notes: editableFields[index].value = notes
            default: break
            }
        }
        return try AssistantReviewedCommand(
            preview: preview,
            receipt: receipt,
            proposal: fixture.proposal,
            editedFields: editableFields,
            reviewedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    private func testContext() throws -> ModelContext {
        ModelContext(try persistentContainer(inMemory: true))
    }

    private func persistentContainer(at url: URL? = nil, inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema([
            MinderActivity.self,
            AssistantReviewedCommandApplication.self,
            AssistantReviewAuditRecord.self,
        ])
        let configuration = if inMemory {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        } else {
            ModelConfiguration(schema: schema, url: try #require(url))
        }
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func assertNoReviewedSaveRecords(in context: ModelContext) throws {
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).isEmpty)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).isEmpty)
    }

    private func assertExactlyOneReviewedSaveRecord(in context: ModelContext) throws {
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).count == 1)
    }
}

private enum InjectedPersistenceFailure: Error {
    case failed
}
