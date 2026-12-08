import Foundation

@MainActor
protocol OnDeviceAssistantProposalGenerating {
    func availability() -> OnDeviceAssistantAvailability
    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal
}
