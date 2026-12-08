import Foundation
import SwiftData
import Testing
@testable import Minder

struct LeaveAlertServiceTests {
    @Test func plannerRequiresAFreshEstimateForTheExactTimedOccurrence() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = scheduledActivity(now: now)
        let estimate = currentEstimate(for: activity, now: now)

        #expect(try LeaveAlertPlanner.plan(activity: activity, estimate: estimate, now: now).notificationIdentifier
            == LeaveAlertPlanner.identifier(for: activity.id.occurrenceKey))

        let wrongOccurrence = TravelEstimate(
            occurrenceKey: "calendar|different-event|1800007200",
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt
        )
        #expect(throws: LeaveAlertPlanError.estimateDoesNotMatch) {
            try LeaveAlertPlanner.plan(activity: activity, estimate: wrongOccurrence, now: now)
        }

        let wrongDestination = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: "0.000000|0.000000",
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt
        )
        #expect(throws: LeaveAlertPlanError.estimateDestinationDoesNotMatch) {
            try LeaveAlertPlanner.plan(activity: activity, estimate: wrongDestination, now: now)
        }

        let stale = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: now.addingTimeInterval(-601)
        )
        #expect(throws: LeaveAlertPlanError.estimateStale) {
            try LeaveAlertPlanner.plan(activity: activity, estimate: stale, now: now)
        }

        #expect(throws: LeaveAlertPlanError.activityNotEligible) {
            try LeaveAlertPlanner.plan(
                activity: scheduledActivity(now: now, sourceStatus: .canceled),
                estimate: estimate,
                now: now
            )
        }
        #expect(throws: LeaveAlertPlanError.activityNotEligible) {
            try LeaveAlertPlanner.plan(
                activity: scheduledActivity(now: now, isAllDay: true),
                estimate: estimate,
                now: now
            )
        }
        var withoutExactDestination = activity
        withoutExactDestination.exactDestination = nil
        #expect(throws: LeaveAlertPlanError.activityNotEligible) {
            try LeaveAlertPlanner.plan(activity: withoutExactDestination, estimate: estimate, now: now)
        }
        #expect(throws: LeaveAlertPlanError.activityNotEligible) {
            try LeaveAlertPlanner.plan(
                activity: scheduledActivity(now: now, start: now.addingTimeInterval(-60)),
                estimate: estimate,
                now: now
            )
        }
    }

    @Test func stableIdentifierOnlyDependsOnTheExactOccurrence() {
        let first = LeaveAlertPlanner.identifier(for: "calendar|event|100")
        let replacement = LeaveAlertPlanner.identifier(for: "calendar|event|100")
        let differentOccurrence = LeaveAlertPlanner.identifier(for: "calendar|event|200")

        #expect(first == replacement)
        #expect(first != differentOccurrence)
    }

    @Test func confirmationWindowRevalidationRejectsStaleOrChangedSameOccurrenceInputs() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let original = scheduledActivity(now: now)
        let estimate = currentEstimate(for: original, now: now)

        #expect(throws: LeaveAlertPlanError.estimateStale) {
            try LeaveAlertPlanner.plan(
                activity: original,
                estimate: estimate,
                now: now.addingTimeInterval(TravelEstimate.freshnessInterval)
            )
        }

        let moved = scheduledActivity(now: now, start: original.start.addingTimeInterval(300))
        #expect(moved.id.occurrenceKey == original.id.occurrenceKey)
        #expect(throws: LeaveAlertPlanError.estimateArrivalDoesNotMatch) {
            try LeaveAlertPlanner.plan(activity: moved, estimate: estimate, now: now)
        }

        let redirected = scheduledActivity(
            now: now,
            destination: ExactDestination(name: "South Field", displayAddress: nil, latitude: 41.882, longitude: -87.624)
        )
        #expect(redirected.id.occurrenceKey == original.id.occurrenceKey)
        #expect(throws: LeaveAlertPlanError.estimateDestinationDoesNotMatch) {
            try LeaveAlertPlanner.plan(activity: redirected, estimate: estimate, now: now)
        }
    }

    @Test @MainActor func recalculationReplacesTheSingleLocalReceipt() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = scheduledActivity(now: now)
        let first = try LeaveAlertPlanner.plan(activity: activity, estimate: currentEstimate(for: activity, now: now), now: now)
        let replacementEstimate = TravelEstimate(
            occurrenceKey: activity.id.occurrenceKey,
            destinationFingerprint: activity.exactDestination!.fingerprintSource,
            expectedTravelSeconds: 1_500,
            distanceMeters: 13_000,
            expectedDepartureDate: now.addingTimeInterval(5_400),
            expectedArrivalDate: now.addingTimeInterval(6_900),
            calculatedAt: now.addingTimeInterval(1)
        )
        let replacement = try LeaveAlertPlanner.plan(
            activity: activity,
            estimate: replacementEstimate,
            now: now.addingTimeInterval(1)
        )
        let container = try receiptContainer()

        try LeaveAlertReceiptStore.save(first, in: container.mainContext)
        try LeaveAlertReceiptStore.save(replacement, in: container.mainContext)

        let receipts = try container.mainContext.fetch(FetchDescriptor<LeaveAlertReceipt>())
        #expect(receipts.count == 1)
        #expect(receipts[0].notificationIdentifier == first.notificationIdentifier)
        #expect(receipts[0].deliveryDate == replacement.deliveryDate)
    }

    @Test func reconciliationExpiresAReceipt() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now, deliveryDate: now.addingTimeInterval(-1))

        #expect(reconciliation(receipt: receipt, now: now) == .cancel(.expired))
    }

    @Test func reconciliationCancelsConfirmedSourceChanges() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now)
        let original = scheduledActivity(now: now)

        #expect(reconciliation(
            receipt: receipt,
            activities: [scheduledActivity(now: now, start: original.start.addingTimeInterval(300))],
            now: now
        ) == .cancel(.sourceStartChanged))

        #expect(reconciliation(
            receipt: receipt,
            activities: [scheduledActivity(now: now, destination: ExactDestination(name: "South Field", displayAddress: nil, latitude: 41.882, longitude: -87.624))],
            now: now
        ) == .cancel(.destinationChanged))

        #expect(reconciliation(
            receipt: receipt,
            activities: [scheduledActivity(now: now, sourceStatus: .canceled)],
            now: now
        ) == .cancel(.sourceCanceled))

        #expect(reconciliation(receipt: receipt, activities: [], now: now) == .cancel(.sourceRemoved))
    }

    @Test func reconciliationDoesNotTreatOutsideRefreshAsRemoval() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now)

        #expect(reconciliation(
            receipt: receipt,
            refreshedInterval: DateInterval(
                start: receipt.sourceStart.addingTimeInterval(1),
                end: receipt.sourceStart.addingTimeInterval(3_600)
            ),
            activities: [],
            now: now
        ) == .keep(.outsideRefreshInterval))
    }

    @Test func reconciliationCancelsDeselectedCalendarsButRetainsUnavailableOnes() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now)

        #expect(reconciliation(
            receipt: receipt,
            selectedCalendarIDs: [],
            now: now
        ) == .cancel(.calendarNoLongerSelected))

        #expect(reconciliation(
            receipt: receipt,
            unavailableCalendarIDs: [receipt.calendarIdentifier],
            activities: [],
            now: now
        ) == .keep(.calendarUnavailable))
    }

    @Test func reconciliationKeepsTheMatchingSourceOccurrence() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now)

        #expect(reconciliation(
            receipt: receipt,
            activities: [scheduledActivity(now: now)],
            now: now
        ) == .keep(.current))
    }

    @Test func contentCarriesTheActivityTheLeaveTimeTheArrivalTargetAndWhenTheEstimateWasTaken() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = scheduledActivity(now: now)
        let plan = try LeaveAlertPlanner.plan(activity: activity, estimate: currentEstimate(for: activity, now: now), now: now)

        let content = LeaveAlertContent.make(plan: plan)

        let leaveTime = plan.leaveBy.formatted(date: .omitted, time: .shortened)
        let arrivalTime = plan.arrivalTarget.formatted(date: .omitted, time: .shortened)
        let calculatedTime = plan.estimateCalculatedAt.formatted(date: .omitted, time: .shortened)

        #expect(content.title.contains(activity.title))
        #expect(content.title.contains(leaveTime))
        #expect(content.body.contains(arrivalTime))
        #expect(content.body.contains(calculatedTime))
    }

    @Test func foregroundPresentationKeepsAnUnchangedSourceAndSuppressesAMovedCanceledOrRemovedOne() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now)
        let original = scheduledActivity(now: now)

        #expect(foregroundDecision(
            receipt: receipt,
            activities: [scheduledActivity(now: now)]
        ) == .present)

        #expect(foregroundDecision(
            receipt: receipt,
            activities: [scheduledActivity(now: now, start: original.start.addingTimeInterval(300))]
        ) == .suppress(.sourceStartChanged))

        #expect(foregroundDecision(
            receipt: receipt,
            activities: [scheduledActivity(now: now, sourceStatus: .canceled)]
        ) == .suppress(.sourceCanceled))

        #expect(foregroundDecision(receipt: receipt, activities: []) == .suppress(.sourceRemoved))
    }

    @Test func foregroundPresentationNeverTripsItsOwnExpiryAtTheMomentItFires() {
        // Firing is the moment `now` first reaches `deliveryDate`. Reusing
        // `LeaveAlertReconciler.decision` at the real current time would read
        // that as `deliveryDate > now` failing and cancel every alert that is
        // legitimately firing right now.
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let receipt = receiptSnapshot(now: now, deliveryDate: now)

        #expect(foregroundDecision(receipt: receipt, activities: [scheduledActivity(now: now)]) == .present)
    }

    @Test func reconciliationMessageForAMoveCarriesTheTitleAndBothTimes() {
        let previousStart = Date(timeIntervalSince1970: 1_800_007_200)
        let currentStart = Date(timeIntervalSince1970: 1_800_010_800)
        let leaveBy = Date(timeIntervalSince1970: 1_800_005_700)

        let message = LeaveAlertReconciliationCopy.message(
            for: .sourceStartChanged,
            activityTitle: "Practice",
            previousStart: previousStart,
            currentStart: currentStart,
            leaveBy: leaveBy
        )

        #expect(message?.contains("Practice") == true)
        #expect(message?.contains(previousStart.formatted(date: .omitted, time: .shortened)) == true)
        #expect(message?.contains(currentStart.formatted(date: .omitted, time: .shortened)) == true)
        #expect(message?.contains(leaveBy.formatted(date: .omitted, time: .shortened)) == true)
    }

    @Test func reconciliationMessageStaysSilentOnExpiryAndNamesTheActivityForEveryOtherReason() {
        let previousStart = Date(timeIntervalSince1970: 1_800_007_200)
        let leaveBy = Date(timeIntervalSince1970: 1_800_005_700)

        #expect(LeaveAlertReconciliationCopy.message(
            for: .expired,
            activityTitle: "Practice",
            previousStart: previousStart,
            currentStart: nil,
            leaveBy: leaveBy
        ) == nil)

        let otherReasons: [LeaveAlertReconciliationCancellationReason] = [
            .sourceCanceled, .sourceRemoved, .destinationChanged, .sourceNoLongerEligible, .calendarNoLongerSelected,
        ]
        for reason in otherReasons {
            let message = LeaveAlertReconciliationCopy.message(
                for: reason,
                activityTitle: "Practice",
                previousStart: previousStart,
                currentStart: nil,
                leaveBy: leaveBy
            )
            #expect(message?.contains("Practice") == true, "reason \(reason) did not name the activity")
        }
    }

    @Test func reconciliationSummaryJoinsMultipleMessagesOnePerLineAndIsNilWhenEmpty() {
        #expect(LeaveAlertReconciliationCopy.summarize([]) == nil)
        #expect(LeaveAlertReconciliationCopy.summarize(["Practice was canceled.", "Pickup moved."])
            == "Practice was canceled.\nPickup moved.")
    }

    private func reconciliation(
        receipt: LeaveAlertReceiptSnapshot,
        selectedCalendarIDs: Set<String>? = nil,
        unavailableCalendarIDs: Set<String> = [],
        refreshedInterval: DateInterval? = nil,
        activities: [ActivityOccurrence] = [],
        now: Date
    ) -> LeaveAlertReconciliationDecision {
        LeaveAlertReconciler.decision(
            receipt: receipt,
            selectedCalendarIDs: selectedCalendarIDs ?? [receipt.calendarIdentifier],
            unavailableCalendarIDs: unavailableCalendarIDs,
            refreshedInterval: refreshedInterval ?? DateInterval(
                start: receipt.sourceStart.addingTimeInterval(-60),
                end: receipt.sourceStart.addingTimeInterval(60)
            ),
            activities: activities,
            now: now
        )
    }

    private func foregroundDecision(
        receipt: LeaveAlertReceiptSnapshot,
        selectedCalendarIDs: Set<String>? = nil,
        unavailableCalendarIDs: Set<String> = [],
        refreshedInterval: DateInterval? = nil,
        activities: [ActivityOccurrence]
    ) -> LeaveAlertForegroundPresentationDecision {
        LeaveAlertForegroundPresentation.decide(
            receipt: receipt,
            selectedCalendarIDs: selectedCalendarIDs ?? [receipt.calendarIdentifier],
            unavailableCalendarIDs: unavailableCalendarIDs,
            refreshedInterval: refreshedInterval ?? DateInterval(
                start: receipt.sourceStart.addingTimeInterval(-60),
                end: receipt.sourceStart.addingTimeInterval(60)
            ),
            activities: activities
        )
    }

    private func receiptSnapshot(
        now: Date,
        deliveryDate: Date? = nil
    ) -> LeaveAlertReceiptSnapshot {
        let activity = scheduledActivity(now: now)
        let plan = try! LeaveAlertPlanner.plan(
            activity: activity,
            estimate: currentEstimate(for: activity, now: now),
            now: now
        )
        return LeaveAlertReceiptSnapshot(plan: LeaveAlertPlan(
            occurrenceKey: plan.occurrenceKey,
            notificationIdentifier: plan.notificationIdentifier,
            activityTitle: plan.activityTitle,
            leaveBy: plan.leaveBy,
            arrivalTarget: plan.arrivalTarget,
            deliveryDate: deliveryDate ?? plan.deliveryDate,
            travelSeconds: plan.travelSeconds,
            estimateCalculatedAt: plan.estimateCalculatedAt,
            sourceStart: plan.sourceStart,
            destinationFingerprint: plan.destinationFingerprint,
            calendarIdentifier: plan.calendarIdentifier
        ))
    }

    private func scheduledActivity(
        now: Date,
        start: Date? = nil,
        sourceStatus: SourceOccurrenceStatus = .active,
        isAllDay: Bool = false,
        destination: ExactDestination? = nil
    ) -> ActivityOccurrence {
        let resolvedStart = start ?? now.addingTimeInterval(7_200)
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "calendar",
                sourceEventIdentifier: "event",
                occurrenceStart: now.addingTimeInterval(7_200)
            ),
            childName: "Unassigned",
            emoji: "calendar",
            color: .lavender,
            title: "Practice",
            start: resolvedStart,
            end: resolvedStart.addingTimeInterval(3_600),
            locationName: destination?.name ?? "North Field",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            isAllDay: isAllDay,
            sourceStatus: sourceStatus,
            exactDestination: destination ?? ExactDestination(
                name: "North Field",
                displayAddress: nil,
                latitude: 41.881,
                longitude: -87.623
            )
        )
    }

    private func currentEstimate(for activity: ActivityOccurrence, now: Date) -> TravelEstimate {
        TravelEstimate(
            occurrenceKey: activity.id.occurrenceKey,
            destinationFingerprint: activity.exactDestination!.fingerprintSource,
            expectedTravelSeconds: 1_200,
            distanceMeters: 12_000,
            expectedDepartureDate: now.addingTimeInterval(5_700),
            expectedArrivalDate: now.addingTimeInterval(6_900),
            calculatedAt: now
        )
    }

    @MainActor
    private func receiptContainer() throws -> ModelContainer {
        try ModelContainer(
            for: LeaveAlertReceipt.self,
            configurations: ModelConfiguration(isStoredInMemoryOnly: true)
        )
    }
}
