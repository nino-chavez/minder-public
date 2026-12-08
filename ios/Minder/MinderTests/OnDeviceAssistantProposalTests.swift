import Foundation
import Testing
@testable import Minder

@MainActor
struct OnDeviceAssistantProposalTests {
    @Test func generatedValuesMapIntoAnInBoundsProposalThatPassesTheNormalValidator() throws {
        let input = OnDeviceAssistantLocalInput.pilot
        #expect(input.selectedText.count == input.preview.includedContentLength)
        let proposal = try OnDeviceAssistantProposalMapper.makeValidatedProposal(
            values: .init(title: "School pickup", location: "North entrance", notes: ["Bring the blue folder"]),
            input: input
        )
        let receipt = AssistantLocalConsentReceipt(receiptID: UUID(), preview: input.preview, decision: .consented, decidedAt: .now)

        try AssistantFixtureProposalValidator.validate(proposal, against: receipt)
        #expect(proposal.provenance == .onDeviceFoundationModel(inputFingerprint: input.preview.contentFingerprint))
        #expect(proposal.fields.map(\.name) == [.title, .location, .notes])
        #expect(proposal.fields.allSatisfy { $0.evidence == [.selectedTextRange(location: 0, length: input.preview.includedContentLength)] })
    }

    @Test func emptyGeneratedValuesCannotProduceAReviewableProposal() {
        #expect(throws: OnDeviceAssistantProposalMappingError.noReviewableValues) {
            try OnDeviceAssistantProposalMapper.makeValidatedProposal(
                values: .init(title: nil, location: nil, notes: []),
                input: .pilot
            )
        }
    }

    @Test func modelDoesNotGenerateUntilThePersonExplicitlyTriggersAnalysis() async {
        let generator = RecordingGenerator()
        let model = OnDeviceAssistantAnalysisModel(generator: generator)

        #expect(generator.callCount == 0)
        #expect(model.state == .readyToAnalyze)

        await model.analyze()

        #expect(generator.callCount == 1)
        guard case let .ready(presentation) = model.state else {
            Issue.record("Expected a validated local presentation after explicit analysis.")
            return
        }
        #expect(presentation.initialFields.map(\.name) == [.title, .location, .notes])
    }

    @Test func unavailableModelIsExplainedLocallyWithoutGeneration() async {
        let generator = OnDeviceAssistantUnavailableGenerator(message: "Apple Intelligence is unavailable for this test device.")
        let model = OnDeviceAssistantAnalysisModel(generator: generator)

        #expect(model.state == .unavailable(message: "Apple Intelligence is unavailable for this test device."))
        await model.analyze()
        #expect(model.state == .unavailable(message: "Apple Intelligence is unavailable for this test device."))
    }

    @Test func cancellationReturnsToTheLocalReadyStateWithoutAProposal() async throws {
        let model = OnDeviceAssistantAnalysisModel(generator: SuspendedGenerator())
        let task = Task { await model.analyze() }

        try await Task.sleep(for: .milliseconds(25))
        task.cancel()
        await task.value

        #expect(model.state == .readyToAnalyze)
    }
}

@MainActor
private final class RecordingGenerator: OnDeviceAssistantProposalGenerating {
    private(set) var callCount = 0

    func availability() -> OnDeviceAssistantAvailability { .available }

    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal {
        callCount += 1
        return try OnDeviceAssistantProposalMapper.makeValidatedProposal(
            values: .init(title: "School pickup", location: "North entrance", notes: ["Bring the blue folder"]),
            input: input
        )
    }
}

@MainActor
private struct SuspendedGenerator: OnDeviceAssistantProposalGenerating {
    func availability() -> OnDeviceAssistantAvailability { .available }

    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal {
        try await Task.sleep(for: .seconds(10))
        return try OnDeviceAssistantProposalMapper.makeValidatedProposal(
            values: .init(title: "School pickup", location: nil, notes: []),
            input: input
        )
    }
}
