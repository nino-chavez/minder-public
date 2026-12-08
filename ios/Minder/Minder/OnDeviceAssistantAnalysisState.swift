import Foundation

enum OnDeviceAssistantAnalysisState: Equatable {
    case readyToAnalyze
    case unavailable(message: String)
    case analyzing
    case ready(AssistantProposalReviewPresentation)
    case failed(message: String)
}
