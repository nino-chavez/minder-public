import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct ActivityContextTests {
    @Test func sourceAndContextFiltersRemainIndependent() {
        let work = activity(id: "work", calendar: "Work calendar", title: "Design review")
        let family = activity(id: "family", calendar: "Family calendar", title: "School pickup")
        let resolution = TodayTravelDuplicateResolver.resolve([.calendar(work), .calendar(family)])
        let contexts: [String: Set<ActivityContext>] = [
            ActivityContextIdentity.key(for: TodayCardItem.calendar(work)): [.work]
        ]

        let workItem = try! #require(resolution.items.first { $0.sourceFilterLabel == "Work calendar" })
        let familyItem = try! #require(resolution.items.first { $0.sourceFilterLabel == "Family calendar" })
        #expect(TodayContextFilter.matches(workItem, in: resolution, selectedSource: "Work calendar", selectedContext: .work, contextsByKey: contexts))
        #expect(!TodayContextFilter.matches(familyItem, in: resolution, selectedSource: "Work calendar", selectedContext: .work, contextsByKey: contexts))
        #expect(!TodayContextFilter.matches(workItem, in: resolution, selectedSource: nil, selectedContext: .family, contextsByKey: contexts))
    }

    @Test func flightSuggestionHasReasonButDoesNotSaveUntilReviewIsApplied() throws {
        let flight = activity(id: "flight", calendar: "Work calendar", title: "Flight LH 431 to Frankfurt")
        let item = TodayCardItem.calendar(flight)
        let candidates = ReviewSweepCandidate.candidates(from: [item], contextsByKey: [:])
        let candidate = try #require(candidates.first)
        let container = try testContainer()
        let context = container.mainContext

        #expect(candidate.suggestedContexts == [.travel])
        #expect(candidate.suggestionReason?.contains("recognized a flight") == true)
        #expect(ActivityContextStore.contexts(for: candidate.id, in: context).isEmpty)

        _ = try ActivityContextStore.apply([
            .init(activityKey: candidate.id, title: candidate.title, contexts: [.travel])
        ], in: context)
        #expect(ActivityContextStore.contexts(for: candidate.id, in: context) == [.travel])
    }

    @Test func reviewedBatchAllowsWorkAndTravelThenPersistsAndUndoesAsOneLocalChange() throws {
        let directory = URL.temporaryDirectory.appending(path: "MinderActivityContext-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "MinderActivityContext.store")
        let schema = Schema([ActivityContextMetadata.self])
        let flight = TodayCardItem.calendar(activity(id: "reviewed", calendar: "Work calendar", title: "UA 661 ORD to EWR"))
        let change = ActivityContextChange(
            activityKey: ActivityContextIdentity.key(for: flight),
            title: flight.title,
            contexts: [.work, .travel]
        )
        var receipt: ActivityContextMutationReceipt?

        do {
            let container = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: storeURL)])
            receipt = try ActivityContextStore.applyWithReceipt([change], in: container.mainContext)
            #expect(ActivityContextStore.contexts(for: change.activityKey, in: container.mainContext) == [.work, .travel])
        }

        let reopened = try ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, url: storeURL)])
        #expect(ActivityContextStore.contexts(for: change.activityKey, in: reopened.mainContext) == [.work, .travel])
        try ActivityContextStore.undo(try #require(receipt), in: reopened.mainContext)
        #expect(ActivityContextStore.contexts(for: change.activityKey, in: reopened.mainContext).isEmpty)
    }

    @Test func receiptCapturesExactOrderedPreviousAndCurrentSnapshots() throws {
        let container = try testContainer()
        let context = container.mainContext
        let first = change(key: "calendar:first", contexts: [.work])
        let second = change(key: "calendar:second", contexts: [.family])
        let before = Date(timeIntervalSince1970: 1_700_000_000)
        let after = Date(timeIntervalSince1970: 1_700_000_100)

        _ = try ActivityContextStore.applyWithReceipt([first], in: context, now: before)
        let receipt = try ActivityContextStore.applyWithReceipt([
            .init(activityKey: first.activityKey, title: first.title, contexts: [.work, .travel]),
            second
        ], in: context, now: after)

        #expect(receipt.changes.map(\.activityKey) == [first.activityKey, second.activityKey])
        #expect(receipt.previous == [
            .init(activityKey: first.activityKey, approvedContexts: [.work], updatedAt: before),
            nil
        ])
        #expect(receipt.current == [
            .init(activityKey: first.activityKey, approvedContexts: [.work, .travel], updatedAt: after),
            .init(activityKey: second.activityKey, approvedContexts: [.family], updatedAt: after)
        ])
    }

    @Test func guardedUndoRefusesWhenCategoriesChangedAfterReceipt() throws {
        let container = try testContainer()
        let context = container.mainContext
        let reviewed = change(key: "calendar:changed", contexts: [.work])
        let receipt = try ActivityContextStore.applyWithReceipt([reviewed], in: context)
        _ = try ActivityContextStore.applyWithReceipt([
            .init(activityKey: reviewed.activityKey, title: reviewed.title, contexts: [.personal])
        ], in: context)

        #expect(throws: ActivityContextStoreError.staleUndo(activityKey: reviewed.activityKey)) {
            try ActivityContextStore.undo(receipt, in: context)
        }
        #expect(ActivityContextStore.contexts(for: reviewed.activityKey, in: context) == [.personal])
    }

    @Test func failedApplyRollsBackAndDoesNotLeakIntoLaterSave() throws {
        let container = try testContainer()
        let context = container.mainContext
        let failed = change(key: "calendar:failed", contexts: [.travel])
        let later = change(key: "calendar:later", contexts: [.family])

        #expect(throws: ContextPersistenceFailure.expected) {
            try ActivityContextStore.applyWithReceipt([failed], in: context, persist: { _ in
                throw ContextPersistenceFailure.expected
            })
        }
        #expect(ActivityContextStore.contexts(for: failed.activityKey, in: context).isEmpty)

        _ = try ActivityContextStore.applyWithReceipt([later], in: context)
        #expect(ActivityContextStore.contexts(for: failed.activityKey, in: context).isEmpty)
        #expect(ActivityContextStore.contexts(for: later.activityKey, in: context) == [.family])
    }

    @Test func failedGuardedUndoRollsBackAndDoesNotLeakIntoLaterSave() throws {
        let container = try testContainer()
        let context = container.mainContext
        let reviewed = change(key: "calendar:reviewed", contexts: [.work])
        let later = change(key: "calendar:later", contexts: [.family])
        let receipt = try ActivityContextStore.applyWithReceipt([reviewed], in: context)

        #expect(throws: ContextPersistenceFailure.expected) {
            try ActivityContextStore.undo(receipt, in: context, persist: { _ in
                throw ContextPersistenceFailure.expected
            })
        }
        #expect(ActivityContextStore.contexts(for: reviewed.activityKey, in: context) == [.work])

        _ = try ActivityContextStore.applyWithReceipt([later], in: context)
        #expect(ActivityContextStore.contexts(for: reviewed.activityKey, in: context) == [.work])
        #expect(ActivityContextStore.contexts(for: later.activityKey, in: context) == [.family])
    }

    @Test func guardedUndoRejectsMalformedReceiptBeforeChangingAnything() throws {
        let container = try testContainer()
        let context = container.mainContext
        let reviewed = change(key: "calendar:malformed", contexts: [.work])
        let receipt = try ActivityContextStore.applyWithReceipt([reviewed], in: context)
        let malformed = ActivityContextMutationReceipt(
            changes: receipt.changes,
            previous: receipt.previous,
            current: []
        )

        #expect(throws: ActivityContextStoreError.receiptLengthMismatch) {
            try ActivityContextStore.undo(malformed, in: context)
        }
        #expect(ActivityContextStore.contexts(for: reviewed.activityKey, in: context) == [.work])
    }

    private func testContainer() throws -> ModelContainer {
        let schema = Schema([ActivityContextMetadata.self])
        return try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
    }

    private func activity(id: String, calendar: String, title: String) -> ActivityOccurrence {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        return ActivityOccurrence(
            id: .init(calendarIdentifier: calendar, sourceEventIdentifier: id, occurrenceStart: start),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: title,
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: calendar
        )
    }

    private func change(key: String, contexts: Set<ActivityContext>) -> ActivityContextChange {
        .init(activityKey: key, title: key, contexts: contexts)
    }
}

private enum ContextPersistenceFailure: Error {
    case expected
}
