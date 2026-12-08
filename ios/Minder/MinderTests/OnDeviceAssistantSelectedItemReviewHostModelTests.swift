import Foundation
import Testing
@testable import Minder

@MainActor
struct OnDeviceAssistantSelectedItemReviewHostModelTests {
    private let requestID = UUID(uuidString: "10000000-0000-0000-0000-000000000901")!

    @Test func boundaryWaitsForConsentAndDeclineOrCancelNeverCallsGenerator() async {
        let record = draft()
        let declineGenerator = Generator(values: values)
        let decline = host(record: record, generator: declineGenerator, resolver: { record })
        guard case let .awaitingConsent(preview) = decline.state else { Issue.record("Expected consent boundary"); return }
        #expect(preview.target == .uncommittedDraft(id))
        #expect(preview.manifestIdentifier == OnDeviceAssistantTaskManifest.selectedItemV1.identifier)
        #expect(preview.includedFieldNames == [.title])
        decline.decline()
        #expect(declineGenerator.calls == 0)
        let cancelGenerator = Generator(values: values)
        let cancel = host(record: record, generator: cancelGenerator, resolver: { record })
        cancel.cancel()
        #expect(cancelGenerator.calls == 0)
        guard case .result(.manualFallback(.cancelled)) = cancel.state else { Issue.record("Expected cancelled result"); return }
    }

    @Test func affirmativeRunsExactlyOnceAndPreservesTypedFallback() async {
        let record = draft()
        let generator = Generator(error: .refused)
        let model = host(record: record, generator: generator, resolver: { record })
        await model.consentAndRun()
        await model.consentAndRun()
        #expect(generator.calls == 1)
        guard case .result(.manualFallback(.refusal)) = model.state else { Issue.record("Expected typed refusal"); return }
    }

    @Test func changedRecordFailsBeforeGenerationAndMidFlightChangeFailsAfterOneCall() async {
        let original = draft()
        let changed = draft(version: 2)
        let preGenerator = Generator(values: values)
        let pre = host(record: original, generator: preGenerator, resolver: { changed })
        await pre.consentAndRun()
        #expect(preGenerator.calls == 0)
        guard case .result(.unavailable(.changed)) = pre.state else { Issue.record("Expected preflight change rejection"); return }

        var reads = 0
        let midGenerator = Generator(values: values)
        let mid = host(record: original, generator: midGenerator, resolver: { reads += 1; return reads == 1 ? original : changed })
        await mid.consentAndRun()
        #expect(midGenerator.calls == 1)
        guard case .result(.unavailable(.changed)) = mid.state else { Issue.record("Expected postflight change rejection"); return }
    }

    @Test func changedDayContextFailsBeforeGeneration() async {
        let record = draft()
        let generator = Generator(values: values)
        var dayContext = "monday"
        let model = OnDeviceAssistantSelectedItemReviewHostModel(
            record: record,
            requestID: requestID,
            fields: [.title],
            manifest: .selectedItemV1,
            generator: generator,
            resolveCurrent: { record },
            currentDayContext: { dayContext }
        )
        dayContext = "tuesday"
        await model.consentAndRun()
        #expect(generator.calls == 0)
        guard case .result(.unavailable(.changed)) = model.state else { Issue.record("Expected day-context rejection"); return }
    }

    @Test func lateGenerationResultCannotReplaceCancelledState() async {
        let record = draft()
        let generator = SuspendedGenerator(values: values)
        let model = host(record: record, generator: generator, resolver: { record })
        let task = Task { await model.consentAndRun(generationID: requestID) }
        await generator.waitUntilStarted()
        model.cancel()
        generator.finish()
        await task.value
        guard case .result(.manualFallback(.cancelled)) = model.state else { Issue.record("Late result replaced cancellation"); return }
    }

