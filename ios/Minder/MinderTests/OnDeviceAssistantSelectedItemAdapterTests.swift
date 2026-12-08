import Foundation
import Testing
@testable import Minder

@MainActor
struct OnDeviceAssistantSelectedItemAdapterTests {
    @Test func eligibleExactItemProducesAValidatedTypedTrustedDayProposal() async throws {
        let input = try makeInput(id: uuid("11111111-1111-1111-1111-111111111111"))
        let generator = FakeSelectedItemGenerator(
            readiness: .eligible,
            values: .init(title: "School pickup", location: "North entrance", notes: ["Bring the blue folder"])
        )
        var ids = [uuid("22222222-2222-2222-2222-222222222222"), uuid("33333333-3333-3333-3333-333333333333")]
        let result = await OnDeviceAssistantSelectedItemAdapter.analyze(
            input: input,
            generator: generator,
            now: Date(timeIntervalSinceReferenceDate: 100),
            makeUUID: { ids.removeFirst() }
        )

        guard case let .proposal(proposal) = result else {
            Issue.record("Expected a proposal from an eligible on-device model.")
            return
        }
        #expect(generator.callCount == 1)
        #expect(proposal.manifest == .selectedItemV1)
        #expect(proposal.fixtureProposal.target == input.localPreview.target)
        #expect(proposal.candidate.exactTargets == [.init(kind: .calendarEvent, opaqueID: "test|11111111-1111-1111-1111-111111111111|2778307200")])
        #expect(proposal.reviewProposal.exactTargets == proposal.candidate.exactTargets)
        #expect(proposal.reviewProposal.generationKind == .onDeviceModel)
        #expect(proposal.reviewProposal.visibleEffect == .noChange)
        #expect(proposal.reviewProposal.scope == .exactTargetsOnly)
        #expect(proposal.reviewProposal.choices == [.edit, .dismiss, .cancel])
        try TrustedDayContractValidator.validate(proposal.reviewProposal)
    }

    @Test func importedActivityUsesMindersCanonicalOccurrenceKeyForBothTrustedDayTargets() async throws {
        let identity = ActivityIdentity(
            calendarIdentifier: "family-calendar",
            sourceEventIdentifier: "event-42",
            occurrenceStart: Date(timeIntervalSince1970: 1_800_007_201.6)
        )
        let activity = ActivityOccurrence(
            id: identity,
            childName: "Maya",
            emoji: "✈️",
            color: .lavender,
            title: "Flight",
            start: identity.occurrenceStart,
            end: identity.occurrenceStart.addingTimeInterval(3_600),
            locationName: "ORD",
            locationAddress: nil,
            packingItems: [],
            notes: ["Board at 8"],
            sourceCalendarTitle: "Travel"
        )
        let input = try AssistantExactTargetAdapter.makeOnDeviceSelectedItemInput(
            record: .importedOccurrence(activity),
            requestID: uuid("66666666-6666-6666-6666-666666666666"),
            task: .analyzeSelectedItem,
            includedFieldNames: [.title, .location, .notes]
        ).get()
        let generator = FakeSelectedItemGenerator(readiness: .eligible, values: .init(title: "Flight", location: "ORD", notes: []))
        let result = await OnDeviceAssistantSelectedItemAdapter.analyze(input: input, generator: generator)

        guard case let .proposal(proposal) = result else {
            Issue.record("Expected an imported activity proposal.")
            return
        }
        let expected = ExactTargetIdentity(kind: .calendarEvent, opaqueID: activity.id.occurrenceKey)
        #expect(proposal.candidate.exactTargets == [expected])
        #expect(proposal.reviewProposal.exactTargets == [expected])
    }

