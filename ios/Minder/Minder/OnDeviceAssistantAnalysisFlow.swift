import SwiftUI

/// A synthetic-pilot-only entry point for an explicit, on-device analysis request.
/// It deliberately has no save, retry, persistence, or background execution path.
struct OnDeviceAssistantAnalysisFlow: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model: OnDeviceAssistantAnalysisModel
    @State private var analysisTask: Task<Void, Never>?

    init(generator: (any OnDeviceAssistantProposalGenerating)? = nil) {
        let generator = generator ?? OnDeviceAssistantProposalGeneratorFactory.makeDefault()
        _model = State(initialValue: OnDeviceAssistantAnalysisModel(generator: generator))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Synthetic pilot input") {
                    Text("This narrow spike analyzes only a synthetic selected-text fixture. Minder does not save the text, transcript, or result.")
                }
                content
            }
            .scrollContentBackground(.hidden)
            .background(Color.minderCanvas)
            .navigationTitle("On-device analysis")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", action: close)
                        .accessibilityIdentifier("on-device-analysis-close")
                }
            }
            .onDisappear(perform: cancelAnalysis)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.state {
        case .readyToAnalyze:
            Section("Apple Intelligence") {
                Text("Available on this device. Analysis starts only when you choose it.")
                Button("Analyze synthetic selected text", action: startAnalysis)
                    .buttonStyle(MinderPrimaryButtonStyle())
                    .accessibilityIdentifier("on-device-analysis-start")
            }
        case let .unavailable(message):
            Section("On-device analysis unavailable") {
                Label(message, systemImage: "exclamationmark.triangle")
                    .accessibilityIdentifier("on-device-analysis-unavailable")
            }
        case .analyzing:
            Section("Analyzing") {
                ProgressView("Analyzing synthetic selected text on this device")
                    .accessibilityIdentifier("on-device-analysis-progress")
            }
        case let .ready(presentation):
            Section("Validated local draft") {
                Text(presentation.targetDescription)
                    .textSelection(.enabled)
                    .accessibilityIdentifier("on-device-analysis-draft-target")
                ForEach(presentation.initialFields) { field in
                    LabeledContent(field.name.label, value: field.value)
                }
            }
            Section {
                Label("This is an editable-review design spike only. Nothing can be saved, queued, or added to Calendar from here.", systemImage: "lock")
                    .accessibilityIdentifier("on-device-analysis-no-save")
            }
        case let .failed(message):
            Section("On-device analysis unavailable") {
                Label(message, systemImage: "exclamationmark.triangle")
                    .accessibilityIdentifier("on-device-analysis-failed")
            }
        }
    }

    private func startAnalysis() {
        analysisTask?.cancel()
        analysisTask = Task {
            await model.analyze()
        }
    }

    private func cancelAnalysis() {
        analysisTask?.cancel()
        analysisTask = nil
    }

    private func close() {
        cancelAnalysis()
        dismiss()
    }
}