    @Test func readyReviewRevalidatesBothChangedDayAndExactTargetBeforeActions() async {
        let record = draft()
        var dayContext = "monday"
        var currentRecord = record
        let model = OnDeviceAssistantSelectedItemReviewHostModel(
            record: record,
            requestID: requestID,
            fields: [.title],
            manifest: .selectedItemV1,
            generator: Generator(values: values),
            resolveCurrent: { currentRecord },
            currentDayContext: { dayContext }
        )
        await model.consentAndRun()
        guard case let .result(.reviewReady(review)) = model.state else { Issue.record("Expected a review-ready exact preview"); return }
        #expect(model.revalidationFailure(for: review.exactPreview) == nil)

        dayContext = "tuesday"
        #expect(model.revalidationFailure(for: review.exactPreview) != nil)
        dayContext = "monday"
        currentRecord = draft(version: 2)
        #expect(model.revalidationFailure(for: review.exactPreview) != nil)

        var importedCurrent = importedRecord(sourceEventIdentifier: "source-original")
        let importedModel = OnDeviceAssistantSelectedItemReviewHostModel(
            record: importedCurrent,
            requestID: UUID(),
            fields: [.title],
            manifest: .selectedItemV1,
            generator: Generator(values: values),
            resolveCurrent: { importedCurrent },
            currentDayContext: { "monday" }
        )
        await importedModel.consentAndRun()
        guard case let .result(.reviewReady(importedReview)) = importedModel.state else { Issue.record("Expected a review-ready imported occurrence"); return }
        importedCurrent = importedRecord(sourceEventIdentifier: "source-replacement")
        let sourceSubstitutionFailure = importedModel.revalidationFailure(for: importedReview.exactPreview)
        #expect(sourceSubstitutionFailure != nil)

        var saveCalled = false
        var undoCalled = false
        #expect(throws: Error.self) {
            try AssistantProposalReviewMutationGate.perform(revalidate: { sourceSubstitutionFailure }) {
                saveCalled = true
            }
        }
        #expect(throws: Error.self) {
            try AssistantProposalReviewMutationGate.perform(revalidate: { sourceSubstitutionFailure }) {
                undoCalled = true
            }
        }
        #expect(!saveCalled)
        #expect(!undoCalled)
    }

    @Test func presentationNamesOnlyExcludedFieldsAndBoundsEveryFallbackCopy() {
        let preview = AssistantLocalRequestPreview(requestID: requestID, target: .uncommittedDraft(id), task: .analyzeSelectedItem, includedFieldNames: [.title], contentFingerprint: .init(value: "opaque"), includedContentLength: 12)
        let excluded = OnDeviceAssistantSelectedItemReviewPresentation.excludedFields(for: preview)
        #expect(excluded == AssistantProposalFieldName.allCases.filter { $0 != .title })
        #expect(!excluded.map(\.rawValue).joined().contains("Pack charger"))
        let reasons: [OnDeviceAssistantManualFallbackReason] = [.modelNotReady(message: "internal"), .unsupportedDevice(message: "internal"), .unsupportedRegion(message: "internal"), .contextLimit(limit: 1), .refusal, .timeout, .cancelled, .invalidOutput]
        for reason in reasons {
            let copy = OnDeviceAssistantSelectedItemReviewPresentation.fallbackCopy(for: reason)
            #expect(!copy.contains("internal"))
            #expect(copy.count < 100)
        }
    }

    @Test func defaultFieldsKeepTheSelectedBoundaryInsideTheTypedOnDeviceAllowlist() {
        let record = AssistantExactTargetRecord.uncommittedDraft(.init(
            id: id,
            reviewedVersion: 1,
            selectedContent: "Pack charger",
            availableFields: [.title, .start, .location, .notes]
        ))

        #expect(OnDeviceAssistantSelectedItemReviewHostModel.defaultFields(for: record) == [.title, .location, .notes])
        #expect(OnDeviceAssistantSelectedItemReviewHostModel.defaultFields(for: record).allSatisfy {
            OnDeviceAssistantTaskManifest.selectedItemV1.allowedFields.contains($0)
        })
    }

    private var id: UUID { UUID(uuidString: "10000000-0000-0000-0000-000000000902")! }
    private var values: OnDeviceAssistantGeneratedValues { .init(title: "Pack charger", location: nil, notes: []) }
    private func draft(version: Int = 1) -> AssistantExactTargetRecord { .uncommittedDraft(.init(id: id, reviewedVersion: version, selectedContent: "Pack charger", availableFields: [.title])) }
    private func importedRecord(sourceEventIdentifier: String) -> AssistantExactTargetRecord {
        let start = Date(timeIntervalSinceReferenceDate: 1_800_000_000)
        return .importedOccurrence(.init(
            id: .init(calendarIdentifier: "shared-family", sourceEventIdentifier: sourceEventIdentifier, occurrenceStart: start),
            childName: "Maya",
            emoji: "✈️",
            color: .lavender,
            title: "Pack charger",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: "North entrance",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Shared family"
        ))
    }
    private func host(record: AssistantExactTargetRecord, generator: any OnDeviceAssistantSelectedItemGenerating, resolver: @escaping () -> AssistantExactTargetRecord?) -> OnDeviceAssistantSelectedItemReviewHostModel {
        .init(record: record, requestID: requestID, fields: [.title], manifest: .selectedItemV1, generator: generator, resolveCurrent: resolver)
    }

    private final class Generator: OnDeviceAssistantSelectedItemGenerating {
        var calls = 0
        let values: OnDeviceAssistantGeneratedValues?
        let error: OnDeviceAssistantSelectedItemGenerationError?
        init(values: OnDeviceAssistantGeneratedValues) { self.values = values; error = nil }
        init(error: OnDeviceAssistantSelectedItemGenerationError) { values = nil; self.error = error }
        func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness { .eligible }
        func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues { calls += 1; if let error { throw error }; return values! }
    }

    private final class SuspendedGenerator: OnDeviceAssistantSelectedItemGenerating {
        let values: OnDeviceAssistantGeneratedValues
        private var continuation: CheckedContinuation<OnDeviceAssistantGeneratedValues, Never>?
        private var started = false

        init(values: OnDeviceAssistantGeneratedValues) { self.values = values }
        func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness { .eligible }
        func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues {
            await withCheckedContinuation { (continuation: CheckedContinuation<OnDeviceAssistantGeneratedValues, Never>) in
                self.continuation = continuation
                started = true
            }
        }
        func waitUntilStarted() async {
            while !started { await Task.yield() }
        }
        func finish() { continuation?.resume(returning: values); continuation = nil }
    }
}
