import CryptoKit
import Foundation

/// Feature-off values for one explicitly reviewed external action. Nothing in
/// this file performs a provider call or mutates a source.
nonisolated enum ProviderActionContract {
    static let schemaVersion = "1"

    static func digest<T: Encodable>(_ value: T) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(value)
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func isDigest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy(Set("0123456789abcdef".utf8).contains)
    }

    static func isPresent(_ value: String?) -> Bool {
        guard let value else { return false }
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

nonisolated enum ReviewedActionSourceKind: String, Codable, Equatable, Sendable {
    case provider
    case calendar
    case task
}

nonisolated enum ReviewedActionOperation: String, CaseIterable, Codable, Equatable, Sendable {
    case create
    case edit
    case reschedule
    case complete
    case cancel
    case checkIn
    case send
    case pay
    case delete
    case unlock

    func isSupported(by sourceKind: ReviewedActionSourceKind) -> Bool {
        switch sourceKind {
        case .calendar:
            [.create, .edit, .reschedule, .cancel, .delete].contains(self)
        case .task:
            [.create, .edit, .reschedule, .complete, .cancel, .delete].contains(self)
        case .provider:
            true
        }
    }
}

nonisolated struct ReviewedActionTarget: Codable, Equatable, Sendable {
    let sourceKind: ReviewedActionSourceKind
    let exactProviderID: String?
    let exactSourceID: String
    let exactRecordID: String
    let occurrenceID: String
    let sourceVersion: String
    let evidenceSignature: String

    init(
        sourceKind: ReviewedActionSourceKind,
        exactProviderID: String? = nil,
        exactSourceID: String,
        exactRecordID: String,
        occurrenceID: String,
        sourceVersion: String,
        evidenceSignature: String
    ) throws {
        guard [exactSourceID, exactRecordID, occurrenceID, sourceVersion, evidenceSignature]
            .allSatisfy(ProviderActionContract.isPresent) else {
            throw ProviderActionContractError.malformedTarget
        }
        switch sourceKind {
        case .provider:
            guard ProviderActionContract.isPresent(exactProviderID) else {
                throw ProviderActionContractError.malformedTarget
            }
        case .calendar, .task:
            guard exactProviderID == nil else {
                throw ProviderActionContractError.malformedTarget
            }
        }
        self.sourceKind = sourceKind
        self.exactProviderID = exactProviderID
        self.exactSourceID = exactSourceID
        self.exactRecordID = exactRecordID
        self.occurrenceID = occurrenceID
        self.sourceVersion = sourceVersion
        self.evidenceSignature = evidenceSignature
    }

    var isWellFormed: Bool {
        [exactSourceID, exactRecordID, occurrenceID, sourceVersion, evidenceSignature]
            .allSatisfy(ProviderActionContract.isPresent)
            && (sourceKind == .provider
                ? ProviderActionContract.isPresent(exactProviderID)
                : exactProviderID == nil)
    }
}

enum ReviewedActionEvidenceState: String, Codable, Equatable, Sendable {
    case current
    case stale
    case unavailable
    case changed
    case unknown
}

/// Current provider-neutral evidence for the exact source record. Calendar and
/// task actions require this even though they do not require a travel fact.
struct ReviewedActionSourceEvidence: Codable, Equatable, Sendable {
    let schemaVersion: String
    let target: ReviewedActionTarget
    let observedAt: Date
    let freshThrough: Date
    let state: ReviewedActionEvidenceState

    init(
        schemaVersion: String = ProviderActionContract.schemaVersion,
        target: ReviewedActionTarget,
        observedAt: Date,
        freshThrough: Date,
        state: ReviewedActionEvidenceState,
        now: Date
    ) throws {
        guard schemaVersion == ProviderActionContract.schemaVersion else {
            throw ProviderActionContractError.unsupportedSchemaVersion
        }
        guard observedAt <= now, freshThrough > observedAt else {
            throw ProviderActionContractError.invalidEvidenceChronology
        }
        self.schemaVersion = schemaVersion
        self.target = target
        self.observedAt = observedAt
        self.freshThrough = freshThrough
        self.state = state
    }

    func isCurrent(at date: Date) -> Bool {
        schemaVersion == ProviderActionContract.schemaVersion
            && target.isWellFormed
            && state == .current
            && date >= observedAt
            && date < freshThrough
    }
}

enum ProviderLiveRecordKind: String, CaseIterable, Codable, Equatable, Sendable {
    case flight
    case lodging
    case rail
    case rental
    case ground
}

enum ProviderLiveFactState: String, CaseIterable, Codable, Equatable, Sendable {
    case current
    case stale
    case unavailable
    case rejected
    case uncertain
    case conflicting
    case recovered
}

/// Additional operational travel evidence. It is required only for provider
/// travel actions and never substitutes for the source-record evidence above.
struct ProviderLiveFact: Codable, Equatable, Sendable {
    let schemaVersion: String
    let providerID: String
    let recordKind: ProviderLiveRecordKind
    let occurrence: TravelItineraryOccurrence
    let version: String
    let evidence: [TravelItineraryEvidence]
    let evidenceSignature: String
    let observedAt: Date
    let freshThrough: Date
    let state: ProviderLiveFactState

    init(
        schemaVersion: String = ProviderActionContract.schemaVersion,
        providerID: String,
        recordKind: ProviderLiveRecordKind,
        occurrence: TravelItineraryOccurrence,
        version: String,
        evidence: [TravelItineraryEvidence],
        evidenceSignature: String,
        observedAt: Date,
        freshThrough: Date,
        state: ProviderLiveFactState,
        now: Date
    ) throws {
        guard schemaVersion == ProviderActionContract.schemaVersion else {
            throw ProviderActionContractError.unsupportedSchemaVersion
        }
        guard ProviderActionContract.isPresent(providerID),
              ProviderActionContract.isPresent(version),
              ProviderActionContract.isPresent(evidenceSignature),
              !evidence.isEmpty,
              Set(evidence.map(\.id)).count == evidence.count,
              evidence.contains(where: { $0.sourceID == occurrence.sourceID }),
              version == occurrence.version,
              observedAt <= now,
              freshThrough > observedAt else {
            throw ProviderActionContractError.malformedLiveFact
        }
        self.schemaVersion = schemaVersion
        self.providerID = providerID
        self.recordKind = recordKind
        self.occurrence = occurrence
        self.version = version
        self.evidence = evidence
        self.evidenceSignature = evidenceSignature
        self.observedAt = observedAt
        self.freshThrough = freshThrough
        self.state = state
    }

    func isCurrent(at date: Date) -> Bool {
        schemaVersion == ProviderActionContract.schemaVersion
            && ProviderActionContract.isPresent(providerID)
            && ProviderActionContract.isPresent(version)
            && ProviderActionContract.isPresent(evidenceSignature)
            && !evidence.isEmpty
            && Set(evidence.map(\.id)).count == evidence.count
            && evidence.contains(where: { $0.sourceID == occurrence.sourceID })
            && version == occurrence.version
            && state == .current
            && date >= observedAt
            && date < freshThrough
    }
}

struct ReviewedActionAuthority: Codable, Equatable, Sendable {
    let schemaVersion: String
    let target: ReviewedActionTarget
    let operation: ReviewedActionOperation
    let permissionVersion: String
    let capabilityVersion: String
    let validFrom: Date
    let validThrough: Date

    init(
        schemaVersion: String = ProviderActionContract.schemaVersion,
        target: ReviewedActionTarget,
        operation: ReviewedActionOperation,
        permissionVersion: String,
        capabilityVersion: String,
        validFrom: Date,
        validThrough: Date,
        now: Date
    ) throws {
        guard schemaVersion == ProviderActionContract.schemaVersion else {
            throw ProviderActionContractError.unsupportedSchemaVersion
        }
        guard operation.isSupported(by: target.sourceKind),
              ProviderActionContract.isPresent(permissionVersion),
              ProviderActionContract.isPresent(capabilityVersion),
              validFrom <= now,
              validThrough > validFrom else {
            throw ProviderActionContractError.malformedAuthority
        }
        self.schemaVersion = schemaVersion
        self.target = target
        self.operation = operation
        self.permissionVersion = permissionVersion
        self.capabilityVersion = capabilityVersion
        self.validFrom = validFrom
        self.validThrough = validThrough
    }

    func authorizes(
        target: ReviewedActionTarget,
        evidence: ReviewedActionSourceEvidence,
        operation: ReviewedActionOperation,
        permissionVersion: String,
        at date: Date
    ) -> Bool {
        schemaVersion == ProviderActionContract.schemaVersion
            && self.target.isWellFormed
            && self.operation.isSupported(by: self.target.sourceKind)
            && ProviderActionContract.isPresent(self.permissionVersion)
            && ProviderActionContract.isPresent(capabilityVersion)
            && date >= validFrom
            && date < validThrough
            && self.target == target
            && evidence.target == target
            && self.operation == operation
            && self.permissionVersion == permissionVersion
    }
}

/// One supplied HTTPS destination authorizes one provider, target, evidence
/// version, and operation. A check-in link therefore cannot authorize payment.
struct SpecialistHandoffCapability: Codable, Equatable, Sendable {
    let schemaVersion: String
    let suppliedURL: URL
    let suppliedURLDigest: String
    let exactProviderID: String
    let target: ReviewedActionTarget
    let operation: ReviewedActionOperation
    let capabilityVersion: String
    let validatedAt: Date
    let validThrough: Date
    let authority: ReviewedActionAuthority

    init(
        schemaVersion: String = ProviderActionContract.schemaVersion,
        suppliedURL: URL,
        exactProviderID: String,
        target: ReviewedActionTarget,
        operation: ReviewedActionOperation,
        capabilityVersion: String,
        validatedAt: Date,
        validThrough: Date,
        authority: ReviewedActionAuthority,
        now: Date
    ) throws {
        guard schemaVersion == ProviderActionContract.schemaVersion else {
            throw ProviderActionContractError.unsupportedSchemaVersion
        }
        guard suppliedURL.scheme?.lowercased() == "https",
              suppliedURL.host != nil,
              target.sourceKind == .provider,
              target.exactProviderID == exactProviderID,
              ProviderActionContract.isPresent(exactProviderID),
              ProviderActionContract.isPresent(capabilityVersion),
              operation.isSupported(by: .provider),
              validatedAt <= now,
              validThrough > validatedAt,
              authority.target == target,
              authority.operation == operation,
              authority.capabilityVersion == capabilityVersion else {
            throw ProviderActionContractError.invalidHandoffCapability
        }
        self.schemaVersion = schemaVersion
        self.suppliedURL = suppliedURL
        self.suppliedURLDigest = try ProviderActionContract.digest(suppliedURL.absoluteString)
        self.exactProviderID = exactProviderID
        self.target = target
        self.operation = operation
        self.capabilityVersion = capabilityVersion
        self.validatedAt = validatedAt
        self.validThrough = validThrough
        self.authority = authority
    }

    func isCurrent(at date: Date) -> Bool {
        let derivedURLDigest = try? ProviderActionContract.digest(suppliedURL.absoluteString)
        return schemaVersion == ProviderActionContract.schemaVersion
            && suppliedURL.scheme?.lowercased() == "https"
            && suppliedURL.host != nil
            && target.isWellFormed
            && target.sourceKind == .provider
            && target.exactProviderID == exactProviderID
            && operation.isSupported(by: .provider)
            && authority.target == target
            && authority.operation == operation
            && authority.capabilityVersion == capabilityVersion
            && derivedURLDigest == suppliedURLDigest
            && date >= validatedAt
            && date < validThrough
    }
}

struct ReviewedActionValue: Codable, Equatable, Sendable {
    let digest: String
    let displayValue: String

    init(displayValue: String) throws {
        let trimmed = displayValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw ProviderActionContractError.malformedValue }
        self.displayValue = trimmed
        self.digest = try ProviderActionContract.digest(trimmed)
    }

    var isWellFormed: Bool {
        guard ProviderActionContract.isPresent(displayValue),
              let derived = try? ProviderActionContract.digest(displayValue.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return false
        }
        return derived == digest
    }
}

