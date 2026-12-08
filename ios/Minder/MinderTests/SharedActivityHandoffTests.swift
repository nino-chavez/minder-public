import Foundation
import SwiftData
import Testing
@testable import Minder

struct SharedActivityHandoffTests {
    private let context = ShareIntakeContext(localeIdentifier: "en_US", timeZoneIdentifier: "America/Chicago")

    @Test func advancingAResolvedShareReplacesContentInsideOnePresentedSheet() throws {
        let firstID = UUID(uuidString: "49D58991-153A-4118-8CC8-B7A5E17F3941")!
        let secondID = UUID(uuidString: "1C7493B8-F703-45A2-BE9F-7D76291531F0")!
        let first = SharedActivityIncomingContext(envelope: envelope(
            try ShareIntakeParser.parse(.plainText("School pickup"), context: context),
            id: firstID
        ))
        let second = SharedActivityIncomingContext(envelope: envelope(
            try ShareIntakeParser.parse(.plainText("Dentist form"), context: context),
            id: secondID
        ))
        var presentation = ActivityEditorPresentationState()

        presentation.present(.shared(first))
        presentation.advance(to: second)

        #expect(presentation.isPresented)
        #expect(presentation.route?.id == "shared:\(secondID.uuidString)")
    }

    @Test func closingASharedReviewEndsTheSheetUntilAnExplicitLaterPresentation() throws {
        let first = SharedActivityIncomingContext(envelope: envelope(
            try ShareIntakeParser.parse(.plainText("School pickup"), context: context)
        ))
        let second = SharedActivityIncomingContext(envelope: envelope(
            try ShareIntakeParser.parse(.plainText("Dentist form"), context: context)
        ))
        var presentation = ActivityEditorPresentationState()

        presentation.present(.shared(first))
        presentation.dismiss()

        #expect(!presentation.isPresented)
        #expect(presentation.route == nil)

        presentation.present(.shared(second))
        #expect(presentation.isPresented)
        #expect(presentation.route?.id == "shared:\(second.id.uuidString)")
    }

    @Test func exactSharedValuesPrefillOnlyExplicitFieldsAndMarkDefaultEndForReview() throws {
        let source = "2026-08-25 15:30\nLocation: North Gate\nPeople: Maya, Jordan\nNotes: Bring backpack\nhttps://example.com/pickup"
        let pending = try ShareIntakeParser.parse(.plainText(source), context: context)

        let envelope = envelope(pending)
        let mapped = SharedActivityIncomingContext(envelope: envelope)

        #expect(mapped.id == envelope.id)
        #expect(mapped.editorDraft.title.isEmpty)
        #expect(mapped.editorDraft.scheduleKind == .timed)
        #expect(mapped.editorDraft.start == pending.proposedTime?.date)
        #expect(mapped.editorDraft.end == pending.proposedTime?.date?.addingTimeInterval(3_600))
        #expect(mapped.editorDraft.locationName == "North Gate")
        #expect(mapped.editorDraft.people == ["Maya", "Jordan"])
        #expect(mapped.editorDraft.notes.contains("Bring backpack"))
        #expect(mapped.editorDraft.notes.contains("Shared selection: \(source)"))
        #expect(mapped.editorDraft.notes.contains("Shared source URL: https://example.com/pickup"))
        #expect(mapped.usesDefaultEndTime)
    }

    @Test func dateOnlySharedValuePrefillsAllDayWithoutInventingTime() throws {
        let pending = try ShareIntakeParser.parse(.plainText("2026-08-25"), context: context)

        let mapped = SharedActivityIncomingContext(envelope: envelope(pending))

        #expect(mapped.editorDraft.title.isEmpty)
        #expect(mapped.editorDraft.scheduleKind == .allDay)
        #expect(mapped.editorDraft.start != nil)
        #expect(mapped.editorDraft.end == mapped.editorDraft.start?.addingTimeInterval(24 * 60 * 60))
        #expect(!mapped.usesDefaultEndTime)
    }

    @Test func ambiguousOrAbsentTimeStaysUnscheduledRatherThanUsingEditorDefaultTime() throws {
        let ambiguous = try ShareIntakeParser.parse(.plainText("Tomorrow after school"), context: context)
        let missing = try ShareIntakeParser.parse(.plainText("Bring water"), context: context)

        let ambiguousMapped = SharedActivityIncomingContext(envelope: envelope(ambiguous))
        let missingMapped = SharedActivityIncomingContext(envelope: envelope(missing))

        #expect(ambiguousMapped.editorDraft.scheduleKind == .unscheduled)
        #expect(ambiguousMapped.editorDraft.start == nil)
        #expect(ambiguousMapped.editorDraft.end == nil)
        #expect(ambiguousMapped.uncertaintyDescriptions.contains(where: { $0.contains("ambiguous") }))
        #expect(missingMapped.editorDraft.scheduleKind == .unscheduled)
        #expect(missingMapped.editorDraft.start == nil)
        #expect(missingMapped.editorDraft.end == nil)
        #expect(missingMapped.uncertaintyDescriptions.contains(where: { $0.contains("No time") }))
    }

