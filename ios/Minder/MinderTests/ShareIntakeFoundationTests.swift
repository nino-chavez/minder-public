import Foundation
import Testing
@testable import Minder

struct ShareIntakeFoundationTests {
    private let context = ShareIntakeContext(
        localeIdentifier: "en_US",
        timeZoneIdentifier: "America/Chicago",
        referenceDate: ISO8601DateFormatter().date(from: "2026-08-22T17:00:00Z")
    )

    @Test func textSelectionPreservesRawInputAndOnlyExtractsExplicitLabeledFields() throws {
        let text = "Meet-up\n2026-08-25 14:30\nLocation: North Field\nPeople: Jordan, Casey\nNotes: Bring water"
        let draft = try ShareIntakeParser.parse(.plainText(text), context: context)

        #expect(draft.rawSelection == text)
        #expect(draft.location == "North Field")
        #expect(draft.people == ["Jordan", "Casey"])
        #expect(draft.notes == ["Bring water"])
        #expect(draft.proposedTime?.precision == .exact)
        #expect(draft.uncertainties.isEmpty)
    }

    @Test func URLSelectionRetainsSourceWithoutFetchingOrInventingDetails() throws {
        let url = try #require(URL(string: "https://example.com/event?ref=share"))
        let draft = try ShareIntakeParser.parse(.url(url), context: context)

        #expect(draft.rawSelection == url.absoluteString)
        #expect(draft.sourceURL == url)
        #expect(draft.location == nil)
        #expect(draft.people.isEmpty)
        #expect(draft.notes.isEmpty)
        #expect(draft.proposedTime == nil)
        #expect(draft.uncertainties.contains(.noTimeProvided))
        #expect(draft.uncertainties.contains(.noLocationDetected))
    }

    @Test func dateOnlyAndAmbiguousDatesRemainHonest() throws {
        let dateOnly = try ShareIntakeParser.parse(.plainText("2026-08-25"), context: context)
        let ambiguous = try ShareIntakeParser.parse(.plainText("Tomorrow after school"), context: context)
        let missing = try ShareIntakeParser.parse(.plainText("Bring water"), context: context)

        #expect(dateOnly.proposedTime?.precision == .dateOnly)
        #expect(dateOnly.proposedTime?.date == nil)
        #expect(ambiguous.proposedTime?.precision == .ambiguous)
        #expect(ambiguous.uncertainties.contains(.ambiguousTimePhrase))
        #expect(missing.proposedTime == nil)
        #expect(missing.uncertainties.contains(.noTimeProvided))
    }

