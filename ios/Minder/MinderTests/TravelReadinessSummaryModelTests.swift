import Foundation
import Testing
@testable import Minder

@MainActor
struct TravelReadinessSummaryModelTests {
    @Test func sourceMilestonesNameTheOperationalTargetAndAppliedAllowance() {
        let cases: [(TravelReadinessMilestone, Date?, Date?, Date?, String)] = [
            (.checkInDeadline, minute(840), nil, nil, "check-in deadline"),
            (.bagDropDeadline, nil, minute(840), nil, "bag-drop deadline"),
            (.boarding, nil, nil, minute(840), "boarding time")
        ]

        for (milestone, checkInDeadlineAt, bagDropDeadlineAt, boardingAt, title) in cases {
            let target = makeTarget(
                milestone: milestone,
                boardingAt: boardingAt,
                departureAt: minute(900),
                checkInDeadlineAt: checkInDeadlineAt,
                bagDropDeadlineAt: bagDropDeadlineAt,
                securityMinutes: 30
            )
            let model = TravelReadinessSummaryModel(
                target: target,
                estimate: makeEstimate(for: target),
                now: minute(700)
            )

            #expect(model?.operationalTargetTitle == "Operational target: \(title)")
            #expect(model?.airportReadyAt == minute(810))
            #expect(model?.routeArrivalTarget == minute(770))
            #expect(model?.securityCheckInAllowanceDescription == "Airport target applies a 30 min security/check-in allowance.")
            #expect(model?.routeAndBufferDescription == "Apple Maps: 45 min · parking/transit: 15 min · personal buffer: 25 min")
        }
    }

    @Test func explicitAirportReadyDoesNotImplyASeparateSecurityAllowance() {
        let target = makeTarget(
            milestone: .explicitAirportReady,
            boardingAt: minute(840),
            departureAt: minute(900),
            securityMinutes: 30
        )
        let model = TravelReadinessSummaryModel(
            target: target,
            estimate: makeEstimate(for: target),
            now: minute(700)
        )

        #expect(model?.operationalTargetTitle == "Operational target: reviewed airport-arrival target")
        #expect(model?.airportReadyAt == minute(810))
        #expect(model?.routeArrivalTarget == minute(770))
        #expect(model?.boardingAt == minute(840))
        #expect(model?.departureAt == minute(900))
        #expect(model?.targetDerivation == "Airport target comes directly from the reviewed airport-arrival time.")
        #expect(model?.securityCheckInAllowanceDescription == nil)
    }

    @Test func departureOnlyFallbackIsExplicitAndDoesNotInventOperationalFacts() {
        let target = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: nil,
            departureAt: minute(900),
            isDepartureFallback: true,
            securityMinutes: 30
        )
        let model = TravelReadinessSummaryModel(
            target: target,
            estimate: makeEstimate(for: target),
            now: minute(700)
        )