    @Test func deferredImageShareRetainsLocalOCRProvenanceAndWarningsForHostReview() throws {
        let pending = try ShareIntakeParser.parse(
            .plainText("Dentist\n2026-08-25 14:30\nLocation: North Field"),
            context: context
        ).attaching(adapterMetadata: .init(
            adapterKind: "Vision text recognition",
            isOnDevice: true,
            originalContentRetained: false,
            declaredTypeIdentifier: "public.png",
            recognitionStatus: "recognizedWithLowConfidence",
            lowestRecognitionConfidence: 0.42,
            sourceDescription: "Image text was recognized on this device. The original image was not retained.",
            uncertaintyDescriptions: ["Image text may contain recognition errors", "some image text had low recognition confidence"]
        ))

        let mapped = SharedActivityIncomingContext(envelope: envelope(pending))

        #expect(mapped.adapterMetadata?.adapterKind == "Vision text recognition")
        #expect(mapped.adapterMetadata?.isOnDevice == true)
        #expect(mapped.adapterMetadata?.originalContentRetained == false)
        #expect(mapped.editorDraft.notes.contains("Shared extraction: Image text was recognized on this device. The original image was not retained."))
        #expect(mapped.uncertaintyDescriptions.contains("Image text may contain recognition errors"))
        #expect(mapped.uncertaintyDescriptions.contains("some image text had low recognition confidence"))
    }

    @Test func travelReviewUsesReadableTitleFactsAndExactSharedSourceAction() throws {
        let sourceURL = try #require(URL(string: "https://travel.example.com/booking/42"))
        let pending = try ShareIntakeParser.parse(.plainText("""
        American Airlines
        Flight AA 4321
        ORD → EWR
        Aug 26, 2026 1:15 PM - Aug 26, 2026 4:39 PM
        Confirmation: ZZTEST
        https://travel.example.com/booking/42
        """), context: context)

        let mapped = SharedActivityIncomingContext(envelope: envelope(pending))

        #expect(mapped.editorDraft.title == "AA 4321 · ORD → EWR")
        #expect(mapped.editorDraft.notes.contains("Flight: AA 4321"))
        #expect(mapped.editorDraft.notes.contains("Route: ORD → EWR"))
        #expect(mapped.editorDraft.notes.contains("Confirmation: ZZTEST"))
        #expect(!mapped.editorDraft.notes.contains(where: { $0.hasPrefix("Shared selection:") }))
        #expect(TravelIntakePresentation.savedSourceAction(in: mapped.editorDraft.notes)?.url == sourceURL)
        #expect(TravelIntakePresentation.savedSourceAction(in: mapped.editorDraft.notes)?.label == "Open source")
    }

    @MainActor
    @Test func finalizedTravelCommandSavesReviewedFactsAndSafeActionWithoutConfirmationText() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let modelContext = ModelContext(try activityContainer())
        let selectedText = """
        American Airlines
        Flight AA 4321
        ORD → EWR
        Aug 26, 2026 1:15 PM - Aug 26, 2026 4:39 PM
        Confirmation: ZZTEST
        https://travel.example.com/booking/42
        """
        let pending = try ShareIntakeParser.parse(.plainText(selectedText), context: context)
        let incoming = SharedActivityIncomingContext(envelope: envelope(pending))
        let command = ShareFinalizedActivityCommand(
            id: UUID(uuidString: "B0265619-F82A-4C11-B796-1A25FDCA4A79")!,
            title: incoming.editorDraft.title,
            scheduleKind: .unscheduled,
            start: nil,
            end: nil,
            location: incoming.editorDraft.locationName,
            people: incoming.editorDraft.people,
            notes: incoming.editorDraft.notes,
            source: pending
        )
        let store = ShareFinalizedActivityCommandStore(containerURL: directory)
        try store.enqueue(command)
        #expect(try store.load()?.rawSelection.isEmpty == true)
        #expect(try store.load()?.retainsRawSelection == false)