enum ReviewedActionSideEffectKind: String, Codable, Equatable, Sendable {
    case sourceRecordChange
    case messageDelivery
    case payment
    case accessChange
}

struct ReviewedActionSideEffect: Codable, Equatable, Sendable {
    let kind: ReviewedActionSideEffectKind
    let explanation: String

    init(kind: ReviewedActionSideEffectKind, explanation: String) throws {
        guard ProviderActionContract.isPresent(explanation) else {
            throw ProviderActionContractError.malformedSideEffect
        }
        self.kind = kind
        self.explanation = explanation.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var isWellFormed: Bool { ProviderActionContract.isPresent(explanation) }
}

enum ReviewedActionReversibility: Codable, Equatable, Sendable {
    case unsupported
    case reversible(until: Date)
}

enum ReviewedActionPreparation: String, Codable, Equatable, Sendable {
    case modelPreparedDraft
    case humanReviewedDraft
}

private struct ReviewedActionCommandDigestPayload: Codable {
    let schemaVersion: String
    let preparation: ReviewedActionPreparation
    let operation: ReviewedActionOperation
    let target: ReviewedActionTarget
    let sourceEvidence: ReviewedActionSourceEvidence
    let liveFact: ProviderLiveFact?
    let currentValue: ReviewedActionValue
    let proposedValue: ReviewedActionValue
    let permissionVersion: String
    let authority: ReviewedActionAuthority
    let handoffCapability: SpecialistHandoffCapability?
    let sideEffects: [ReviewedActionSideEffect]
    let reversibility: ReviewedActionReversibility
    let expiresAt: Date
}

struct ReviewedProviderActionCommand: Codable, Equatable, Sendable, Identifiable {
    let id: UUID
    let schemaVersion: String
    let preparation: ReviewedActionPreparation
    let operation: ReviewedActionOperation
    let target: ReviewedActionTarget
    let sourceEvidence: ReviewedActionSourceEvidence
    let liveFact: ProviderLiveFact?
    let currentValue: ReviewedActionValue
    let proposedValue: ReviewedActionValue
    let permissionVersion: String
    let authority: ReviewedActionAuthority
    let handoffCapability: SpecialistHandoffCapability?
    let sideEffects: [ReviewedActionSideEffect]
    let reversibility: ReviewedActionReversibility
    let expiresAt: Date
    let commandDigest: String

