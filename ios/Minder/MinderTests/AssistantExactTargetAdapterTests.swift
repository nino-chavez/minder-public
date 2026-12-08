import Foundation
import Testing
@testable import Minder

@MainActor
struct AssistantExactTargetAdapterTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func everyConcreteRecordMapsToOneExactImmutableTarget() throws {
        let imported = importedOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: now))
        let activity = MinderActivity(id: uuid(2), title: "Same title", updatedAt: now)
        let trip = try tripSegment(id: uuid(3))
        let draft = AssistantUncommittedDraft(id: uuid(4), reviewedVersion: 7, selectedContent: "Same title")

        #expect(target(for: .importedOccurrence(imported)) == .importedActivity(imported.id))
        #expect(target(for: .minderActivity(activity)) == .minderActivity(activity.id))
        #expect(target(for: .tripSegment(trip)) == .tripSegment(trip.id))
        #expect(target(for: .uncommittedDraft(draft)) == .uncommittedDraft(draft.id))
    }

    @Test func sameTitleRecordCannotSubstituteForTheSelectedRecord() {
        let selected = MinderActivity(id: uuid(10), title: "Pick up Maya", updatedAt: now)
        let sameTitleElsewhere = MinderActivity(id: uuid(11), title: "Pick up Maya", updatedAt: now)
        let preview = ready(.minderActivity(selected), fields: [.title])

        #expect(AssistantExactTargetAdapter.validate(preview, against: .minderActivity(sameTitleElsewhere)) == .unavailable(.targetMismatch))
    }

    @Test func changedVersionOrEvidenceInvalidatesTheExactRequest() {
        let original = MinderActivity(id: uuid(20), title: "Pack bags", notes: ["Passport"], updatedAt: now)
        let preview = ready(.minderActivity(original), fields: [.title, .notes])
        let laterVersion = MinderActivity(id: original.id, title: "Pack bags", notes: ["Passport"], updatedAt: now.addingTimeInterval(1))
        let changedEvidence = MinderActivity(id: original.id, title: "Pack bags", notes: ["Passport", "Adapter"], updatedAt: now)

        #expect(AssistantExactTargetAdapter.validate(preview, against: .minderActivity(laterVersion)) == .unavailable(.changed))
        #expect(AssistantExactTargetAdapter.validate(preview, against: .minderActivity(changedEvidence)) == .unavailable(.changed))
    }

    @Test func deletedMovedAndUnreviewedTargetsFailClosedWithTypedReasons() throws {
        let imported = importedOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: now))
        let preview = ready(.importedOccurrence(imported), fields: [.title])
        let moved = importedOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: now.addingTimeInterval(3_600)))
        let trip = try tripSegment(id: uuid(30))
        trip.scheduleResolutionRaw = "unresolved"

        #expect(AssistantExactTargetAdapter.validate(preview, against: nil) == .unavailable(.deleted))
        #expect(AssistantExactTargetAdapter.validate(preview, against: .importedOccurrence(moved)) == .unavailable(.moved))
        #expect(AssistantExactTargetAdapter.preflight(record: .tripSegment(trip), task: .analyzeSelectedItem, includedFieldNames: [.title]) == .unavailable(.unreviewedSchedule))
    }

    @Test func includedAndExcludedFieldsAreExplicitAndUnsupportedFieldsDoNotSilentlyDrop() {
        let imported = importedOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: now))
        let preview = ready(.importedOccurrence(imported), fields: [.title, .location])

        #expect(preview.includedFieldNames == [.location, .title])
        #expect(preview.excludedFieldNames.contains(.people))
        #expect(preview.excludedFieldNames.contains(.reminders))
        #expect(AssistantExactTargetAdapter.preflight(record: .importedOccurrence(imported), task: .analyzeSelectedItem, includedFieldNames: [.title, .people]) == .unavailable(.unsupportedFields([.people])))
    }

    @Test func previewAndEncodingDoNotCarryRawSelectedContent() {
        let secret = "confirmation 12345 must not be retained"
        let draft = AssistantUncommittedDraft(id: uuid(40), reviewedVersion: 1, selectedContent: secret)
        let preview = ready(.uncommittedDraft(draft), fields: [.title])
        let encoded = String(decoding: try! JSONEncoder().encode(preview), as: UTF8.self)

        #expect(!encoded.contains(secret))
        #expect(!preview.contentFingerprint.value.contains(secret))
        #expect(preview.includedContentLength == secret.utf8.count)
    }

    @Test func oversizedSelectedContentCannotBecomeAPreview() {
        let oversized = String(repeating: "x", count: AssistantExactTargetAdapter.maximumSelectedContentLength + 1)
        let draft = AssistantUncommittedDraft(id: uuid(45), reviewedVersion: 1, selectedContent: oversized)

        #expect(AssistantExactTargetAdapter.preflight(record: .uncommittedDraft(draft), task: .analyzeSelectedItem, includedFieldNames: [.title]) == .unavailable(.selectedContentTooLong(limit: AssistantExactTargetAdapter.maximumSelectedContentLength)))
    }

    @Test func importedAndTripRemainProposalOnlyWhileUncommittedDraftKeepsReviewedSaveRoute() throws {
        let imported = importedOccurrence(id: .init(calendarIdentifier: "family", sourceEventIdentifier: "event-a", occurrenceStart: now))
        let trip = try tripSegment(id: uuid(50))
        let draft = AssistantUncommittedDraft(id: uuid(51), reviewedVersion: 1, selectedContent: "Save this")

        #expect(AssistantExactTargetAdapter.saveAuthority(for: target(for: .importedOccurrence(imported))) == .proposalOnly)
        #expect(AssistantExactTargetAdapter.saveAuthority(for: .minderActivity(uuid(54))) == .proposalOnly)
        #expect(AssistantExactTargetAdapter.saveAuthority(for: target(for: .tripSegment(trip))) == .proposalOnly)
        #expect(AssistantExactTargetAdapter.saveAuthority(for: target(for: .uncommittedDraft(draft))) == .reviewedSaveCreatesNewMinderActivity)
        #expect(ready(.uncommittedDraft(draft), fields: [.title]).saveAuthority == .reviewedSaveCreatesNewMinderActivity)
    }

    private func target(for record: AssistantExactTargetRecord) -> AssistantExactTargetIdentity {
        guard case let .ready(preview) = AssistantExactTargetAdapter.preflight(
            record: record,
            task: .analyzeSelectedItem,
            includedFieldNames: [.title]
        ) else {
            Issue.record("Expected an exact target preflight")
            return .intakeEnvelope(UUID())
        }
        return preview.target
    }

    private func ready(
        _ record: AssistantExactTargetRecord,
        fields: [AssistantProposalFieldName]
    ) -> AssistantExactTargetRequestPreview {
        guard case let .ready(preview) = AssistantExactTargetAdapter.preflight(
            record: record,
            requestID: uuid(99),
            task: .analyzeSelectedItem,
            includedFieldNames: fields
        ) else {
            Issue.record("Expected a valid exact target preflight")
            fatalError("Expected exact target preflight")
        }
        return preview
    }

    private func importedOccurrence(id: ActivityIdentity) -> ActivityOccurrence {
        ActivityOccurrence(
            id: id,
            childName: "Maya",
            emoji: "✈️",
            color: .lavender,
            title: "Same title",
            start: now,
            end: now.addingTimeInterval(3_600),
            locationName: "ORD",
            locationAddress: nil,
            packingItems: ["Passport"],
            notes: ["Terminal 1"],
            sourceCalendarTitle: "Travel"
        )
    }

    private func tripSegment(id: UUID) throws -> TripSegment {
        let prepared = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661\nORD -> EWR",
            sourceURLText: "",
            selectedDay: now,
            now: now
        )
        guard case let .ready(review) = prepared else { throw ExactTargetTestError.unavailableFixture }
        let draft = try TripSegmentDraft(
            review: review,
            title: "Chicago to Newark",
            startInstant: now,
            endInstant: now.addingTimeInterval(7_200),
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2027-01-01 09:00",
            reviewedEndWallTime: "2027-01-01 12:00"
        )
        return TripSegment(
            id: id,
            tripID: uuid(52),
            draft: draft,
            sourceReferenceID: uuid(53),
            createdAt: now,
            updatedAt: now
        )
    }

    private func uuid(_ value: UInt8) -> UUID {
        UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, value))
    }
}

private enum ExactTargetTestError: Error { case unavailableFixture }
