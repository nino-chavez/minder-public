import Foundation
import Testing
@testable import Minder

@MainActor
struct AssistantExactTargetEntryPresentationTests {
    @Test func reviewBindsTheFixtureToOneExactMinderActivityWithoutRawContent() throws {
        let activity = MinderActivity(
            id: UUID(uuidString: "2A765449-77A9-45AA-9B9D-99D62DD37A31")!,
            title: "Pack travel documents",
            notes: ["Keep this private"],
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )

        let result = AssistantExactTargetEntryPresentation.makeReview(
            for: .minderActivity(activity),
            task: .analyzeSelectedItem,
            includedFields: [.title, .notes],
            requestID: UUID(uuidString: "4BA8E95A-3545-4D04-8B50-8D8B3B25C779")!
        )

        guard case let .review(review) = result else {
            Issue.record("Expected a validated local fixture review")
            return
        }
        let encodedPreview = String(decoding: try JSONEncoder().encode(review.exactPreview), as: UTF8.self)

        #expect(review.exactPreview.target == .minderActivity(activity.id))
        #expect(review.exactPreview.saveAuthority == .proposalOnly)
        #expect(review.localPreview.target == .minderActivity(activity.id))
        #expect(review.reviewPresentation.availability == .ready)
        #expect(review.reviewPresentation.initialFields.map(\.name) == [.title])
        #expect(review.reviewPresentation.initialFields.first?.value == "Local fixture proposal")
        #expect(review.reviewPresentation.unresolvedFields.map(\.name) == [.notes])
        #expect(!encodedPreview.contains(activity.title))
        #expect(!encodedPreview.contains("Keep this private"))
    }

    @Test func unavailableFieldsAreFailClosedRatherThanRemovedFromTheBoundary() {
        let draft = AssistantUncommittedDraft(
            id: UUID(uuidString: "2D7C47D4-4EE4-43F5-B437-5155B5CD5D6C")!,
            reviewedVersion: 1,
            selectedContent: "Private local draft",
            availableFields: [.title]
        )

        let result = AssistantExactTargetEntryPresentation.makeReview(
            for: .uncommittedDraft(draft),
            task: .analyzeSelectedItem,
            includedFields: [.title, .notes],
            requestID: UUID(uuidString: "A7C525EE-417C-4DB0-82D8-FE1CFFEB2E53")!
        )

        guard case let .unavailable(reason) = result else {
            Issue.record("Expected unsupported fields to stop the local request")
            return
        }
        #expect(reason == .unsupportedFields([.notes]))
    }

    @Test func fixtureWithoutAnEditableValueStopsInsteadOfPretendingToReview() {
        let activity = MinderActivity(
            id: UUID(uuidString: "5B00B798-AC85-4AA9-8013-0D4F10E2F306")!,
            title: "A local activity",
            updatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )

        let result = AssistantExactTargetEntryPresentation.makeReview(
            for: .minderActivity(activity),
            task: .analyzeSelectedItem,
            includedFields: [.notes],
            requestID: UUID(uuidString: "E4EF2636-1C92-48F0-BBD4-D38828AF403B")!
        )

        guard case let .unavailable(reason) = result else {
            Issue.record("Expected an empty fixture review to stop")
            return
        }
        #expect(reason == .unresolved)
    }

    @Test func defaultFieldsMatchTheExactRecordKind() {
        let draft = AssistantUncommittedDraft(
            id: UUID(uuidString: "B6D76231-C3E3-4085-9F69-8041D29B1AAA")!,
            reviewedVersion: 1,
            selectedContent: "Local draft",
            availableFields: [.title, .notes]
        )

        let presentation = AssistantExactTargetEntryPresentation(record: .uncommittedDraft(draft))

        #expect(presentation.initialIncludedFields == [.title, .notes])
        #expect(presentation.targetDescription.contains(draft.id.uuidString))
        #expect(presentation.targetKindDescription == "Uncommitted draft")
    }
}
