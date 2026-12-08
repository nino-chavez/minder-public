import CryptoKit
import Foundation

/// TD-12 through TD-14: one-shot, exact-item local understanding.
///
/// This adapter is deliberately not a UI, storage, source, or action API. The
/// caller supplies one exact target that has passed `AssistantExactTargetAdapter`
/// preflight. Each invocation creates a fresh request and fresh model session;
/// no selected content, prompt history, or result is retained here.
enum OnDeviceAssistantSelectedItemAdapter {
    static func analyze(
        input: OnDeviceAssistantSelectedItemInput,
        generator: any OnDeviceAssistantSelectedItemGenerating,
        now: Date = .now,
        makeUUID: () -> UUID = UUID.init
    ) async -> OnDeviceAssistantSelectedItemRunResult {
        switch preflight(input: input, generator: generator) {
        case .eligible:
            break
        case let .manualFallback(reason):
            return .manualFallback(reason)
        }

        do {
            let values = try await generator.generateValues(for: input)
            try Task.checkCancellation()

            // This validates field names, candidate types, exact target, task,
            // request ID, fingerprint, and bounded evidence before the v1 bridge.
            let fixtureProposal = try OnDeviceAssistantProposalMapper.makeValidatedProposal(
                values: values,
                input: input.localInput
            )
            let bridge = try OnDeviceAssistantTrustedDayProposalBridge.make(
                fixtureProposal: fixtureProposal,
                localPreview: input.localPreview,
                manifest: input.manifest,
                now: now,
                makeUUID: makeUUID
            )
            return .proposal(.init(
                manifest: input.manifest,
                exactPreview: input.exactPreview,
                fixtureProposal: fixtureProposal,
                candidate: bridge.candidate,
                reviewProposal: bridge.reviewProposal
            ))
        } catch is CancellationError {
            return .manualFallback(.cancelled)
        } catch let error as OnDeviceAssistantSelectedItemGenerationError {
            switch error {
            case .refused:
                return .manualFallback(.refusal)
            case .timedOut:
                return .manualFallback(.timeout)
            case .invalidOutput:
                return .manualFallback(.invalidOutput)
            }
        } catch {
            // The typed mapper deliberately exposes no model error as a fact.
            return .manualFallback(.invalidOutput)
        }
    }

    static func preflight(
        input: OnDeviceAssistantSelectedItemInput,
        generator: any OnDeviceAssistantSelectedItemGenerating
    ) -> OnDeviceAssistantSelectedItemEligibility {
        guard input.selectedText.utf8.count == input.localPreview.includedContentLength else {
            return .manualFallback(.invalidOutput)
        }
        guard selectedTextDigest(input.selectedText) == input.localPreview.selectedTextDigest else {
            return .manualFallback(.invalidOutput)
        }
        guard input.selectedText.utf8.count <= input.manifest.maximumInputBytes else {
            return .manualFallback(.contextLimit(limit: input.manifest.maximumInputBytes))
        }
        switch generator.readiness(for: input.manifest) {
        case .eligible:
            return .eligible(manifest: input.manifest)
        case let .modelNotReady(message):
            return .manualFallback(.modelNotReady(message: message))
        case let .unsupportedDevice(message):
            return .manualFallback(.unsupportedDevice(message: message))
        case let .unsupportedRegion(message):
            return .manualFallback(.unsupportedRegion(message: message))
        }
    }

    private static func selectedTextDigest(_ text: String) -> String {
        let digest = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
        return "on-device-selected-text-v1:\(digest)"
    }
}

/// A versioned, narrow instruction/schema declaration. It is local data rather
/// than a free-running prompt, and it permits only editable proposal fields.
struct OnDeviceAssistantTaskManifest: Equatable, Sendable {
    static let selectedItemV1 = OnDeviceAssistantTaskManifest(
        identifier: "minder.selected-item.proposal",
        version: "1",
        maximumInputBytes: AssistantExactTargetAdapter.maximumSelectedContentLength,
        allowedFields: [.title, .location, .notes],
        instructions: "Extract only an editable title, location, and concrete notes from this one selected item. Do not infer missing facts, take actions, or refer to other items."
    )

    let identifier: String
    let version: String
    let maximumInputBytes: Int
    let allowedFields: Set<AssistantProposalFieldName>
    let instructions: String

    var consentSchemaFingerprint: String {
        let canonical = [identifier, version, String(maximumInputBytes), allowedFields.map(\.rawValue).sorted().joined(separator: ","), instructions]
            .map { "\($0.utf8.count):\($0)" }
            .joined(separator: "\u{1E}")
        let digest = SHA256.hash(data: Data(canonical.utf8)).map { String(format: "%02x", $0) }.joined()
        return "on-device-manifest-v1:\(digest)"
    }
}

/// The only raw-content carrier in this lane. It is an in-memory value scoped
/// to one caller request. Its public preview retains only opaque metadata.
struct OnDeviceAssistantSelectedItemInput {
    let exactPreview: AssistantExactTargetRequestPreview
    let localPreview: AssistantLocalRequestPreview
    let selectedText: String
    let manifest: OnDeviceAssistantTaskManifest

