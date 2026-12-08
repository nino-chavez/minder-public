#if canImport(FoundationModels)
import FoundationModels

@available(iOS 26.0, *)
struct SystemOnDeviceAssistantProposalGenerator: OnDeviceAssistantProposalGenerating {
    func availability() -> OnDeviceAssistantAvailability {
        switch SystemLanguageModel.default.availability {
        case .available:
            .available
        case .unavailable(.deviceNotEligible):
            .unavailable(message: "This device does not support Apple Intelligence. Your selected text stays in Minder.")
        case .unavailable(.modelNotReady):
            .unavailable(message: "Apple Intelligence is not ready on this device yet. Your selected text stays in Minder.")
        case .unavailable:
            .unavailable(message: "On-device analysis is unavailable for this device or region. Your selected text stays in Minder.")
        }
    }

    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal {
        switch availability() {
        case .available:
            break
        case let .unavailable(message):
            throw OnDeviceAssistantGeneratorError.unavailable(message: message)
        }
        try Task.checkCancellation()

        // A new session keeps this bounded, single-turn request independent of prior requests.
        let session = LanguageModelSession(instructions: "Extract only a title, location, and concrete notes from the supplied local selected text. Do not infer missing facts.")
        let response = try await session.respond(generating: OnDeviceAssistantFoundationOutput.self) {
            input.selectedText
        }
        try Task.checkCancellation()
        return try OnDeviceAssistantProposalMapper.makeValidatedProposal(values: response.content.values, input: input)
    }
}
#endif