    @Test func everyUnavailableModelStateFallsBackWithoutGeneration() async throws {
        let input = try makeInput()
        let cases: [(OnDeviceAssistantSelectedItemReadiness, OnDeviceAssistantManualFallbackReason)] = [
            (.modelNotReady(message: "not ready"), .modelNotReady(message: "not ready")),
            (.unsupportedDevice(message: "device"), .unsupportedDevice(message: "device")),
            (.unsupportedRegion(message: "region"), .unsupportedRegion(message: "region")),
        ]

        for (readiness, expected) in cases {
            let generator = FakeSelectedItemGenerator(readiness: readiness, values: .init(title: "ignored", location: nil, notes: []))
            let result = await OnDeviceAssistantSelectedItemAdapter.analyze(input: input, generator: generator)
            #expect(result == .manualFallback(expected))
            #expect(generator.callCount == 0)
        }
    }

    @Test func contextLimitAndMalformedInputUseManualFallbackWithoutGeneration() async throws {
        let normal = try makeInput()
        let tinyManifest = OnDeviceAssistantTaskManifest(
            identifier: "test.limit",
            version: "1",
            maximumInputBytes: 4,
            allowedFields: [.title, .location, .notes],
            instructions: "test"
        )
        let limited = OnDeviceAssistantSelectedItemInput(
            exactPreview: normal.exactPreview,
            localPreview: normal.localPreview,
            selectedText: normal.selectedText,
            manifest: tinyManifest
        )
        let generator = FakeSelectedItemGenerator(readiness: .eligible, values: .init(title: "ignored", location: nil, notes: []))
        #expect(OnDeviceAssistantSelectedItemAdapter.preflight(input: limited, generator: generator) == .manualFallback(.contextLimit(limit: 4)))
        #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: limited, generator: generator) == .manualFallback(.contextLimit(limit: 4)))

        let malformed = OnDeviceAssistantSelectedItemInput(
            exactPreview: normal.exactPreview,
            localPreview: normal.localPreview,
            selectedText: "different length",
            manifest: .selectedItemV1
        )
        #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: malformed, generator: generator) == .manualFallback(.invalidOutput))
        #expect(generator.callCount == 0)
    }

    @Test func sameLengthOrRestructuredPayloadCannotReachReadiness() async throws {
        let input = try makeInput()
        let generator = FakeSelectedItemGenerator(readiness: .eligible, values: .init(title: "ignored", location: nil, notes: []))
        let sameLength = String(repeating: "x", count: input.selectedText.utf8.count)
        let substituted = OnDeviceAssistantSelectedItemInput(exactPreview: input.exactPreview, localPreview: input.localPreview, selectedText: sameLength, manifest: input.manifest)
        let restructured = OnDeviceAssistantSelectedItemInput(exactPreview: input.exactPreview, localPreview: input.localPreview, selectedText: input.selectedText.reversed().map(String.init).joined(), manifest: input.manifest)
        #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: substituted, generator: generator) == .manualFallback(.invalidOutput))
        #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: restructured, generator: generator) == .manualFallback(.invalidOutput))
        #expect(generator.callCount == 0)
    }

    @Test func refusalTimeoutAndInvalidOutputAreAllManualFallbacks() async throws {
        let input = try makeInput()
        let cases: [(OnDeviceAssistantSelectedItemGenerationError, OnDeviceAssistantManualFallbackReason)] = [
            (.refused, .refusal),
            (.timedOut, .timeout),
            (.invalidOutput, .invalidOutput),
        ]

        for (error, expected) in cases {
            let generator = FakeSelectedItemGenerator(readiness: .eligible, error: error)
            #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: input, generator: generator) == .manualFallback(expected))
            #expect(generator.callCount == 1)
        }

        let empty = FakeSelectedItemGenerator(readiness: .eligible, values: .init(title: nil, location: nil, notes: []))
        #expect(await OnDeviceAssistantSelectedItemAdapter.analyze(input: input, generator: empty) == .manualFallback(.invalidOutput))
    }

    @Test func cancellationDoesNotCreateAProposalOrRetainTheRequest() async throws {
        let input = try makeInput()
        let generator = SuspendedSelectedItemGenerator()
        let task = Task { await OnDeviceAssistantSelectedItemAdapter.analyze(input: input, generator: generator) }
        try await Task.sleep(for: .milliseconds(25))
        task.cancel()
        #expect(await task.value == .manualFallback(.cancelled))
        #expect(generator.callCount == 1)
    }