    var localInput: OnDeviceAssistantLocalInput {
        .init(preview: localPreview, selectedText: selectedText)
    }
}

enum OnDeviceAssistantSelectedItemReadiness: Equatable {
    case eligible
    case modelNotReady(message: String)
    case unsupportedDevice(message: String)
    case unsupportedRegion(message: String)
}

enum OnDeviceAssistantSelectedItemGenerationError: Error, Equatable {
    case refused
    case timedOut
    case invalidOutput
}

protocol OnDeviceAssistantSelectedItemGenerating {
    func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness
    func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues
}

enum OnDeviceAssistantManualFallbackReason: Equatable {
    case modelNotReady(message: String)
    case unsupportedDevice(message: String)
    case unsupportedRegion(message: String)
    case contextLimit(limit: Int)
    case refusal
    case timeout
    case cancelled
    case invalidOutput
}

enum OnDeviceAssistantSelectedItemEligibility: Equatable {
    case eligible(manifest: OnDeviceAssistantTaskManifest)
    case manualFallback(OnDeviceAssistantManualFallbackReason)
}

enum OnDeviceAssistantSelectedItemRunResult: Equatable {
    case proposal(OnDeviceAssistantSelectedItemProposal)
    case manualFallback(OnDeviceAssistantManualFallbackReason)
}

struct OnDeviceAssistantSelectedItemProposal: Equatable {
    let manifest: OnDeviceAssistantTaskManifest
    let exactPreview: AssistantExactTargetRequestPreview
    let fixtureProposal: AssistantFixtureProposal
    let candidate: IntelligenceCandidate
    let reviewProposal: ReviewProposal
}

private enum OnDeviceAssistantTrustedDayProposalBridge {
    static func make(
        fixtureProposal: AssistantFixtureProposal,
        localPreview: AssistantLocalRequestPreview,
        manifest: OnDeviceAssistantTaskManifest,
        now: Date,
        makeUUID: () -> UUID
    ) throws -> (candidate: IntelligenceCandidate, reviewProposal: ReviewProposal) {
        let exactTarget = trustedTarget(from: localPreview.target)
        let outputFingerprint = fingerprint(of: fixtureProposal)
        let candidateID = IntelligenceCandidateID(rawValue: makeUUID())
        let candidate = IntelligenceCandidate(
            id: candidateID,
            kind: .preparation,
            proposedRelationship: nil,
            evidenceIDs: [],
            exactTargets: [exactTarget],
            deterministicSignals: [deterministicSignal(for: localPreview.target)],
            modelSignals: [.init(kind: .labelSimilarity, modelVersion: "\(manifest.identifier).v\(manifest.version)", outputFingerprint: outputFingerprint)],
            hardExclusions: [.sourceWriteRequired],
            confidenceBand: .likely,
            createdAt: now,
            expiresAt: nil
        )
        let reviewProposal = ReviewProposal(
            id: .init(rawValue: makeUUID()),
            candidateID: candidateID,
            exactTargets: [exactTarget],
            evidenceSignature: localPreview.contentFingerprint.value,
            deterministicExplanation: .init(templateID: "on-device.selected-item.\(manifest.version)", evidenceIDs: []),
            generationKind: .onDeviceModel,
            choices: [.edit, .dismiss, .cancel],
            visibleEffect: .noChange,
            scope: .exactTargetsOnly,
            hardExclusions: [.sourceWriteRequired],
            assumptions: ["The output is an editable proposal from one selected item. It cannot write to a source."],
            uncertainty: .likely,
            state: .readyForReview,
            createdAt: now,
            expiresAt: nil
        )
        try TrustedDayContractValidator.validate(reviewProposal)
        return (candidate, reviewProposal)
    }

    private static func trustedTarget(from target: AssistantExactTargetIdentity) -> ExactTargetIdentity {
        switch target {
        case let .intakeEnvelope(id), let .uncommittedDraft(id):
            .init(kind: .selectedIntake, opaqueID: id.uuidString)
        case let .importedActivity(identity):
            .init(kind: .calendarEvent, opaqueID: identity.occurrenceKey)
        case let .minderActivity(id):
            .init(kind: .minderActivity, opaqueID: id.uuidString)
        case let .tripSegment(id):
            .init(kind: .tripSegment, opaqueID: id.uuidString)
        }
    }

    private static func deterministicSignal(for target: AssistantExactTargetIdentity) -> DeterministicSignal {
        switch target {
        case .importedActivity:
            .exactOccurrenceIdentity
        case .intakeEnvelope, .uncommittedDraft, .minderActivity, .tripSegment:
            .exactSourceIdentity
        }
    }

    private static func fingerprint(of proposal: AssistantFixtureProposal) -> String {
        let payload = proposal.fields.map { field in
            "\(field.name.rawValue)|\(String(describing: field.candidateValue))|\(field.uncertainty.rawValue)"
        }.joined(separator: "\u{1E}")
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
