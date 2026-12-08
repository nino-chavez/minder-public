#if DEBUG
import Foundation

/// Deterministic synthetic-only response used by UI tests. It is unreachable from release builds.
@MainActor
struct OnDeviceAssistantUITestGenerator: OnDeviceAssistantProposalGenerating {
    let completesAfterCancellationWindow: Bool

    func availability() -> OnDeviceAssistantAvailability {
        .available
    }

    func generateProposal(from input: OnDeviceAssistantLocalInput) async throws -> AssistantFixtureProposal {
        if completesAfterCancellationWindow {
            try await Task.sleep(for: .seconds(10))
        }

        try Task.checkCancellation()
        return try OnDeviceAssistantProposalMapper.makeValidatedProposal(
            values: .init(
                title: "School pickup",
                location: "North entrance",
                notes: ["Bring the blue folder"]
            ),
            input: input
        )
    }
}
#endif
