import Foundation
import Observation

@MainActor
@Observable
final class OnDeviceAssistantAnalysisModel {
    private let generator: any OnDeviceAssistantProposalGenerating
    private let input: OnDeviceAssistantLocalInput
    private(set) var state: OnDeviceAssistantAnalysisState

    convenience init(generator: any OnDeviceAssistantProposalGenerating) {
        self.init(generator: generator, input: .pilot)
    }

    init(
        generator: any OnDeviceAssistantProposalGenerating,
        input: OnDeviceAssistantLocalInput
    ) {
        self.generator = generator
        self.input = input
        switch generator.availability() {
        case .available:
            state = .readyToAnalyze
        case let .unavailable(message):
            state = .unavailable(message: message)
        }
    }

    func analyze() async {
        guard case .readyToAnalyze = state else { return }
        state = .analyzing
        do {
            let proposal = try await generator.generateProposal(from: input)
            try Task.checkCancellation()
            let receipt = AssistantLocalConsentReceipt(receiptID: UUID(), preview: input.preview, decision: .consented, decidedAt: .now)
            let presentation = AssistantProposalReviewPresentation(preview: input.preview, receipt: receipt, proposal: proposal)
            state = .ready(presentation)
        } catch is CancellationError {
            state = .readyToAnalyze
        } catch let error as OnDeviceAssistantGeneratorError {
            switch error {
            case let .unavailable(message): state = .unavailable(message: message)
            }
        } catch {
            state = .failed(message: "Minder could not complete local analysis. Nothing was saved.")
        }
    }
}
