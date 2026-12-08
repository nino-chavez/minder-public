import Foundation

/// Local fallback for devices that cannot use the system on-device language model.
struct OnDeviceAssistantUnavailableGenerator: OnDeviceAssistantProposalGenerating {
    let message: String

    func availability() -> OnDeviceAssistantAvailability {
        .unavailable(message: message)
    }

    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal {
        throw OnDeviceAssistantGeneratorError.unavailable(message: message)
    }
}

/// The selected-item mount needs the same honest fallback on OS versions that
/// cannot compile or run the Foundation Models implementation. It retains no
/// selected text and never attempts a second provider or network route.
struct OnDeviceAssistantSelectedItemUnavailableGenerator: OnDeviceAssistantSelectedItemGenerating {
    let reason: OnDeviceAssistantSelectedItemReadiness

    func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness {
        reason
    }

    func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues {
        throw OnDeviceAssistantSelectedItemGenerationError.invalidOutput
    }
}
