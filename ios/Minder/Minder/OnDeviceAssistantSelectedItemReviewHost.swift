import Combine
import SwiftUI

@MainActor
final class OnDeviceAssistantSelectedItemReviewHostModel: ObservableObject {
    enum State {
        case awaitingConsent(AssistantLocalRequestPreview)
        case declined
        case running
        case result(OnDeviceAssistantSelectedItemReviewCoordinator.Result)
    }

    @Published private(set) var state: State
    private let record: AssistantExactTargetRecord
    private let requestID: UUID
    private let fields: [AssistantProposalFieldName]
    private let manifest: OnDeviceAssistantTaskManifest
    private let generator: any OnDeviceAssistantSelectedItemGenerating
    private let resolveCurrent: () -> AssistantExactTargetRecord?
    private let currentDayContext: () -> String
    private let expectedDayContext: String
    private var activeGenerationID: UUID?

    static func defaultFields(for record: AssistantExactTargetRecord) -> [AssistantProposalFieldName] {
        AssistantExactTargetEntryPresentation.defaultIncludedFields(for: record)
            .filter { OnDeviceAssistantTaskManifest.selectedItemV1.allowedFields.contains($0) }
    }

    init(
        record: AssistantExactTargetRecord,
        requestID: UUID = UUID(),
        fields: [AssistantProposalFieldName],
        manifest: OnDeviceAssistantTaskManifest,
        generator: any OnDeviceAssistantSelectedItemGenerating,
        resolveCurrent: @escaping () -> AssistantExactTargetRecord?,
        currentDayContext: @escaping () -> String = { "legacy-day-context" }
    ) {
        self.record = record; self.requestID = requestID; self.fields = fields; self.manifest = manifest
        self.generator = generator; self.resolveCurrent = resolveCurrent; self.currentDayContext = currentDayContext; expectedDayContext = currentDayContext()
        switch AssistantExactTargetAdapter.makeOnDeviceSelectedItemInput(record: record, requestID: requestID, task: .analyzeSelectedItem, includedFieldNames: fields, manifest: manifest) {
        case let .success(input): state = .awaitingConsent(input.localPreview)
        case let .failure(reason): state = .result(.unavailable(reason))
        }
    }

    func decline() { state = .declined }
    func cancel() { activeGenerationID = nil; state = .result(.manualFallback(.cancelled)) }
    func consentAndRun(generationID: UUID = UUID()) async {
        guard case let .awaitingConsent(preview) = state else { return }
        guard currentDayContext() == expectedDayContext else { state = .result(.unavailable(.changed)); return }
        activeGenerationID = generationID
        state = .running
        let receipt = AssistantLocalConsentReceipt(receiptID: UUID(), preview: preview, decision: .consented, decidedAt: .now)
        let result = await OnDeviceAssistantSelectedItemReviewCoordinator.prepareReview(for: record, requestID: requestID, includedFields: fields, manifest: manifest, consentReceipt: receipt, generator: generator, resolveCurrentRecord: resolveCurrent)
        guard !Task.isCancelled, activeGenerationID == generationID, currentDayContext() == expectedDayContext else { return }
        state = .result(result)
        activeGenerationID = nil
    }

    func revalidationFailure(for exactPreview: AssistantExactTargetRequestPreview) -> String? {
        guard currentDayContext() == expectedDayContext else { return "This Day view changed. Return to review before saving anything." }
        switch AssistantExactTargetAdapter.validate(exactPreview, against: resolveCurrent()) {
        case .ready: return nil
        case .unavailable: return "This selected item changed or is unavailable. Return to review before saving anything."
        }
    }
}

struct OnDeviceAssistantSelectedItemReviewHost: View {
    @StateObject private var model: OnDeviceAssistantSelectedItemReviewHostModel
    @State private var reviewFixture: AssistantProposalReviewFixture?
    @State private var reviewExactPreview: AssistantExactTargetRequestPreview?
    @State private var generationTask: Task<Void, Never>?
    @State private var generationID = UUID()
    let onExit: () -> Void