        #expect(model?.isDepartureFallback == true)
        #expect(model?.operationalTargetTitle == "Departure-based fallback — reviewed assumptions")
        #expect(model?.boardingAt == nil)
        #expect(model?.departureAt == minute(900))
        #expect(model?.targetDerivation == "Departure-only fallback uses the reviewed lead time before departure.")
        #expect(model?.securityCheckInAllowanceDescription == nil)
    }

    @Test func forgedMilestoneShapesProduceNoLeaveTimeGuidance() {
        let missingBoarding = makeTarget(milestone: .boarding, boardingAt: nil)
        let missingCheckIn = makeTarget(milestone: .checkInDeadline, checkInDeadlineAt: nil)
        let missingBagDrop = makeTarget(milestone: .bagDropDeadline, bagDropDeadlineAt: nil)
        let fallbackBoarding = makeTarget(milestone: .boarding, isDepartureFallback: true)
        let nonFallbackDepartureLead = makeTarget(milestone: .reviewedDepartureLead, isDepartureFallback: false)
        let departureLeadWithBoarding = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: minute(840),
            isDepartureFallback: true
        )
        let departureLeadWithCheckIn = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: nil,
            checkInDeadlineAt: minute(830),
            isDepartureFallback: true
        )
        let departureLeadWithBagDrop = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: nil,
            bagDropDeadlineAt: minute(830),
            isDepartureFallback: true
        )
        let missingDepartureLead = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: nil,
            departureAt: nil,
            isDepartureFallback: true
        )
        let gateReady = makeTarget(milestone: .gateReady, boardingAt: nil)

        for target in [
            missingBoarding, missingCheckIn, missingBagDrop, fallbackBoarding,
            nonFallbackDepartureLead, departureLeadWithBoarding,
            departureLeadWithCheckIn, departureLeadWithBagDrop, missingDepartureLead,
            gateReady
        ] {
            #expect(TravelReadinessSummaryModel(target: target, estimate: makeEstimate(for: target), now: minute(700)) == nil)
        }
    }

    @Test func staleOrMismatchedEvidenceProducesNoLeaveTimeGuidance() {
        let target = makeTarget(milestone: .explicitAirportReady)
        let valid = makeEstimate(for: target)
        let wrongOccurrence = TravelEstimate(
            occurrenceKey: "another-flight",
            destinationFingerprint: valid.destinationFingerprint,
            expectedTravelSeconds: valid.expectedTravelSeconds,
            distanceMeters: valid.distanceMeters,
            expectedDepartureDate: valid.expectedDepartureDate,
            expectedArrivalDate: valid.expectedArrivalDate,
            calculatedAt: valid.calculatedAt,
            readinessEvidenceSignature: valid.readinessEvidenceSignature,
            readinessMilestone: valid.readinessMilestone
        )
        let staleTarget = makeTarget(
            milestone: .explicitAirportReady,
            sourceEvidenceFreshThrough: minute(699)
        )
        let staleEstimate = TravelEstimate(
            occurrenceKey: target.exactTarget.opaqueID,
            destinationFingerprint: target.destination.fingerprintSource,
            expectedTravelSeconds: 45 * 60,
            distanceMeters: 10_000,
            expectedDepartureDate: minute(725),
            expectedArrivalDate: target.routeArrivalTarget,
            calculatedAt: minute(90),
            readinessEvidenceSignature: target.evidenceSignature,
            readinessMilestone: target.milestone
        )

        #expect(TravelReadinessSummaryModel(target: target, estimate: wrongOccurrence, now: minute(700)) == nil)
        #expect(TravelReadinessSummaryModel(target: staleTarget, estimate: makeEstimate(for: staleTarget), now: minute(700)) == nil)
        #expect(TravelReadinessSummaryModel(target: target, estimate: staleEstimate, now: minute(700)) == nil)
    }

    @Test func forgedTimingArithmeticAndNegativeDurationsProduceNoLeaveTimeGuidance() {
        let wrongRouteTarget = makeTarget(
            milestone: .explicitAirportReady,
            routeArrivalTarget: minute(769)
        )
        let negativeParking = makeTarget(
            milestone: .explicitAirportReady,
            parkingTransitBufferSeconds: -1
        )
        let negativeSecurityCheckIn = makeTarget(
            milestone: .explicitAirportReady,
            securityMinutes: -1
        )
        let negativePersonal = makeTarget(
            milestone: .explicitAirportReady,
            personalBufferSeconds: -1
        )
        let wrongCheckInMath = makeTarget(
            milestone: .checkInDeadline,
            boardingAt: nil,
            checkInDeadlineAt: minute(840),
            airportReadyAt: minute(809)
        )
        let wrongBagDropMath = makeTarget(
            milestone: .bagDropDeadline,
            boardingAt: nil,
            bagDropDeadlineAt: minute(840),
            airportReadyAt: minute(809)
        )
        let wrongBoardingMath = makeTarget(
            milestone: .boarding,
            boardingAt: minute(840),
            airportReadyAt: minute(809)
        )
        let fallbackAtDeparture = makeTarget(
            milestone: .reviewedDepartureLead,
            boardingAt: nil,
            isDepartureFallback: true,
            airportReadyAt: minute(900),
            routeArrivalTarget: minute(860)
        )
        let negativeRouteEstimate = makeEstimate(for: makeTarget(milestone: .explicitAirportReady), expectedTravelSeconds: -1)
        let validTarget = makeTarget(milestone: .explicitAirportReady)

        for target in [wrongRouteTarget, negativeParking, negativeSecurityCheckIn, negativePersonal, wrongCheckInMath, wrongBagDropMath, wrongBoardingMath, fallbackAtDeparture] {
            #expect(TravelReadinessSummaryModel(target: target, estimate: makeEstimate(for: target), now: minute(700)) == nil)
        }
        #expect(TravelReadinessSummaryModel(target: validTarget, estimate: negativeRouteEstimate, now: minute(700)) == nil)
    }

    private func makeTarget(
        milestone: TravelReadinessMilestone,
        boardingAt: Date? = Date(timeIntervalSinceReferenceDate: 840 * 60),
        departureAt: Date? = Date(timeIntervalSinceReferenceDate: 900 * 60),
        checkInDeadlineAt: Date? = nil,
        bagDropDeadlineAt: Date? = nil,
        isDepartureFallback: Bool = false,
        securityMinutes: Int = 30,
        airportReadyAt: Date = Date(timeIntervalSinceReferenceDate: 810 * 60),
        routeArrivalTarget: Date = Date(timeIntervalSinceReferenceDate: 770 * 60),
        parkingTransitBufferSeconds: TimeInterval = 15 * 60,
        personalBufferSeconds: TimeInterval = 25 * 60,
        sourceEvidenceFreshThrough: Date = Date(timeIntervalSinceReferenceDate: 1_000 * 60)
    ) -> TravelReadinessTarget {
        TravelReadinessTarget(
            exactTarget: ExactTargetIdentity(kind: .calendarEvent, opaqueID: "flight-42"),
            milestone: milestone,
            airportReadyAt: airportReadyAt,
            routeArrivalTarget: routeArrivalTarget,
            destination: ExactDestination(
                name: "Minder International Airport",
                displayAddress: nil,
                latitude: 41.9742,
                longitude: -87.9073
            ),
            departureAt: departureAt,
            boardingAt: boardingAt,
            checkInDeadlineAt: checkInDeadlineAt,
            bagDropDeadlineAt: bagDropDeadlineAt,
            securityCheckInBufferSeconds: TimeInterval(securityMinutes * 60),
            parkingTransitBufferSeconds: parkingTransitBufferSeconds,
            personalBufferSeconds: personalBufferSeconds,
            isDepartureFallback: isDepartureFallback,
            sourceEvidenceIDs: [SourceEvidenceID(rawValue: UUID(uuidString: "10000000-0000-4000-8000-000000000042")!)],
            evidenceSignature: "travel-evidence-v1",
            oldestSourceObservationAt: minute(600),
            sourceEvidenceFreshThrough: sourceEvidenceFreshThrough
        )
    }

    private func makeEstimate(
        for target: TravelReadinessTarget,
        expectedTravelSeconds: TimeInterval = 45 * 60
    ) -> TravelEstimate {
        TravelEstimate(
            occurrenceKey: target.exactTarget.opaqueID,
            destinationFingerprint: target.destination.fingerprintSource,
            expectedTravelSeconds: expectedTravelSeconds,
            distanceMeters: 10_000,
            expectedDepartureDate: minute(725),
            expectedArrivalDate: target.routeArrivalTarget,
            calculatedAt: minute(695),
            readinessEvidenceSignature: target.evidenceSignature,
            readinessMilestone: target.milestone
        )
    }

    private func minute(_ value: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(value * 60))
    }
}