    init(
        id: UUID = UUID(),
        schemaVersion: String = ProviderActionContract.schemaVersion,
        preparation: ReviewedActionPreparation = .modelPreparedDraft,
        operation: ReviewedActionOperation,
        target: ReviewedActionTarget,
        sourceEvidence: ReviewedActionSourceEvidence,
        liveFact: ProviderLiveFact? = nil,
        currentValue: ReviewedActionValue,
        proposedValue: ReviewedActionValue,
        permissionVersion: String,
        authority: ReviewedActionAuthority,
        handoffCapability: SpecialistHandoffCapability? = nil,
        sideEffects: [ReviewedActionSideEffect],
        reversibility: ReviewedActionReversibility,
        expiresAt: Date,
        now: Date
    ) throws {
        guard schemaVersion == ProviderActionContract.schemaVersion else {
            throw ProviderActionContractError.unsupportedSchemaVersion
        }
        guard preparation == .humanReviewedDraft else {
            throw ProviderActionContractError.modelDraftCannotExecute
        }
        guard target.isWellFormed, operation.isSupported(by: target.sourceKind) else {
            throw ProviderActionContractError.incompatibleOperation
        }
        guard sourceEvidence.target == target, sourceEvidence.isCurrent(at: now) else {
            throw ProviderActionContractError.staleOrChangedSourceEvidence
        }
        guard ProviderActionContract.isPresent(permissionVersion),
              authority.authorizes(target: target, evidence: sourceEvidence, operation: operation, permissionVersion: permissionVersion, at: now) else {
            throw ProviderActionContractError.missingAuthority
        }
        guard currentValue.isWellFormed, proposedValue.isWellFormed else {
            throw ProviderActionContractError.malformedValue
        }
        guard currentValue.digest != proposedValue.digest else {
            throw ProviderActionContractError.unchangedValue
        }
        guard !sideEffects.isEmpty, sideEffects.allSatisfy(\.isWellFormed), expiresAt > now else {
            throw ProviderActionContractError.malformedCommand
        }
        if case let .reversible(until) = reversibility, until <= now {
            throw ProviderActionContractError.expiredReversibility
        }

        switch target.sourceKind {
        case .provider:
            guard let liveFact, let handoffCapability,
                  liveFact.isCurrent(at: now),
                  liveFact.providerID == target.exactProviderID,
                  liveFact.occurrence.sourceID == target.exactSourceID,
                  liveFact.occurrence.sourceOccurrenceID == target.occurrenceID,
                  liveFact.version == target.sourceVersion,
                  liveFact.evidenceSignature == target.evidenceSignature,
                  handoffCapability.isCurrent(at: now),
                  handoffCapability.exactProviderID == target.exactProviderID,
                  handoffCapability.target == target,
                  handoffCapability.operation == operation,
                  handoffCapability.authority == authority else {
                throw ProviderActionContractError.missingOrChangedProviderCapability
            }
        case .calendar, .task:
            guard liveFact == nil, handoffCapability == nil else {
                throw ProviderActionContractError.unexpectedProviderCapability
            }
        }

        let payload = ReviewedActionCommandDigestPayload(
            schemaVersion: schemaVersion,
            preparation: preparation,
            operation: operation,
            target: target,
            sourceEvidence: sourceEvidence,
            liveFact: liveFact,
            currentValue: currentValue,
            proposedValue: proposedValue,
            permissionVersion: permissionVersion,
            authority: authority,
            handoffCapability: handoffCapability,
            sideEffects: sideEffects,
            reversibility: reversibility,
            expiresAt: expiresAt
        )

        self.id = id
        self.schemaVersion = schemaVersion
        self.preparation = preparation
        self.operation = operation
        self.target = target
        self.sourceEvidence = sourceEvidence
        self.liveFact = liveFact
        self.currentValue = currentValue
        self.proposedValue = proposedValue
        self.permissionVersion = permissionVersion
        self.authority = authority
        self.handoffCapability = handoffCapability
        self.sideEffects = sideEffects
        self.reversibility = reversibility
        self.expiresAt = expiresAt
        self.commandDigest = try ProviderActionContract.digest(payload)
    }

