import Foundation
import Testing
@testable import Minder

@MainActor
struct ProviderActionContractTests {
    private let now = Date(timeIntervalSince1970: 1_800_100_000)
    private let commandID = UUID(uuidString: "AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")!

    @Test(arguments: ProviderLiveRecordKind.allCases)
    func liveFactsCoverEverySupportedTravelKind(_ kind: ProviderLiveRecordKind) throws {
        let fact = try liveFact(kind: kind)
        #expect(fact.isCurrent(at: now))
        #expect(fact.recordKind == kind)
    }

    @Test func futureAndMismatchedLiveEvidenceFailClosed() throws {
        let occurrence = try TravelItineraryOccurrence(sourceID: "source-a", sourceOccurrenceID: "occurrence-a", version: "v1")
        let evidence = try TravelItineraryEvidence(id: "evidence-a", sourceID: "source-a", observedAt: now)
        #expect(throws: ProviderActionContractError.malformedLiveFact) {
            try ProviderLiveFact(providerID: "travel-provider", recordKind: .flight, occurrence: occurrence, version: "v1", evidence: [evidence], evidenceSignature: "sig-a", observedAt: now.addingTimeInterval(1), freshThrough: now.addingTimeInterval(60), state: .current, now: now)
        }
        #expect(throws: ProviderActionContractError.malformedLiveFact) {
            try ProviderLiveFact(providerID: "travel-provider", recordKind: .flight, occurrence: occurrence, version: "v2", evidence: [evidence], evidenceSignature: "sig-a", observedAt: now, freshThrough: now.addingTimeInterval(60), state: .current, now: now)
        }
    }

    @Test func allCommandsRequireCurrentExactSourceEvidence() throws {
        let calendar = try target(.calendar)
        let stale = try sourceEvidence(for: calendar, state: .stale)
        #expect(throws: ProviderActionContractError.staleOrChangedSourceEvidence) {
            try command(operation: .edit, target: calendar, sourceEvidence: stale)
        }

        let changedTarget = try ReviewedActionTarget(sourceKind: .calendar, exactSourceID: "source-a", exactRecordID: "record-a", occurrenceID: "occurrence-a", sourceVersion: "v2", evidenceSignature: "sig-a")
        #expect(throws: ProviderActionContractError.staleOrChangedSourceEvidence) {
            try command(operation: .edit, target: changedTarget, sourceEvidence: try sourceEvidence(for: calendar))
        }

        let task = try target(.task)
        let taskCommand = try command(operation: .complete, target: task, sourceEvidence: try sourceEvidence(for: task))
        #expect(taskCommand.liveFact == nil)
        #expect(taskCommand.handoffCapability == nil)
    }

    @Test func operationCompatibilityPreventsBlanketWriteAuthority() throws {
        let calendar = try target(.calendar)
        #expect(throws: ProviderActionContractError.malformedAuthority) {
            try authority(target: calendar, operation: .pay)
        }
        let task = try target(.task)
        #expect(throws: ProviderActionContractError.malformedAuthority) {
            try authority(target: task, operation: .checkIn)
        }
        for operation in [ReviewedActionOperation.create, .edit, .reschedule, .cancel, .delete] {
            #expect(try command(operation: operation, target: calendar, sourceEvidence: try sourceEvidence(for: calendar)).operation == operation)
        }
    }

    @Test func providerCapabilityBindsProviderTargetOperationAndURL() throws {
        let provider = try target(.provider)
        let source = try sourceEvidence(for: provider)
        let checkInCapability = try capability(target: provider, operation: .checkIn)
        #expect(try command(operation: .checkIn, target: provider, sourceEvidence: source, liveFact: try liveFact(), capability: checkInCapability).operation == .checkIn)
        #expect(throws: ProviderActionContractError.missingOrChangedProviderCapability) {
            try command(operation: .pay, target: provider, sourceEvidence: source, liveFact: try liveFact(), capability: checkInCapability)
        }

        let otherProvider = try target(.provider, providerID: "other-provider")
        #expect(throws: ProviderActionContractError.missingOrChangedProviderCapability) {
            try command(operation: .checkIn, target: otherProvider, sourceEvidence: try sourceEvidence(for: otherProvider), liveFact: try liveFact(), capability: checkInCapability)
        }

        let beforeValidation = checkInCapability.validatedAt.addingTimeInterval(-1)
        #expect(!checkInCapability.isCurrent(at: beforeValidation))
        let changedURLCapability = try capability(target: provider, operation: .checkIn, url: "https://carrier.example/different")
        let original = try command(operation: .checkIn, target: provider, sourceEvidence: source, liveFact: try liveFact(), capability: checkInCapability)
        let changed = try command(operation: .checkIn, target: provider, sourceEvidence: source, liveFact: try liveFact(), capability: changedURLCapability)
        #expect(original.commandDigest != changed.commandDigest)
    }

    @Test func commandDigestBindsSideEffectsReversibilityAndAuthority() throws {
        let calendar = try target(.calendar)
        let evidence = try sourceEvidence(for: calendar)
        let first = try command(operation: .edit, target: calendar, sourceEvidence: evidence)
        let changedEffect = try command(operation: .edit, target: calendar, sourceEvidence: evidence, sideEffectText: "Deletes the old remote value")
        let changedReversal = try command(operation: .edit, target: calendar, sourceEvidence: evidence, reversalOffset: 120)
        #expect(first.commandDigest != changedEffect.commandDigest)
        #expect(first.commandDigest != changedReversal.commandDigest)
        #expect(ProviderActionContract.isDigest(first.commandDigest))
    }

    @Test func modelDraftUnchangedValuesAndExpiredReversalCannotExecute() throws {
        let calendar = try target(.calendar)
        let evidence = try sourceEvidence(for: calendar)
        #expect(throws: ProviderActionContractError.modelDraftCannotExecute) {
            try command(operation: .edit, target: calendar, sourceEvidence: evidence, preparation: .modelPreparedDraft)
        }
        #expect(throws: ProviderActionContractError.unchangedValue) {
            try command(operation: .edit, target: calendar, sourceEvidence: evidence, proposedText: "Before")
        }
        #expect(throws: ProviderActionContractError.expiredReversibility) {
            try command(operation: .edit, target: calendar, sourceEvidence: evidence, reversalOffset: 0)
        }
    }

    @Test func replayLedgerDerivesExactReplayAndRejectsAlteredPayload() throws {
        let calendar = try target(.calendar)
        let evidence = try sourceEvidence(for: calendar)
        let original = try command(id: commandID, operation: .edit, target: calendar, sourceEvidence: evidence)
        let first = ReviewedProviderActionReplayResolver.reconcile(command: original, result: .success(receiptID: "provider-receipt"), into: .init(), recordedAt: now, now: now)
        guard case .recorded(let receipt) = first.status else { Issue.record("expected recorded result"); return }
        #expect(receipt.commandDigest == original.commandDigest)

        let replay = ReviewedProviderActionReplayResolver.reconcile(command: original, result: nil, into: first.ledger, recordedAt: now, now: now)
        #expect(replay.status == .exactReplay(receipt))

        let altered = try command(id: commandID, operation: .edit, target: calendar, sourceEvidence: evidence, sideEffectText: "Different effect")
        let collision = ReviewedProviderActionReplayResolver.reconcile(command: altered, result: nil, into: first.ledger, recordedAt: now, now: now)
        #expect(collision.status == .collision)
        #expect(collision.ledger == first.ledger)
    }

    @Test func blankAndFutureResultReceiptsFailClosed() throws {
        let calendar = try target(.calendar)
        let command = try command(operation: .edit, target: calendar, sourceEvidence: try sourceEvidence(for: calendar))
        #expect(throws: ProviderActionContractError.invalidResultReceipt) {
            try ReviewedProviderActionReceipt(command: command, result: .success(receiptID: " "), recordedAt: now, now: now)
        }
        #expect(throws: ProviderActionContractError.invalidResultReceipt) {
            try ReviewedProviderActionReceipt(command: command, result: .laterSourceChange(version: "v1"), recordedAt: now, now: now)
        }
        #expect(throws: ProviderActionContractError.invalidResultReceipt) {
            try ReviewedProviderActionReceipt(command: command, result: .timeout, recordedAt: now.addingTimeInterval(1), now: now)
        }
        let expiring = try self.command(operation: .edit, target: calendar, sourceEvidence: try sourceEvidence(for: calendar), reversalOffset: 600, commandExpiryOffset: 300)
        #expect(throws: ProviderActionContractError.invalidResultReceipt) {
            try ReviewedProviderActionReceipt(command: expiring, result: .timeout, recordedAt: now.addingTimeInterval(301), now: now.addingTimeInterval(301))
        }
    }

    @Test func decodedCommandAndLedgerTamperingFailClosed() throws {
        let calendar = try target(.calendar)
        let command = try command(id: commandID, operation: .edit, target: calendar, sourceEvidence: try sourceEvidence(for: calendar))
        let encodedCommand = try JSONEncoder().encode(command)
        let commandText = try #require(String(data: encodedCommand, encoding: .utf8))
        let changedText = commandText.replacingOccurrences(of: "\"displayValue\":\"After\"", with: "\"displayValue\":\"After changed\"")
        #expect(changedText != commandText)
        let changedCommand = try JSONDecoder().decode(ReviewedProviderActionCommand.self, from: Data(changedText.utf8))
        let invalidCommand = ReviewedProviderActionReplayResolver.reconcile(command: changedCommand, result: .success(receiptID: "receipt"), into: .init(), recordedAt: now, now: now)
        #expect(invalidCommand.status == .invalidCommand)

        let receipt = try ReviewedProviderActionReceipt(command: command, result: .success(receiptID: "receipt"), recordedAt: now, now: now)
        let encodedReceipt = try JSONEncoder().encode(receipt)
        let receiptText = try #require(String(data: encodedReceipt, encoding: .utf8))
        let corruptText = receiptText.replacingOccurrences(of: receipt.resultDigest, with: String(repeating: "f", count: 64))
        #expect(corruptText != receiptText)
        let corruptReceipt = try JSONDecoder().decode(ReviewedProviderActionReceipt.self, from: Data(corruptText.utf8))
        let corruptLedger = ReviewedProviderActionReplayLedger(receiptsByCommandID: [command.id: corruptReceipt])
        let invalidLedger = ReviewedProviderActionReplayResolver.reconcile(command: command, result: nil, into: corruptLedger, recordedAt: now, now: now)
        #expect(invalidLedger.status == .invalidLedger)
    }

    @Test func unknownSchemaFutureAuthorityAndExpiredAuthorityFailClosed() throws {
        let calendar = try target(.calendar)
        #expect(throws: ProviderActionContractError.unsupportedSchemaVersion) {
            try ReviewedActionSourceEvidence(schemaVersion: "2", target: calendar, observedAt: now, freshThrough: now.addingTimeInterval(60), state: .current, now: now)
        }
        #expect(throws: ProviderActionContractError.malformedAuthority) {
            try ReviewedActionAuthority(target: calendar, operation: .edit, permissionVersion: "permission-v1", capabilityVersion: "capability-v1", validFrom: now.addingTimeInterval(1), validThrough: now.addingTimeInterval(60), now: now)
        }
        let expiredAuthority = try ReviewedActionAuthority(target: calendar, operation: .edit, permissionVersion: "permission-v1", capabilityVersion: "capability-v1", validFrom: now.addingTimeInterval(-60), validThrough: now, now: now)
        #expect(throws: ProviderActionContractError.missingAuthority) {
            try command(operation: .edit, target: calendar, sourceEvidence: try sourceEvidence(for: calendar), authorityOverride: expiredAuthority)
        }
    }

    private func target(_ sourceKind: ReviewedActionSourceKind, providerID: String = "travel-provider") throws -> ReviewedActionTarget {
        try .init(sourceKind: sourceKind, exactProviderID: sourceKind == .provider ? providerID : nil, exactSourceID: "source-a", exactRecordID: "record-a", occurrenceID: "occurrence-a", sourceVersion: "v1", evidenceSignature: "sig-a")
    }

    private func sourceEvidence(for target: ReviewedActionTarget, state: ReviewedActionEvidenceState = .current) throws -> ReviewedActionSourceEvidence {
        try .init(target: target, observedAt: now.addingTimeInterval(-1), freshThrough: now.addingTimeInterval(600), state: state, now: now)
    }

    private func liveFact(kind: ProviderLiveRecordKind = .flight) throws -> ProviderLiveFact {
        let occurrence = try TravelItineraryOccurrence(sourceID: "source-a", sourceOccurrenceID: "occurrence-a", version: "v1")
        let evidence = try TravelItineraryEvidence(id: "evidence-a", sourceID: "source-a", observedAt: now)
        return try .init(providerID: "travel-provider", recordKind: kind, occurrence: occurrence, version: "v1", evidence: [evidence], evidenceSignature: "sig-a", observedAt: now.addingTimeInterval(-1), freshThrough: now.addingTimeInterval(600), state: .current, now: now)
    }

    private func authority(target: ReviewedActionTarget, operation: ReviewedActionOperation) throws -> ReviewedActionAuthority {
        try .init(target: target, operation: operation, permissionVersion: "permission-v1", capabilityVersion: "capability-v1", validFrom: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(600), now: now)
    }

    private func capability(target: ReviewedActionTarget, operation: ReviewedActionOperation, url: String = "https://carrier.example/action") throws -> SpecialistHandoffCapability {
        try .init(suppliedURL: URL(string: url)!, exactProviderID: target.exactProviderID!, target: target, operation: operation, capabilityVersion: "capability-v1", validatedAt: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(600), authority: try authority(target: target, operation: operation), now: now)
    }

    private func command(
        id: UUID = UUID(),
        operation: ReviewedActionOperation,
        target: ReviewedActionTarget,
        sourceEvidence: ReviewedActionSourceEvidence,
        liveFact: ProviderLiveFact? = nil,
        capability: SpecialistHandoffCapability? = nil,
        preparation: ReviewedActionPreparation = .humanReviewedDraft,
        proposedText: String = "After",
        sideEffectText: String = "Changes the exact source record",
        reversalOffset: TimeInterval = 60,
        commandExpiryOffset: TimeInterval = 300,
        authorityOverride: ReviewedActionAuthority? = nil
    ) throws -> ReviewedProviderActionCommand {
        let resolvedAuthority = try authorityOverride ?? authority(target: target, operation: operation)
        return try .init(
            id: id,
            preparation: preparation,
            operation: operation,
            target: target,
            sourceEvidence: sourceEvidence,
            liveFact: liveFact,
            currentValue: try .init(displayValue: "Before"),
            proposedValue: try .init(displayValue: proposedText),
            permissionVersion: "permission-v1",
            authority: resolvedAuthority,
            handoffCapability: capability,
            sideEffects: [try .init(kind: .sourceRecordChange, explanation: sideEffectText)],
            reversibility: .reversible(until: now.addingTimeInterval(reversalOffset)),
            expiresAt: now.addingTimeInterval(commandExpiryOffset),
            now: now
        )
    }
}