    init(
        model: @autoclosure @escaping () -> OnDeviceAssistantSelectedItemReviewHostModel,
        onExit: @escaping () -> Void = {}
    ) {
        _model = StateObject(wrappedValue: model())
        self.onExit = onExit
    }
    var body: some View {
        Group {
            if let reviewFixture {
                AssistantProposalReviewFlow(
                    fixture: reviewFixture,
                    isOnDeviceProposal: true,
                    recordsDecisionOnExit: false,
                    revalidate: {
                        guard let reviewExactPreview else { return "Minder could not revalidate this selected item. Return to review before saving anything." }
                        return model.revalidationFailure(for: reviewExactPreview)
                    },
                    onDecline: { self.reviewFixture = nil },
                    onCancel: { self.reviewFixture = nil }
                )
            } else {
                ScrollView {
                    Group {
                        switch model.state {
                        case let .awaitingConsent(preview): boundary(preview)
                        case .declined: ContentUnavailableView("Assistant request declined", systemImage: "xmark.circle", description: Text("Nothing was processed or saved. You can edit this item manually."))
                        case .running: ProgressView("Preparing local review")
                        case let .result(result): resultBody(result)
                        }
                    }
                    .padding(.horizontal, MinderLayout.standardSpacing)
                    .padding(.vertical, MinderLayout.standardSpacing)
                }
                .navigationTitle("Ask Minder")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    cancelGeneration()
                    onExit()
                }
                .accessibilityIdentifier("on-device-assistant-cancel")
            }
        }
    }
    private func boundary(_ preview: AssistantLocalRequestPreview) -> some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            Text("Review this local boundary").font(.headline)
            LabeledContent("Target", value: preview.target.assistantReviewDescription)
                .accessibilityIdentifier("on-device-assistant-target")
            LabeledContent("Task", value: preview.task.rawValue)
            LabeledContent("Manifest", value: "\(preview.manifestIdentifier) v\(preview.manifestVersion)")
            LabeledContent("Included", value: preview.includedFieldNames.map(\.rawValue).joined(separator: ", "))
                .accessibilityIdentifier("on-device-assistant-included")
            LabeledContent("Excluded", value: OnDeviceAssistantSelectedItemReviewPresentation.excludedFields(for: preview).map(\.rawValue).joined(separator: ", "))
                .accessibilityIdentifier("on-device-assistant-excluded")
            Text("\(preview.includedContentLength) bytes will be processed on this device.").font(.subheadline)
            Button("Use this local boundary", action: startGeneration).frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight).buttonStyle(.borderedProminent)
                .accessibilityIdentifier("on-device-assistant-consent")
            Button("Decline") { cancelGeneration(); model.decline(); onExit() }.frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight).buttonStyle(.bordered)
                .accessibilityIdentifier("on-device-assistant-decline")
            Button("Cancel") { cancelGeneration(); onExit() }.frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight).buttonStyle(.bordered)
        }.minderCard(.quiet).accessibilityElement(children: .contain)
    }

    private func startGeneration() {
        generationTask?.cancel()
        let token = UUID(); generationID = token
        generationTask = Task { await model.consentAndRun(generationID: token) }
    }

    private func cancelGeneration() {
        generationTask?.cancel(); generationTask = nil; generationID = UUID(); model.cancel()
    }
    @ViewBuilder private func resultBody(_ result: OnDeviceAssistantSelectedItemReviewCoordinator.Result) -> some View {
        switch result {
        case let .reviewReady(review): readyForReview(review)
        case .unavailable, .consentUnavailable:
            ContentUnavailableView("Review unavailable", systemImage: "exclamationmark.triangle", description: Text("Minder did not process or save this item. You can edit it manually."))
        case let .manualFallback(reason):
            VStack(spacing: MinderLayout.standardSpacing) {
                ContentUnavailableView(
                    "Local review unavailable",
                    systemImage: "exclamationmark.triangle",
                    description: Text(OnDeviceAssistantSelectedItemReviewPresentation.fallbackCopy(for: reason))
                )
                Button("Edit manually", action: onExit)
                    .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
                    .accessibilityIdentifier("on-device-assistant-manual-fallback")
            }
        }
    }

    private func readyForReview(_ review: AssistantExactTargetEntryReview) -> some View {
        VStack(alignment: .leading, spacing: MinderLayout.standardSpacing) {
            Text("Local review").font(.headline)
            Text(review.reviewPresentation.targetDescription).font(.subheadline)
            Text("Included: \(review.localPreview.includedFieldNames.map(\.rawValue).joined(separator: ", "))")
                .font(.footnote).foregroundStyle(.secondary)
            Text("Excluded: \(OnDeviceAssistantSelectedItemReviewPresentation.excludedFields(for: review.localPreview).map(\.rawValue).joined(separator: ", "))")
                .font(.footnote).foregroundStyle(.secondary)
            ForEach(review.reviewPresentation.initialFields) { field in
                LabeledContent(field.name.label, value: field.value)
            }
            ForEach(review.reviewPresentation.unresolvedFields) { field in
                VStack(alignment: .leading) {
                    Text(field.name.label).font(.subheadline.weight(.semibold))
                    Text(field.reason).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Text("This proposal was generated on this device. Nothing is saved or changed until you review and save it.")
                .font(.footnote).foregroundStyle(.secondary)
            Button("Review and edit proposal") {
                reviewExactPreview = review.exactPreview
                reviewFixture = .init(
                    id: review.localPreview.requestID,
                    initialPreview: review.localPreview,
                    proposal: review.proposal
                )
            }
            .buttonStyle(.borderedProminent)
            .frame(maxWidth: .infinity, minHeight: MinderLayout.minimumControlHeight)
            .accessibilityHint("Opens the existing local review form. Nothing is saved until you choose Save to Minder.")
            .accessibilityIdentifier("on-device-assistant-review-proposal")
        }
        .minderCard(.quiet)
        .accessibilityElement(children: .contain)
    }

}

enum OnDeviceAssistantSelectedItemReviewPresentation {
    static func excludedFields(for preview: AssistantLocalRequestPreview) -> [AssistantProposalFieldName] {
        AssistantProposalFieldName.allCases.filter { !preview.includedFieldNames.contains($0) }
    }
    static func fallbackCopy(for reason: OnDeviceAssistantManualFallbackReason) -> String {
        switch reason {
        case .modelNotReady: "The on-device model is not ready yet."
        case .unsupportedDevice: "This device cannot prepare this local review."
        case .unsupportedRegion: "This local review is unavailable in this region."
        case .contextLimit: "This selected boundary is too large for a local review."
        case .refusal: "Minder could not prepare a local review for this boundary."
        case .timeout: "The local review took too long."
        case .cancelled: "The local review was cancelled."
        case .invalidOutput: "Minder could not validate the local review."
        }
    }
}
