import Foundation
import Testing
@testable import Minder

@MainActor
struct AssistantExactTargetReviewOrchestratorTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func movedRecordWhileSheetIsOpenStopsBeforeAnyProposalOrSave() {
        let original = importedOccurrence(
            id: .init(calendarIdentifier: "family", sourceEventIdentifier: "flight-a", occurrenceStart: now)
        )
        let moved = importedOccurrence(
            id: .init(calendarIdentifier: "family", sourceEventIdentifier: "flight-a", occurrenceStart: now.addingTimeInterval(3_600))
        )

        let result = AssistantExactTargetReviewOrchestrator.makeReview(
            for: .importedOccurrence(original),
            task: .analyzeSelectedItem,
            includedFields: [.title],
            resolveCurrentRecord: { .importedOccurrence(moved) }
        )

        guard case let .unavailable(reason) = result else {
            Issue.record("A moved record must not create a proposal or expose a save path.")
            return
        }
        #expect(reason == .moved)
    }

    @Test func changedRecordWhileSheetIsOpenStopsBeforeAnyProposalOrSave() {
        let original = MinderActivity(
            id: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!,
            title: "Pack passport",
            notes: ["Original boundary"],
            updatedAt: now
        )
        let changed = MinderActivity(
            id: original.id,
            title: "Pack passport",
            notes: ["Changed after preflight"],
            updatedAt: now.addingTimeInterval(1)
        )

        let result = AssistantExactTargetReviewOrchestrator.makeReview(
            for: .minderActivity(original),
            task: .analyzeSelectedItem,
            includedFields: [.title, .notes],
            resolveCurrentRecord: { .minderActivity(changed) }
        )

        guard case let .unavailable(reason) = result else {
            Issue.record("A changed record must not create a proposal or expose a save path.")
            return
        }
        #expect(reason == .changed)
    }

    @Test func unchangedRecordUsesTheOriginalPreflightSnapshot() throws {
        let original = MinderActivity(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            title: "Pack passport",
            notes: ["Original boundary"],
            updatedAt: now
        )
        let expected = try #require(readyPreview(for: original))

        let result = AssistantExactTargetReviewOrchestrator.makeReview(
            for: .minderActivity(original),
            task: .analyzeSelectedItem,
            includedFields: [.title, .notes],
            resolveCurrentRecord: { .minderActivity(original) }
        )

        guard case let .review(review) = result else {
            Issue.record("An unchanged exact record should be reviewable.")
            return
        }
        #expect(review.exactPreview.target == expected.target)
        #expect(review.exactPreview.contentFingerprint == expected.contentFingerprint)
        #expect(review.exactPreview.includedFieldNames == expected.includedFieldNames)
    }

    private func readyPreview(for activity: MinderActivity) -> AssistantExactTargetRequestPreview? {
        guard case let .ready(preview) = AssistantExactTargetAdapter.preflight(
            record: .minderActivity(activity),
            task: .analyzeSelectedItem,
            includedFieldNames: [.title, .notes]
        ) else {
            Issue.record("Expected a valid original preflight.")
            return nil
        }
        return preview
    }

    private func importedOccurrence(id: ActivityIdentity) -> ActivityOccurrence {
        ActivityOccurrence(
            id: id,
            childName: "Maya",
            emoji: "✈️",
            color: .lavender,
            title: "Flight to Newark",
            start: now,
            end: now.addingTimeInterval(3_600),
            locationName: "ORD",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Travel"
        )
    }
}
