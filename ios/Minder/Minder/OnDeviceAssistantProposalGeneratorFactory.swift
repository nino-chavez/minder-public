import Foundation

enum OnDeviceAssistantProposalGeneratorFactory {
    @MainActor
    static func makeDefault() -> any OnDeviceAssistantProposalGenerating {
#if DEBUG
        let launchArguments = ProcessInfo.processInfo.arguments
        if launchArguments.contains("-uiTestOnDeviceAssistantUnavailable") {
            return OnDeviceAssistantUnavailableGenerator(
                message: "On-device analysis is unavailable in this synthetic UI test. Nothing was sent or saved."
            )
        }
        if launchArguments.contains("-uiTestOnDeviceAssistantAvailable") ||
            launchArguments.contains("-uiTestOnDeviceAssistantDeferred") {
            return OnDeviceAssistantUITestGenerator(
                completesAfterCancellationWindow: launchArguments.contains("-uiTestOnDeviceAssistantDeferred")
            )
        }
#endif
#if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemOnDeviceAssistantProposalGenerator()
        }
#endif
        return OnDeviceAssistantUnavailableGenerator(
            message: "On-device analysis requires iOS 26 and Apple Intelligence. Your selected text stays in Minder."
        )
    }
}

/// One local generator for the production selected-item path. The conditional
/// keeps Foundation Models out of devices and SDKs that do not provide it.
enum OnDeviceAssistantSelectedItemGeneratorFactory {
    static func makeDefault() -> any OnDeviceAssistantSelectedItemGenerating {
#if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            return SystemOnDeviceAssistantSelectedItemGenerator()
        }
#endif
        return OnDeviceAssistantSelectedItemUnavailableGenerator(
            reason: .unsupportedDevice(message: "On-device review requires iOS 26 and Apple Intelligence. You can edit this item manually.")
        )
    }
}