        let saved = try #require(SharedActivityFinalizedImporter(containerURL: directory)
            .ingestPendingCommands(in: modelContext).first)

        #expect(saved.title == "AA 4321 · ORD → EWR")
        #expect(saved.notes.contains("Flight: AA 4321"))
        #expect(saved.notes.contains("Shared source URL: https://travel.example.com/booking/42"))
        #expect(!saved.notes.contains(where: { $0.hasPrefix("Shared selection:") }))
        #expect(!saved.notes.contains(selectedText))
        #expect(TravelIntakePresentation.savedSourceAction(in: saved.notes)?.label == "Open source")
    }

    @Test func implementationOnlyProviderEntriesAndUnsupportedProvidersHaveNoGeneratedAction() throws {
        let american = try #require(TravelIntakeParser.parse(text: "American Airlines\nAA 4321\nORD -> EWR", explicitSourceURL: nil))
        let united = try #require(TravelIntakeParser.parse(text: "United\nUA 661\nORD -> EWR", explicitSourceURL: nil))
        let hilton = try #require(TravelIntakeParser.parse(text: """
        Hilton
        Hotel: Harbor House
        Stay: Aug 26 - Aug 27
        Check-in: 3:00 PM
        """, explicitSourceURL: nil))

        let americanNotes = TravelIntakePresentation.notes(from: american, appendingTo: [])
        let unitedNotes = TravelIntakePresentation.notes(from: united, appendingTo: [])
        let hiltonNotes = TravelIntakePresentation.notes(from: hilton, appendingTo: [])

        #expect(TravelIntakePresentation.savedSourceAction(in: americanNotes) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: unitedNotes) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: hiltonNotes) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: ["Provider: Gmail"]) == nil)
    }

    @Test func malformedOrUnsafeSavedSourceActionsAreSuppressed() {
        #expect(TravelIntakePresentation.savedSourceAction(in: ["Shared source URL: javascript:alert(1)"]) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: ["Shared source URL: mailto:test@example.com"]) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: ["Shared source URL: http://example.com/trip"]) == nil)
        #expect(TravelIntakePresentation.savedSourceAction(in: ["Minder source action URL: https://example.com/unknown"]) == nil)
    }

    @MainActor
    @Test func finalizedCommandsCreateOneMinderActivityAndRetriesDoNotDuplicateIt() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try activityContainer()
        let modelContext = ModelContext(container)
        let source = try ShareIntakeParser.parse(
            .plainText("School pickup\n2026-08-25 15:30\nLocation: North Gate"),
            context: context
        )
        let command = ShareFinalizedActivityCommand(
            id: UUID(uuidString: "A0F5CE2E-BE8D-44D9-80E2-1904B88B798B")!,
            title: "School pickup",
            scheduleKind: .timed,
            start: source.proposedTime?.date,
            end: source.proposedTime?.date?.addingTimeInterval(3_600),
            location: "North Gate",
            people: ["Maya"],
            notes: ["Bring backpack"],
            source: source
        )
        let store = ShareFinalizedActivityCommandStore(containerURL: directory)
        try store.enqueue(command)
        let importer = SharedActivityFinalizedImporter(containerURL: directory)

        let first = try importer.ingestPendingCommands(in: modelContext)
        let second = try importer.ingestPendingCommands(in: modelContext)
        let activities = try modelContext.fetch(FetchDescriptor<MinderActivity>())

        #expect(first.map(\.id) == [command.id])
        #expect(second.isEmpty)
        #expect(activities.count == 1)
        #expect(activities.first?.id == command.id)
        #expect(activities.first?.title == "School pickup")
        #expect(activities.first?.notes.contains("Shared selection: \(source.rawSelection)") == true)
    }

    @MainActor
    @Test func retryAfterSavedCommandCouldNotBeAcknowledgedRemovesItWithoutDuplicating() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let container = try activityContainer()
        let modelContext = ModelContext(container)
        let source = try ShareIntakeParser.parse(.plainText("Call the dentist"), context: context)
        let command = ShareFinalizedActivityCommand(
            id: UUID(uuidString: "DAD1CE17-BCCC-4E2C-8432-3C119D8B231D")!,
            title: "Call the dentist",
            scheduleKind: .unscheduled,
            start: nil,
            end: nil,
            location: "",
            people: [],
            notes: [],
            source: source
        )
        let store = ShareFinalizedActivityCommandStore(containerURL: directory)
        try store.enqueue(command)

        // Simulate an interruption after the host's SwiftData save and before
        // it could acknowledge the App Group command by deleting its file.
        modelContext.insert(MinderActivity(id: command.id, title: command.title, createdAt: command.createdAt))
        try modelContext.save()

        let retried = try SharedActivityFinalizedImporter(containerURL: directory).ingestPendingCommands(in: modelContext)
        let activities = try modelContext.fetch(FetchDescriptor<MinderActivity>())

        #expect(retried.map(\.id) == [command.id])
        #expect(activities.filter { $0.id == command.id }.count == 1)
        #expect(try store.load() == nil)
    }

    private func envelope(_ draft: SharePendingDraft, id: UUID = UUID()) -> SharePendingDraftEnvelope {
        SharePendingDraftEnvelope(
            id: id,
            version: SharePendingDraftEnvelope.currentVersion,
            createdAt: Date(timeIntervalSince1970: 1_787_313_600),
            expiresAt: .distantFuture,
            draft: draft
        )
    }

    @MainActor
    private func activityContainer() throws -> ModelContainer {
        let schema = Schema([MinderActivity.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func temporaryDirectory() throws -> URL {
        let directory = URL.temporaryDirectory.appending(path: "SharedActivityHandoffTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