    @Test func appointmentReminderExtractsNaturalDateDurationAndNamedPlace() throws {
        let text = "Appointment Reminder: 60 min Thai Deep Tissue Massage on Friday, August 21 at 4:45 pm at Kae's Thai Massage. Replies will not be received - automated message."

        let draft = try ShareIntakeParser.parse(.plainText(text), context: context)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: context.timeZoneIdentifier))
        let date = try #require(draft.proposedTime?.date)
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)

        #expect(draft.proposedTime?.precision == .exact)
        #expect(components.year == 2026)
        #expect(components.month == 8)
        #expect(components.day == 21)
        #expect(components.hour == 16)
        #expect(components.minute == 45)
        #expect(draft.proposedDurationMinutes == 60)
        #expect(draft.location == "Kae's Thai Massage")
        #expect(ShareIntakePresentation.proposedTitle(for: draft) == "Thai Deep Tissue Massage")
        #expect(!draft.uncertainties.contains(.noTimeProvided))
        #expect(!draft.uncertainties.contains(.noLocationDetected))
        #expect(draft.uncertainties.contains(.inferredLocationPhrase))
        #expect(draft.uncertainties.contains(.inferredYear))
    }

    @Test func appointmentBlockBeatsLaterSMSHeaderAndKeepsDottedVenue() throws {
        let text = "SMS header Fri, Aug 21 at 8:00 PM\nAppointment Reminder: 45 min Checkup on Friday, August 21 at 9:00 am at St. Joseph Clinic. Replies will not be received - automated message."
        let draft = try ShareIntakeParser.parse(.plainText(text), context: context)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: context.timeZoneIdentifier))
        let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: try #require(draft.proposedTime?.date))

        #expect(components == DateComponents(year: 2026, month: 8, day: 21, hour: 9, minute: 0))
        #expect(draft.proposedDurationMinutes == 45)
        #expect(draft.location == "St. Joseph Clinic")
        #expect(ShareIntakePresentation.proposedTitle(for: draft) == "Checkup")
    }

    @Test func yearlessDateUsesInjectedReferenceDateRatherThanProcessClock() throws {
        let text = "Appointment Reminder: Visit on August 21 at 4:45 pm at North Clinic."
        let context2026 = context
        let context2027 = ShareIntakeContext(
            localeIdentifier: "en_US",
            timeZoneIdentifier: "America/Chicago",
            referenceDate: ISO8601DateFormatter().date(from: "2027-08-22T17:00:00Z")
        )
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: context.timeZoneIdentifier))

        let first = try #require(ShareIntakeParser.parse(.plainText(text), context: context2026).proposedTime?.date)
        let second = try #require(ShareIntakeParser.parse(.plainText(text), context: context2027).proposedTime?.date)
        #expect(calendar.component(.year, from: first) == 2026)
        #expect(calendar.component(.year, from: second) == 2027)
    }

    @Test func unsupportedAndOversizeSelectionsAreRejected() throws {
        let unsupportedURL = try #require(URL(string: "mailto:hello@example.com"))
        #expect(throws: ShareIntakeError.unsupportedURL) {
            try ShareIntakeParser.parse(.url(unsupportedURL), context: context)
        }
        #expect(throws: ShareIntakeError.payloadTooLarge) {
            try ShareIntakeParser.parse(.plainText(String(repeating: "x", count: ShareIntakeLimits.maximumSelectionBytes + 1)), context: context)
        }

        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let oversizedDraft = SharePendingDraft(
            rawSelection: String(repeating: "x", count: ShareIntakeLimits.maximumEnvelopeBytes),
            proposedTime: nil,
            location: nil,
            people: [],
            notes: [],
            sourceURL: nil,
            context: context,
            uncertainties: [.noTimeProvided]
        )
        #expect(throws: SharePendingDraftStore.StoreError.envelopeTooLarge) {
            try SharePendingDraftStore(containerURL: directory).enqueue(oversizedDraft)
        }
    }

    @Test func queueRetainsTwoSharesAndConsumesFIFOOnlyOnce() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharePendingDraftStore(containerURL: directory)
        let first = try draft("first")
        let second = try draft("second")
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        _ = try store.enqueue(first, now: now)
        _ = try store.enqueue(second, now: now.addingTimeInterval(1))
        #expect(try store.load(now: now)?.draft == first)
        #expect(try store.consume(now: now)?.draft == first)
        #expect(try store.consume(now: now)?.draft == second)
        #expect(try store.consume(now: now) == nil)
    }

    @Test func explicitReviewLaterDraftRemainsAfterTransientSharesExpire() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharePendingDraftStore(containerURL: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let explicitReview = try store.enqueue(try draft("keep until reviewed"), now: now, lifetime: nil)
        _ = try store.enqueue(try draft("transient"), now: now, lifetime: 60 * 60 * 24)

        let afterTwentyFiveHours = now.addingTimeInterval(60 * 60 * 25)
        #expect(try store.load(now: afterTwentyFiveHours)?.id == explicitReview.id)
        #expect(try store.consume(id: explicitReview.id, now: afterTwentyFiveHours)?.id == explicitReview.id)
        #expect(try store.load(now: afterTwentyFiveHours) == nil)
    }

    @Test func exactIDConsumptionRemovesOnlyTheResolvedEnvelope() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharePendingDraftStore(containerURL: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = try store.enqueue(try draft("first"), now: now)
        let second = try store.enqueue(try draft("second"), now: now.addingTimeInterval(1))

        #expect(try store.consume(id: second.id, now: now)?.id == second.id)
        #expect(try store.consume(id: UUID(), now: now) == nil)
        #expect(try store.load(now: now)?.id == first.id)
        #expect(try store.consume(now: now)?.id == first.id)
        #expect(try store.consume(now: now) == nil)
    }

    @Test func peekSkipsSessionExclusionsWithoutRemovingOrReorderingQueue() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharePendingDraftStore(containerURL: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let first = try store.enqueue(try draft("first"), now: now)
        let second = try store.enqueue(try draft("second"), now: now.addingTimeInterval(1))
        let third = try store.enqueue(try draft("third"), now: now.addingTimeInterval(2))

        #expect(try store.load(now: now)?.id == first.id)
        #expect(try store.peek(excluding: [first.id], now: now)?.id == second.id)
        #expect(try store.peek(excluding: [first.id, second.id], now: now)?.id == third.id)
        #expect(try store.peek(excluding: [first.id, second.id, third.id], now: now) == nil)

        // Peeking with exclusions changes only this lookup. Durable FIFO remains intact.
        #expect(try store.consume(now: now)?.id == first.id)
        #expect(try store.consume(now: now)?.id == second.id)
        #expect(try store.consume(now: now)?.id == third.id)
    }

    @Test func attributedTextIsIncludedOnceAlongsideProviderValues() throws {
        let url = try #require(URL(string: "https://example.com/event"))
        let providerValues: [ShareIntakeSelection] = [.plainText("Subject"), .url(url)]

        #expect(
            ShareIntakeSelectionMerge.includingAttributedText("Body", in: providerValues)
                == [.plainText("Subject"), .url(url), .plainText("Body")]
        )
        #expect(
            ShareIntakeSelectionMerge.includingAttributedText("  Subject\n", in: providerValues)
                == providerValues
        )
        #expect(ShareIntakeSelectionMerge.includingAttributedText(nil, in: providerValues) == providerValues)
    }

    @Test func legacyPendingDraftJSONDecodesWithoutAdapterMetadata() throws {
        let currentDraft = try ShareIntakeParser.parse(
            .plainText("2026-08-25\nLocation: North Gate"),
            context: context
        )
        let legacy = LegacyPendingDraft(from: currentDraft)

        let decoded = try JSONDecoder().decode(SharePendingDraft.self, from: JSONEncoder().encode(legacy))

        #expect(decoded.rawSelection == currentDraft.rawSelection)
        #expect(decoded.proposedTime == currentDraft.proposedTime)
        #expect(decoded.adapterMetadata == nil)
    }

    @Test func finalizedCommandQueuePersistsOnlyTheExplicitlyCompletedDraft() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = try ShareIntakeParser.parse(
            .plainText("School pickup\n2026-08-25 15:30\nLocation: North Gate"),
            context: context
        )
        let command = ShareFinalizedActivityCommand(
            id: UUID(uuidString: "7E8AE3ED-A5F3-4A52-89CC-96D0F526F4ED")!,
            createdAt: Date(timeIntervalSince1970: 1_800_000_000),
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
        #expect(try store.load() == command)
        #expect(try store.consume(id: command.id))
        #expect(try store.load() == nil)
    }

    @Test func presentationSuggestsOnlyAnExplicitFirstPlainLineAsTitle() throws {
        let draft = try ShareIntakeParser.parse(
            .plainText("School pickup\n2026-08-25 15:30\nLocation: North Gate"),
            context: context
        )
        let linkOnly = try ShareIntakeParser.parse(.plainText("https://example.com/event"), context: context)

        #expect(ShareIntakePresentation.proposedTitle(for: draft) == "School pickup")
        #expect(ShareIntakePresentation.proposedTitle(for: linkOnly).isEmpty)
    }

    @Test func expiredAndMalformedItemsDoNotBlockWhileFutureVersionsAreRetained() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SharePendingDraftStore(containerURL: directory)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        _ = try store.enqueue(try draft("expired"), now: now, lifetime: 1)
        try FileManager.default.createDirectory(at: store.queueDirectoryURL, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.queueDirectoryURL.appending(path: "malformed.json"))
        let future = SharePendingDraftEnvelope(
            id: UUID(),
            version: 2,
            createdAt: now,
            expiresAt: now.addingTimeInterval(100),
            draft: try draft("future")
        )
        try JSONEncoder().encode(future).write(to: store.queueDirectoryURL.appending(path: "future.json"))
        _ = try store.enqueue(try draft("valid"), now: now.addingTimeInterval(2), lifetime: 100)

        #expect(try store.consume(now: now.addingTimeInterval(2))?.draft.rawSelection == "valid")
        #expect(try store.consume(now: now.addingTimeInterval(2)) == nil)
        let remaining = try FileManager.default.contentsOfDirectory(at: store.queueDirectoryURL, includingPropertiesForKeys: nil)
        #expect(remaining.map(\.lastPathComponent) == ["future.json"])
    }

    @Test func clearingShareDataRemovesPendingAndFinalizedQueues() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let pending = SharePendingDraftStore(containerURL: directory)
        let finalized = ShareFinalizedActivityCommandStore(containerURL: directory)
        let source = try draft("Call dentist")
        _ = try pending.enqueue(source, lifetime: nil)
        try finalized.enqueue(.init(
            id: UUID(), title: "Call dentist", scheduleKind: .unscheduled,
            start: nil, end: nil, location: "", people: [], notes: [], source: source
        ))

        try SharedActivityPendingLoader(containerURL: directory).clearAll()

        #expect(try pending.load() == nil)
        #expect(try finalized.load() == nil)
    }

    private func draft(_ raw: String) throws -> SharePendingDraft {
        try ShareIntakeParser.parse(.plainText(raw), context: context)
    }

    private func temporaryDirectory() throws -> URL {
        let directory = URL.temporaryDirectory.appending(path: "ShareIntakeFoundationTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}

private struct LegacyPendingDraft: Codable {
    let rawSelection: String
    let proposedTime: ShareProposedTime?
    let location: String?
    let people: [String]
    let notes: [String]
    let sourceURL: URL?
    let context: ShareIntakeContext
    let uncertainties: [ShareDraftUncertainty]

    init(from draft: SharePendingDraft) {
        rawSelection = draft.rawSelection
        proposedTime = draft.proposedTime
        location = draft.location
        people = draft.people
        notes = draft.notes
        sourceURL = draft.sourceURL
        context = draft.context
        uncertainties = draft.uncertainties
    }
}