    @Test func eachRunBindsToItsOwnExactItemWithNoCrossItemState() async throws {
        let first = try makeInput(id: uuid("44444444-4444-4444-4444-444444444444"), text: "First exact item")
        let second = try makeInput(id: uuid("55555555-5555-5555-5555-555555555555"), text: "Second exact item")
        let generator = FakeSelectedItemGenerator(readiness: .eligible, values: .init(title: "Proposal", location: nil, notes: []))

        let firstResult = await OnDeviceAssistantSelectedItemAdapter.analyze(input: first, generator: generator)
        let secondResult = await OnDeviceAssistantSelectedItemAdapter.analyze(input: second, generator: generator)
        guard case let .proposal(firstProposal) = firstResult,
              case let .proposal(secondProposal) = secondResult else {
            Issue.record("Expected independently bound proposals.")
            return
        }
        #expect(generator.seenRequestIDs == [first.localPreview.requestID, second.localPreview.requestID])
        #expect(firstProposal.reviewProposal.exactTargets != secondProposal.reviewProposal.exactTargets)
        #expect(firstProposal.reviewProposal.evidenceSignature != secondProposal.reviewProposal.evidenceSignature)
    }

    private func makeInput(
        id: UUID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
        text: String = "School pickup moved to 4:30. Meet at the north entrance. Bring the blue folder."
    ) throws -> OnDeviceAssistantSelectedItemInput {
        let start = Date(timeIntervalSinceReferenceDate: 1_800_000_000)
        let record = AssistantExactTargetRecord.importedOccurrence(.init(
            id: .init(calendarIdentifier: "test", sourceEventIdentifier: id.uuidString, occurrenceStart: start),
            childName: "Maya", emoji: "✈️", color: .lavender, title: text,
            start: start, end: start.addingTimeInterval(3_600), locationName: "North entrance",
            locationAddress: nil, packingItems: [], notes: ["Bring the blue folder"], sourceCalendarTitle: "Test"
        ))
        return try AssistantExactTargetAdapter.makeOnDeviceSelectedItemInput(
            record: record,
            requestID: uuid("99999999-9999-9999-9999-999999999999"),
            task: .analyzeSelectedItem,
            includedFieldNames: [.title, .location, .notes]
        ).get()
    }

    private func uuid(_ value: String) -> UUID {
        UUID(uuidString: value)!
    }
}

@MainActor
private final class FakeSelectedItemGenerator: OnDeviceAssistantSelectedItemGenerating {
    let readinessValue: OnDeviceAssistantSelectedItemReadiness
    let values: OnDeviceAssistantGeneratedValues?
    let error: OnDeviceAssistantSelectedItemGenerationError?
    private(set) var callCount = 0
    private(set) var seenRequestIDs: [UUID] = []

    init(
        readiness: OnDeviceAssistantSelectedItemReadiness,
        values: OnDeviceAssistantGeneratedValues? = nil,
        error: OnDeviceAssistantSelectedItemGenerationError? = nil
    ) {
        readinessValue = readiness
        self.values = values
        self.error = error
    }

    func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness {
        readinessValue
    }

    func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues {
        callCount += 1
        seenRequestIDs.append(input.localPreview.requestID)
        if let error { throw error }
        return values!
    }
}

@MainActor
private final class SuspendedSelectedItemGenerator: OnDeviceAssistantSelectedItemGenerating {
    private(set) var callCount = 0

    func readiness(for manifest: OnDeviceAssistantTaskManifest) -> OnDeviceAssistantSelectedItemReadiness { .eligible }

    func generateValues(for input: OnDeviceAssistantSelectedItemInput) async throws -> OnDeviceAssistantGeneratedValues {
        callCount += 1
        try await Task.sleep(for: .seconds(10))
        return .init(title: "Never returned", location: nil, notes: [])
    }
}