    func recomputedDigest() throws -> String {
        try ProviderActionContract.digest(
            ReviewedActionCommandDigestPayload(
                schemaVersion: schemaVersion,
                preparation: preparation,
                operation: operation,
                target: target,
                sourceEvidence: sourceEvidence,
                liveFact: liveFact,
                currentValue: currentValue,
                proposedValue: proposedValue,
                permissionVersion: permissionVersion,
                authority: authority,
                handoffCapability: handoffCapability,
                sideEffects: sideEffects,
                reversibility: reversibility,
                expiresAt: expiresAt
            )
        )
    }

    func isExecutable(at date: Date) -> Bool {
        guard schemaVersion == ProviderActionContract.schemaVersion,
              preparation == .humanReviewedDraft,
              target.isWellFormed,
              operation.isSupported(by: target.sourceKind),
              sourceEvidence.target == target,
              sourceEvidence.isCurrent(at: date),
              ProviderActionContract.isPresent(permissionVersion),
              authority.authorizes(target: target, evidence: sourceEvidence, operation: operation, permissionVersion: permissionVersion, at: date),
              currentValue.isWellFormed,
              proposedValue.isWellFormed,
              currentValue.digest != proposedValue.digest,
              !sideEffects.isEmpty,
              sideEffects.allSatisfy(\.isWellFormed),
              expiresAt > date,
              (try? recomputedDigest()) == commandDigest else {
            return false
        }
        if case let .reversible(until) = reversibility, until <= date { return false }
        switch target.sourceKind {
        case .provider:
            guard let liveFact, let handoffCapability else { return false }
            return liveFact.isCurrent(at: date)
                && liveFact.providerID == target.exactProviderID
                && liveFact.occurrence.sourceID == target.exactSourceID
                && liveFact.occurrence.sourceOccurrenceID == target.occurrenceID
                && liveFact.version == target.sourceVersion
                && liveFact.evidenceSignature == target.evidenceSignature
                && handoffCapability.isCurrent(at: date)
                && handoffCapability.exactProviderID == target.exactProviderID
                && handoffCapability.target == target
                && handoffCapability.operation == operation
                && handoffCapability.authority == authority
        case .calendar, .task:
            return liveFact == nil && handoffCapability == nil
        }
    }
}

enum ReviewedProviderActionResult: Codable, Equatable, Sendable {
    case success(receiptID: String)
    case rejected(reason: String)
    case timeout
    case uncertain
    case laterSourceChange(version: String)
    case recovered(receiptID: String)

