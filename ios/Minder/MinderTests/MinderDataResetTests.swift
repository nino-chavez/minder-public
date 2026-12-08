import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct MinderDataResetTests {
    /// The reset gate. Every type in the persistent schema gets one saved row;
    /// none may survive the reset. A model added to
    /// `MinderPersistentSchema.models` fails the first loop until it has a
    /// fixture here, and then fails the second loop until the reset removes it.
    @Test func resetRemovesEveryModelTypeInThePersistentSchema() throws {
        let context = try testContext()
        try seedOneRowOfEveryModel(in: context)
        for model in MinderPersistentSchema.models {
            #expect(try rowCount(model, in: context) > 0, "\(model) has no fixture in seedOneRowOfEveryModel")
        }

        try MinderDataResetStore.erasePersistedMinderData(in: context)

        for model in MinderPersistentSchema.models {
            #expect(try rowCount(model, in: context) == 0, "\(model) survived Reset Minder data")
        }
    }

    @Test func failedStorageResetRollsBackPendingDeletesAndASecondAttemptRemovesThem() throws {
        let context = try testContext()
        try seedOneRowOfEveryModel(in: context)
        let seededCounts = try MinderPersistentSchema.models.map { try rowCount($0, in: context) }

        #expect(throws: InjectedResetFailure.self) {
            try MinderDataResetStore.erasePersistedMinderData(
                in: context,
                persist: { _ in throw InjectedResetFailure.failed }
            )
        }
        #expect(try MinderPersistentSchema.models.map { try rowCount($0, in: context) } == seededCounts)
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).map(\.title) == ["Keep unless reset saves"])
        #expect(try context.fetch(FetchDescriptor<ReviewedCalendarOrigin>()).map(\.name) == ["Home"])
        #expect(try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>()).count == 1)

        try MinderDataResetStore.erasePersistedMinderData(in: context)
        for model in MinderPersistentSchema.models {
            #expect(try rowCount(model, in: context) == 0, "\(model) survived the second reset")
        }
    }

    @Test func pendingShareClearFailureIsAReportedPartialResetAfterStorageSucceeds() throws {
        let context = try testContext()
        context.insert(MinderActivity(title: "Remove from SwiftData"))
        try context.save()

        let result = try MinderDataResetStore.reset(
            in: context,
            clearPendingSharedItems: { throw InjectedResetFailure.failed }
        )

        #expect(result == .pendingSharedItemsRemain)
        #expect(try context.fetch(FetchDescriptor<MinderActivity>()).isEmpty)
    }

    /// The production schema through the production factory, in memory. A
    /// hand-copied schema here is how this suite missed two models before.
    private func testContext() throws -> ModelContext {
        let configuration = ModelConfiguration(schema: MinderModelContainer.currentSchema, isStoredInMemoryOnly: true)
        return ModelContext(try MinderModelContainer.makePersistent(configuration: configuration))
    }

    private func rowCount<Model: PersistentModel>(_: Model.Type, in context: ModelContext) throws -> Int {
        try context.fetchCount(FetchDescriptor<Model>())
    }

    /// One saved row for each of the fifteen persisted model types. Trip,
    /// TripSegment, and TripTravelSourceReference come from the store that
    /// owns their creation; every other row is inserted directly.
    private func seedOneRowOfEveryModel(in context: ModelContext) throws {
        let date = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let activityID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let requestID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!
        let proposalID = UUID(uuidString: "33333333-3333-3333-3333-333333333333")!
        let occurrence = importedActivity(location: "Chicago ORD")
        let airport = ExactDestination(name: "O'Hare International Airport", displayAddress: "Chicago, IL", latitude: 41.9742, longitude: -87.9073)
        let home = ExactDestination(name: "Home", displayAddress: nil, latitude: 41.88, longitude: -87.63)

        context.insert(MinderOverlay(occurrenceKey: occurrence.id.occurrenceKey, detailText: "Gate B12"))
        context.insert(LeaveAlertReceipt(plan: LeaveAlertPlan(
            occurrenceKey: occurrence.id.occurrenceKey,
            notificationIdentifier: "reset-leave-alert",
            activityTitle: "Flight",
            leaveBy: date,
            arrivalTarget: date.addingTimeInterval(1_800),
            deliveryDate: date.addingTimeInterval(-300),
            travelSeconds: 1_500,
            estimateCalculatedAt: date.addingTimeInterval(-600),
            sourceStart: date.addingTimeInterval(3_600),
            destinationFingerprint: "1|1",
            calendarIdentifier: "travel"
        )))
        context.insert(ActivityAppearance(
            identity: .init(calendarIdentifier: "travel", sourceEventIdentifier: "event"),
            emoji: "✈️",
            colorRaw: "sky"
        ))
        context.insert(MinderActivity(id: activityID, title: "Keep unless reset saves"))
        context.insert(AssistantReviewedCommandApplication(requestID: requestID, proposalID: proposalID, minderActivityID: activityID))
        context.insert(AssistantReviewAuditRecord(
            contractVersion: AssistantProposalContract.version,
            requestID: requestID,
            proposalID: proposalID,
            target: .minderActivity(activityID),
            task: .organizeNotes,
            includedFieldNames: [.notes],
            appliedFieldNames: [.notes],
            consentDecision: .consented,
            reviewOutcome: .saved,
            decidedAt: date,
            savedAt: date
        ))
        context.insert(PreparationRoutine(title: "Practice bag", packingItems: ["Water"]))
        let segment = try TripStore.createTrip(try flightDraft(), in: context, now: tripReceivedAt)
        context.insert(try TravelItineraryPersistenceRecord(segment: try TravelItineraryFixtures.groundTransfer()))
        context.insert(TravelUpdateDecisionRecord(
            decisionIdentity: "reset-decision",
            proposalID: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
            targetTripID: segment.tripID,
            targetSegmentID: segment.id,
            targetSegmentVersion: 1,
            resultSegmentVersion: nil,
            sourceInputFingerprint: "reset-fingerprint",
            dedupeIdentity: "flight|united|ua661|ord|ewr|2026-08-26",
            decision: .rejected,
            decidedAt: date
        ))
        context.insert(ActivityContextMetadata(activityKey: "minder:reset", approvedContextRaw: [ActivityContext.work.rawValue]))
        context.insert(ReviewedCalendarDestination(activity: occurrence, destination: airport))
        context.insert(ReviewedCalendarOrigin(activity: occurrence, origin: home))
        try context.save()
    }

    private let tripReceivedAt = Date(timeIntervalSince1970: 1_777_334_400)

    private func flightDraft() throws -> TripSegmentDraft {
        let departure = Date(timeIntervalSince1970: 1_777_420_800)
        guard case .ready(let review) = ManualTravelIntakeReview.prepare(
            selectedText: "United\nFlight UA 661\nORD -> EWR",
            sourceURLText: "https://www.united.com/trip/one",
            selectedDay: tripReceivedAt,
            now: tripReceivedAt
        ) else {
            throw TripPersistenceError.unresolvedSchedule
        }
        return try TripSegmentDraft(
            review: review,
            title: "ORD to EWR",
            startInstant: departure,
            endInstant: departure.addingTimeInterval(2 * 3_600),
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-08-26 09:00",
            reviewedEndWallTime: "2026-08-26 12:00"
        )
    }

    private func importedActivity(location: String) -> ActivityOccurrence {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        return ActivityOccurrence(
            id: .init(calendarIdentifier: "travel", sourceEventIdentifier: "event", occurrenceStart: start),
            childName: "Nino",
            emoji: "✈️",
            color: .sky,
            title: "Flight",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: location,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Travel"
        )
    }
}

private enum InjectedResetFailure: Error {
    case failed
}
