import Foundation
import Testing
@testable import Minder

@MainActor
struct OnDeviceAssistantSelectedItemReviewCoordinatorTests {
    private let requestID = UUID(uuidString: "10000000-0000-0000-0000-000000000001")!

    @Test func usesTheFilteredLocalPreviewForConsentAndReview() async {
        let record = AssistantExactTargetRecord.importedOccurrence(importedOccurrence(start: now))
        let manifest = OnDeviceAssistantTaskManifest(identifier: "minder.selected-item.title-only", version: "1", maximumInputBytes: AssistantExactTargetAdapter.maximumSelectedContentLength, allowedFields: [.title], instructions: "Test fixture")
        let consent = consent(for: record, fields: [.title, .notes], manifest: manifest)
        let generator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))

        let result = await prepare(record: record, fields: [.title, .notes], manifest: manifest, consent: consent, generator: generator, current: { record })

        guard case let .reviewReady(review) = result else {
            Issue.record("Expected a review-ready local proposal")
            return
        }
        #expect(generator.calls == 1)
        #expect(review.exactPreview.includedFieldNames == [.notes, .title])
        #expect(review.localPreview.includedFieldNames == [.title])
        #expect(review.receipt == consent)
        #expect(review.reviewPresentation.preview == review.localPreview)
        #expect(review.reviewPresentation.availability == .ready)
        #expect(generator.inputs == ["title:\nSame title"])
        #expect(!generator.inputs.joined().contains("ORD"))
        #expect(!generator.inputs.joined().contains("PRIVATE"))
    }

    @Test func declinedAndMismatchedConsentCannotCallTheGenerator() async {
        let record = draft()
        let declined = AssistantLocalConsentReceipt(receiptID: UUID(), preview: localPreview(for: record, fields: [.title], manifest: defaultManifest), decision: .declined, decidedAt: .now)
        let mismatchedManifest = OnDeviceAssistantTaskManifest(identifier: "different", version: defaultManifest.version, maximumInputBytes: defaultManifest.maximumInputBytes, allowedFields: defaultManifest.allowedFields, instructions: defaultManifest.instructions)
        let mismatched = consent(for: record, fields: [.title], manifest: mismatchedManifest)

        for receipt in [declined, mismatched] {
            let generator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))
            #expect(isConsentUnavailable(await prepare(record: record, fields: [.title], manifest: defaultManifest, consent: receipt, generator: generator, current: { record })))
            #expect(generator.calls == 0)
        }

        let changedManifest = OnDeviceAssistantTaskManifest(identifier: defaultManifest.identifier, version: "2", maximumInputBytes: defaultManifest.maximumInputBytes, allowedFields: defaultManifest.allowedFields, instructions: "Changed schema")
        let changedGenerator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))
        let currentConsent = consent(for: record, fields: [.title], manifest: defaultManifest)
        #expect(isConsentUnavailable(await prepare(record: record, fields: [.title], manifest: changedManifest, consent: currentConsent, generator: changedGenerator, current: { record })))
        #expect(changedGenerator.calls == 0)
    }

    @Test func everyManualFallbackStaysTypedAndNeverRetries() async {
        let record = draft()
        let acceptedConsent = consent(for: record, fields: [.title], manifest: defaultManifest)
        let readinessCases: [(OnDeviceAssistantSelectedItemReadiness, OnDeviceAssistantManualFallbackReason)] = [
            (.modelNotReady(message: "loading"), .modelNotReady(message: "loading")),
            (.unsupportedDevice(message: "device"), .unsupportedDevice(message: "device")),
            (.unsupportedRegion(message: "region"), .unsupportedRegion(message: "region")),
        ]
        for (readiness, expected) in readinessCases {
            let generator = Generator(readiness: readiness, values: .init(title: "x", location: nil, notes: []))
            #expect(isFallback(await prepare(record: record, fields: [.title], manifest: defaultManifest, consent: acceptedConsent, generator: generator, current: { record }), expected))
            #expect(generator.calls == 0)
        }

        let limitedManifest = OnDeviceAssistantTaskManifest(identifier: "limited", version: "1", maximumInputBytes: 1, allowedFields: [.title], instructions: "Test fixture")
        let limitedConsent = consent(for: record, fields: [.title], manifest: limitedManifest)
        let limited = Generator(values: .init(title: "x", location: nil, notes: []))
        #expect(isFallback(await prepare(record: record, fields: [.title], manifest: limitedManifest, consent: limitedConsent, generator: limited, current: { record }), .contextLimit(limit: 1)))
        #expect(limited.calls == 0)

        let generationCases: [(Error, OnDeviceAssistantManualFallbackReason)] = [
            (OnDeviceAssistantSelectedItemGenerationError.refused, .refusal),
            (OnDeviceAssistantSelectedItemGenerationError.timedOut, .timeout),
            (OnDeviceAssistantSelectedItemGenerationError.invalidOutput, .invalidOutput),
            (CancellationError(), .cancelled),
        ]
        for (error, expected) in generationCases {
            let generator = Generator(error: error)
            #expect(isFallback(await prepare(record: record, fields: [.title], manifest: defaultManifest, consent: acceptedConsent, generator: generator, current: { record }), expected))
            #expect(generator.calls == 1)
        }
    }

    @Test func changedDeletedMovedAndUnreviewedRecordsFailClosed() async throws {
        let original = draft()
        let originalConsent = consent(for: original, fields: [.title], manifest: defaultManifest)
        let changed = draft(reviewedVersion: 2)
        let changedGenerator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))
        #expect(isUnavailable(await prepare(record: original, fields: [.title], manifest: defaultManifest, consent: originalConsent, generator: changedGenerator, current: { changed }), .changed))
        #expect(changedGenerator.calls == 0)

        let deletedGenerator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))
        #expect(isUnavailable(await prepare(record: original, fields: [.title], manifest: defaultManifest, consent: originalConsent, generator: deletedGenerator, current: { nil }), .deleted))
        #expect(deletedGenerator.calls == 0)

        let imported = importedOccurrence(start: now)
        let moved = importedOccurrence(start: now.addingTimeInterval(3_600))
        let movedGenerator = Generator(values: .init(title: "Same title", location: nil, notes: []))
        #expect(isUnavailable(await prepare(record: .importedOccurrence(imported), fields: [.title], manifest: defaultManifest, consent: consent(for: .importedOccurrence(imported), fields: [.title], manifest: defaultManifest), generator: movedGenerator, current: { .importedOccurrence(moved) }), .moved))
        #expect(movedGenerator.calls == 0)

        let trip = try unreviewedTrip()
        let preflightGenerator = Generator(values: .init(title: "x", location: nil, notes: []))
        #expect(isUnavailable(await prepare(record: .tripSegment(trip), fields: [.title], manifest: defaultManifest, consent: originalConsent, generator: preflightGenerator, current: { .tripSegment(trip) }), .unreviewedSchedule))
        #expect(preflightGenerator.calls == 0)
    }

    @Test func aRecordThatChangesDuringGenerationCannotReachReview() async {
        let original = draft()
        let changed = draft(reviewedVersion: 2)
        let resolver = CurrentRecordSequence([original, changed])
        let generator = Generator(values: .init(title: "Pack charger", location: nil, notes: []))

        let result = await prepare(
            record: original,
            fields: [.title],
            manifest: defaultManifest,
            consent: consent(for: original, fields: [.title], manifest: defaultManifest),
            generator: generator,
            current: { resolver.next() }
        )

        #expect(isUnavailable(result, .changed))
        #expect(resolver.calls == 2)
        #expect(generator.calls == 1)
    }

    private var now: Date { Date(timeIntervalSince1970: 1_800_000_000) }
    private var defaultManifest: OnDeviceAssistantTaskManifest { .selectedItemV1 }

    private func isConsentUnavailable(_ result: OnDeviceAssistantSelectedItemReviewCoordinator.Result) -> Bool {
        if case .consentUnavailable = result { return true }
        return false
    }

    private func isFallback(_ result: OnDeviceAssistantSelectedItemReviewCoordinator.Result, _ expected: OnDeviceAssistantManualFallbackReason) -> Bool {
        if case let .manualFallback(actual) = result { return actual == expected }
        return false
    }

    private func isUnavailable(_ result: OnDeviceAssistantSelectedItemReviewCoordinator.Result, _ expected: AssistantExactTargetUnavailableReason) -> Bool {
        if case let .unavailable(actual) = result { return actual == expected }
        return false
    }

    private func prepare(record: AssistantExactTargetRecord, fields: [AssistantProposalFieldName], manifest: OnDeviceAssistantTaskManifest, consent: AssistantLocalConsentReceipt, generator: Generator, current: @escaping () -> AssistantExactTargetRecord?) async -> OnDeviceAssistantSelectedItemReviewCoordinator.Result {
        await OnDeviceAssistantSelectedItemReviewCoordinator.prepareReview(for: record, requestID: requestID, includedFields: fields, manifest: manifest, consentReceipt: consent, generator: generator, resolveCurrentRecord: current)
    }

    private func localPreview(for record: AssistantExactTargetRecord, fields: [AssistantProposalFieldName], manifest: OnDeviceAssistantTaskManifest) -> AssistantLocalRequestPreview {
        switch AssistantExactTargetAdapter.makeOnDeviceSelectedItemInput(record: record, requestID: requestID, task: .analyzeSelectedItem, includedFieldNames: fields, manifest: manifest) {
        case let .success(input): return input.localPreview
        case let .failure(reason): fatalError("Unexpected input failure: \(reason)")
        }
    }

    private func consent(for record: AssistantExactTargetRecord, fields: [AssistantProposalFieldName], manifest: OnDeviceAssistantTaskManifest) -> AssistantLocalConsentReceipt {
        .init(receiptID: UUID(), preview: localPreview(for: record, fields: fields, manifest: manifest), decision: .consented, decidedAt: .now)
    }

    private func draft(reviewedVersion: Int = 1) -> AssistantExactTargetRecord {
        .uncommittedDraft(.init(id: UUID(uuidString: "10000000-0000-0000-0000-000000000002")!, reviewedVersion: reviewedVersion, selectedContent: "Pack charger", availableFields: [.title]))
    }

    private func importedOccurrence(start: Date) -> ActivityOccurrence {
        ActivityOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: start), childName: "Maya", emoji: "✈️", color: .lavender, title: "Same title", start: start, end: start.addingTimeInterval(3_600), locationName: "ORD", locationAddress: nil, packingItems: [], notes: ["PRIVATE"], sourceCalendarTitle: "Travel")
    }

    private func unreviewedTrip() throws -> TripSegment {
        let prepared = ManualTravelIntakeReview.prepare(selectedText: "United\nFlight UA 661\nORD -> EWR", sourceURLText: "", selectedDay: now, now: now)
        guard case let .ready(review) = prepared else { throw FixtureError.unavailable }
        let draft = try TripSegmentDraft(review: review, title: "Chicago to Newark", startInstant: now, endInstant: now.addingTimeInterval(7_200), startTimeZoneIdentifier: "America/Chicago", endTimeZoneIdentifier: "America/New_York", reviewedStartWallTime: "2027-01-01 09:00", reviewedEndWallTime: "2027-01-01 12:00")
        let trip = TripSegment(id: UUID(uuidString: "10000000-0000-0000-0000-000000000003")!, tripID: UUID(uuidString: "10000000-0000-0000-0000-000000000004")!, draft: draft, sourceReferenceID: UUID(uuidString: "10000000-0000-0000-0000-000000000005")!, createdAt: now, updatedAt: now)
        trip.scheduleResolutionRaw = "unresolved"
        return trip
    }

    private final class Generator: OnDeviceAssistantSelectedItemGenerating {
        var calls = 0
        var inputs: [String] = []
        let readinessValue: OnDeviceAssistantSelectedItemReadiness
        let values: OnDeviceAssistantGeneratedValues?
        let error: Error?
        init(readiness: OnDeviceAssistantSelectedItemReadiness = .eligible, values: OnDeviceAssistantGeneratedValues) { readinessValue = readiness; self.values = values; error = nil }
        init(error: Error) { readinessValue = .eligible; values = nil; self.error = error }
        func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness { readinessValue }
        func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues { calls += 1; inputs.append(input.selectedText); if let error { throw error }; return values! }
    }

    private final class CurrentRecordSequence {
        private var records: [AssistantExactTargetRecord?]
        private(set) var calls = 0

        init(_ records: [AssistantExactTargetRecord?]) {
            self.records = records
        }

        func next() -> AssistantExactTargetRecord? {
            defer { calls += 1 }
            guard calls < records.count else { return records.last ?? nil }
            return records[calls]
        }
    }

    private enum FixtureError: Error { case unavailable }
}