    func isValid(comparedWith sourceVersion: String) -> Bool {
        switch self {
        case let .success(receiptID), let .recovered(receiptID):
            ProviderActionContract.isPresent(receiptID)
        case let .rejected(reason):
            ProviderActionContract.isPresent(reason)
        case let .laterSourceChange(version):
            ProviderActionContract.isPresent(version) && version != sourceVersion
        case .timeout, .uncertain:
            true
        }
    }
}

private struct ReviewedProviderActionReceiptBinding: Codable {
    let schemaVersion: String
    let commandID: UUID
    let commandDigest: String
    let sourceVersion: String
    let evidenceSignature: String
    let resultDigest: String
    let recordedAt: Date
}

struct ReviewedProviderActionReceipt: Codable, Equatable, Sendable {
    let schemaVersion: String
    let commandID: UUID
    let commandDigest: String
    let sourceVersion: String
    let evidenceSignature: String
    let result: ReviewedProviderActionResult
    let resultDigest: String
    let recordedAt: Date
    let bindingDigest: String

    init(
        command: ReviewedProviderActionCommand,
        result: ReviewedProviderActionResult,
        recordedAt: Date,
        now: Date
    ) throws {
        guard command.isExecutable(at: recordedAt),
              result.isValid(comparedWith: command.target.sourceVersion),
              recordedAt <= now else {
            throw ProviderActionContractError.invalidResultReceipt
        }
        let resultDigest = try ProviderActionContract.digest(result)
        let binding = ReviewedProviderActionReceiptBinding(
            schemaVersion: ProviderActionContract.schemaVersion,
            commandID: command.id,
            commandDigest: command.commandDigest,
            sourceVersion: command.target.sourceVersion,
            evidenceSignature: command.target.evidenceSignature,
            resultDigest: resultDigest,
            recordedAt: recordedAt
        )
        self.schemaVersion = ProviderActionContract.schemaVersion
        self.commandID = command.id
        self.commandDigest = command.commandDigest
        self.sourceVersion = command.target.sourceVersion
        self.evidenceSignature = command.target.evidenceSignature
        self.result = result
        self.resultDigest = resultDigest
        self.recordedAt = recordedAt
        self.bindingDigest = try ProviderActionContract.digest(binding)
    }

