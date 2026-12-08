#if canImport(FoundationModels)
import FoundationModels

/// The optional system-model implementation for TD-12--TD-14. The adapter
/// above remains complete when this type is not compiled or not eligible.
@available(iOS 26.0, *)
struct SystemOnDeviceAssistantSelectedItemGenerator: OnDeviceAssistantSelectedItemGenerating {
    let timeout: Duration

    init(timeout: Duration = .seconds(15)) {
        self.timeout = timeout
    }

    func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness {
        switch SystemLanguageModel.default.availability {
        case .available:
            .eligible
        case .unavailable(.modelNotReady):
            .modelNotReady(message: "Apple Intelligence is not ready on this device. You can edit the item manually.")
        case .unavailable(.deviceNotEligible):
            .unsupportedDevice(message: "This device does not support Apple Intelligence. You can edit the item manually.")
        case .unavailable:
            .unsupportedRegion(message: "On-device analysis is unavailable for this device or region. You can edit the item manually.")
        }
    }

    func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues {
        try Task.checkCancellation()
        let session = LanguageModelSession(instructions: input.manifest.instructions)
        return try await withThrowingTaskGroup(of: OnDeviceAssistantGeneratedValues.self) { group in
            group.addTask {
                let response = try await session.respond(generating: OnDeviceAssistantFoundationOutput.self) {
                    input.selectedText
                }
                return response.content.values
            }
            group.addTask {
                try await Task.sleep(for: timeout)
                throw OnDeviceAssistantSelectedItemGenerationError.timedOut
            }
            defer { group.cancelAll() }
            guard let value = try await group.next() else {
                throw OnDeviceAssistantSelectedItemGenerationError.invalidOutput
            }
            return value
        }
    }
}
#endif