    var isWellFormed: Bool {
        guard schemaVersion == ProviderActionContract.schemaVersion,
              ProviderActionContract.isPresent(sourceVersion),
              ProviderActionContract.isPresent(evidenceSignature),
              result.isValid(comparedWith: sourceVersion),
              let derivedResult = try? ProviderActionContract.digest(result),
              derivedResult == resultDigest else {
            return false
        }
        let binding = ReviewedProviderActionReceiptBinding(
            schemaVersion: schemaVersion,
            commandID: commandID,
            commandDigest: commandDigest,
            sourceVersion: sourceVersion,
            evidenceSignature: evidenceSignature,
            resultDigest: resultDigest,
            recordedAt: recordedAt
        )
        return ProviderActionContract.isDigest(commandDigest)
            && (try? ProviderActionContract.digest(binding)) == bindingDigest
    }
}

struct ReviewedProviderActionReplayLedger: Codable, Equatable, Sendable {
    var receiptsByCommandID: [UUID: ReviewedProviderActionReceipt] = [:]
}

enum ReviewedProviderActionReplayStatus: Equatable, Sendable {
    case recorded(ReviewedProviderActionReceipt)
    case exactReplay(ReviewedProviderActionReceipt)
    case collision
    case invalidLedger
    case invalidCommand
    case missingInitialResult
    case invalidResult
}

struct ReviewedProviderActionReplayResolution: Equatable, Sendable {
    let ledger: ReviewedProviderActionReplayLedger
    let status: ReviewedProviderActionReplayStatus
}

enum ReviewedProviderActionReplayResolver {
    static func reconcile(
        command: ReviewedProviderActionCommand,
        result: ReviewedProviderActionResult?,
        into ledger: ReviewedProviderActionReplayLedger,
        recordedAt: Date,
        now: Date
    ) -> ReviewedProviderActionReplayResolution {
        guard valid(ledger) else {
            return .init(ledger: ledger, status: .invalidLedger)
        }
        guard (try? command.recomputedDigest()) == command.commandDigest else {
            return .init(ledger: ledger, status: .invalidCommand)
        }
        if let prior = ledger.receiptsByCommandID[command.id] {
            return .init(
                ledger: ledger,
                status: prior.commandDigest == command.commandDigest ? .exactReplay(prior) : .collision
            )
        }
        guard let result else {
            return .init(ledger: ledger, status: .missingInitialResult)
        }
        guard let receipt = try? ReviewedProviderActionReceipt(
            command: command,
            result: result,
            recordedAt: recordedAt,
            now: now
        ) else {
            return .init(ledger: ledger, status: .invalidResult)
        }
        var next = ledger
        next.receiptsByCommandID[command.id] = receipt
        return .init(ledger: next, status: .recorded(receipt))
    }

    private static func valid(_ ledger: ReviewedProviderActionReplayLedger) -> Bool {
        ledger.receiptsByCommandID.allSatisfy { commandID, receipt in
            commandID == receipt.commandID
                && receipt.isWellFormed
        }
    }
}

enum ProviderActionContractError: Error, Equatable {
    case unsupportedSchemaVersion
    case malformedTarget
    case invalidEvidenceChronology
    case malformedLiveFact
    case malformedAuthority
    case invalidHandoffCapability
    case malformedValue
    case malformedSideEffect
    case modelDraftCannotExecute
    case incompatibleOperation
    case staleOrChangedSourceEvidence
    case missingAuthority
    case unchangedValue
    case malformedCommand
    case expiredReversibility
    case missingOrChangedProviderCapability
    case unexpectedProviderCapability
    case invalidResultReceipt
}
