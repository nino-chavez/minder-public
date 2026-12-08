import Foundation
import Testing
@testable import Minder

@MainActor
struct TravelReadinessTests {
    @Test func classificationUsesTypedTimeMeaningsAndNeverTitleSimilarity() {
        let titleOnly = sourceEvidence(fields: [field(.title, value: .text("Flight NW 481"))])
        let ordinary = sourceEvidence(fields: [field(.start, value: .instant(minute(600)))])
        let flight = sourceEvidence(fields: [field(.departure, value: .instant(minute(900)))])
        let classifier = TravelActivityClassifier()

        #expect(classifier.classify(evidence: [titleOnly]) == .unresolved)
        #expect(classifier.classify(evidence: [ordinary]) == .ordinary)
        #expect(classifier.classify(evidence: [flight]) == .flight)
    }

    @Test func reviewedFlightWorksBackwardFromEarliestAirportMilestone() throws {
        let facts = facts(fields: standardFlightFields)
        let profile = try #require(makeProfile())
        let airport = try #require(reviewedAirport())

        let outcome = TravelReadinessPlanner().makeTarget(
            facts: facts,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .ready(target) = outcome else {
            Issue.record("Expected a ready travel target, received \(outcome)")
            return
        }

        #expect(target.milestone == .explicitAirportReady)
        #expect(target.airportReadyAt == minute(735))
        #expect(target.routeArrivalTarget == minute(695))
        #expect(target.boardingAt == minute(840))
        #expect(target.departureAt == minute(900))
        #expect(target.securityCheckInBufferSeconds == 30 * 60)
        #expect(target.parkingTransitBufferSeconds == 15 * 60)
        #expect(target.personalBufferSeconds == 25 * 60)
        #expect(!target.isDepartureFallback)
    }

    @Test func departureOnlyRequiresReviewedLeadAndStaysLabeledFallback() throws {
        let departureOnly = facts(fields: [field(.departure, value: .instant(minute(900)))])
        let airport = try #require(reviewedAirport())
        let noLead = try #require(makeProfile(preferredLeadMinutes: nil))

        let blocked = TravelReadinessPlanner().makeTarget(
            facts: departureOnly,
            profile: noLead,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        #expect(blocked == .blocked([.missingReviewedDepartureLead]))

        let withLead = try #require(makeProfile(preferredLeadMinutes: 120))
        let fallback = TravelReadinessPlanner().makeTarget(
            facts: departureOnly,
            profile: withLead,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .ready(target) = fallback else {
            Issue.record("Expected a reviewed departure fallback")
            return
        }
        #expect(target.milestone == .reviewedDepartureLead)
        #expect(target.airportReadyAt == minute(780))
        #expect(target.routeArrivalTarget == minute(740))
        #expect(target.isDepartureFallback)
    }

    @Test func flightScopedAirportAndProfileCannotBeReusedForAnotherFlight() throws {
        let otherTarget = ExactTargetIdentity(kind: .calendarEvent, opaqueID: "another-flight")
        let facts = facts(fields: standardFlightFields)
        let profile = try #require(makeProfile())
        let wrongAirport = try #require(reviewedAirport(boundTarget: otherTarget))

        let airportMismatch = TravelReadinessPlanner().makeTarget(
            facts: facts,
            profile: profile,
            airport: wrongAirport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .blocked(airportReasons) = airportMismatch else {
            Issue.record("An airport reviewed for another flight must block")
            return
        }
        #expect(airportReasons.contains(.mismatchedReviewedAirport))

        let airport = try #require(reviewedAirport())
        let wrongProfile = try #require(makeProfile(scope: .thisFlight(otherTarget)))
        let profileMismatch = TravelReadinessPlanner().makeTarget(
            facts: facts,
            profile: wrongProfile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .blocked(profileReasons) = profileMismatch else {
            Issue.record("A readiness profile reviewed for another flight must block")
            return
        }
        #expect(profileReasons.contains(.mismatchedReadinessProfile))
    }

    @Test func conflictsInvalidValuesStalenessAndOpenAssumptionsFailClosed() throws {
        let conflictingEvidence = [
            sourceEvidence(fields: standardFlightFields),
            sourceEvidence(
                id: UUID(uuidString: "10000000-0000-4000-8000-000000000099")!,
                sourceVersion: "trip-v2",
                fields: [field(.departure, value: .instant(minute(930)), fingerprint: "departure-conflict")]
            )
        ]
        let conflictFacts = FlightReadinessFactsBuilder().build(
            exactTarget: exactTarget,
            evidence: conflictingEvidence
        )
        let profile = try #require(makeProfile())
        let airport = try #require(reviewedAirport())
        let conflict = TravelReadinessPlanner().makeTarget(
            facts: conflictFacts,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .blocked(conflictReasons) = conflict else {
            Issue.record("A material source conflict must block")
            return
        }
        #expect(conflictReasons.contains(.conflictingFact(.departure)))

        let wrongOccurrence = SourceEvidence(
            id: SourceEvidenceID(rawValue: UUID(uuidString: "10000000-0000-4000-8000-000000000098")!),
            configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "travel-calendar"),
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: "opaque-travel-calendar"),
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: "another-flight"),
            recordKind: .calendarEvent,
            fieldEvidence: standardFlightFields,
            observedAt: minute(350),
            sourceVersion: "calendar-v1"
        )
        let mismatchedFacts = FlightReadinessFactsBuilder().build(
            exactTarget: exactTarget,
            evidence: [wrongOccurrence]
        )
        let mismatch = TravelReadinessPlanner().makeTarget(
            facts: mismatchedFacts,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .blocked(mismatchReasons) = mismatch else {
            Issue.record("Evidence from another occurrence must block")
            return
        }
        #expect(mismatchReasons.contains(.mismatchedTargetEvidence))

        let invalidFacts = facts(fields: [field(.boarding, value: .text("2:00 PM"))])
        let invalid = TravelReadinessPlanner().makeTarget(
            facts: invalidFacts,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        #expect(invalid == .blocked([.invalidFact(.boarding)]))

        let stale = TravelReadinessPlanner().makeTarget(
            facts: facts(fields: standardFlightFields),
            profile: profile,
            airport: airport,
            now: minute(500),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .blocked(staleReasons) = stale else {
            Issue.record("Stale flight evidence must block")
            return
        }
        #expect(staleReasons.contains(.staleFact(.airportReady)))
        #expect(staleReasons.contains(.staleFact(.departure)))

        let unresolvedProfile = try #require(
            makeProfile(unresolved: [.bagPlan, .domesticity])
        )
        let unresolved = TravelReadinessPlanner().makeTarget(
            facts: facts(fields: standardFlightFields),
            profile: unresolvedProfile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        #expect(unresolved == .needsReview([.bagPlan, .domesticity]))
    }

    @Test func sourceFingerprintChangeInvalidatesThePriorTarget() throws {
        let original = facts(fields: standardFlightFields)
        let corrected = facts(fields: standardFlightFields.map { field in
            guard field.meaning == .boarding else { return field }
            return self.field(
                .boarding,
                value: .instant(minute(835)),
                fingerprint: "boarding-corrected-v2"
            )
        })

        #expect(original.evidenceSignature != corrected.evidenceSignature)
        let profile = try #require(makeProfile())
        let airport = try #require(reviewedAirport())
        guard case let .ready(originalTarget) = TravelReadinessPlanner().makeTarget(
            facts: original,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        ), case let .ready(correctedTarget) = TravelReadinessPlanner().makeTarget(
            facts: corrected,
            profile: profile,
            airport: airport,
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        ) else {
            Issue.record("Expected both reviewed fact sets to produce targets")
            return
        }
        #expect(originalTarget.evidenceSignature != correctedTarget.evidenceSignature)
    }

    @Test func routeEstimateAndLeaveAlertMustMatchTheReviewedEvidence() throws {
        let target = try readyTarget()
        let calculatedAt = minute(370)
        let estimate = TravelEstimate(
            occurrenceKey: target.exactTarget.opaqueID,
            destinationFingerprint: target.destination.fingerprintSource,
            expectedTravelSeconds: 55 * 60,
            distanceMeters: 50_000,
            expectedDepartureDate: minute(640),
            expectedArrivalDate: target.routeArrivalTarget,
            calculatedAt: calculatedAt,
            readinessEvidenceSignature: target.evidenceSignature,
            readinessMilestone: target.milestone
        )
        let plan = try TravelReadinessPlan(
            target: target,
            routeEstimate: estimate,
            generatedAt: calculatedAt
        )
        #expect(plan.leaveBy == minute(640))

        let missingEvidenceTarget = replacing(target, sourceEvidenceIDs: [])
        #expect(throws: TravelReadinessPlanError.missingSourceEvidence) {
            _ = try TravelReadinessPlan(target: missingEvidenceTarget, routeEstimate: estimate, generatedAt: calculatedAt)
        }
        let evidenceID = try #require(target.sourceEvidenceIDs.first)
        let duplicateEvidenceTarget = replacing(target, sourceEvidenceIDs: [evidenceID, evidenceID])
        #expect(throws: TravelReadinessPlanError.duplicateSourceEvidence) {
            _ = try TravelReadinessPlan(target: duplicateEvidenceTarget, routeEstimate: estimate, generatedAt: calculatedAt)
        }

        let activity = flightActivity(target: target)
        let alert = try LeaveAlertPlanner.plan(
            activity: activity,
            estimate: estimate,
            readinessTarget: target,
            now: minute(375)
        )
        #expect(alert.leaveBy == minute(640))

        #expect(throws: TravelReadinessPlanError.staleReadinessEvidence) {
            _ = try TravelReadinessPlan(
                target: target,
                routeEstimate: estimate,
                generatedAt: minute(410)
            )
        }
        #expect(throws: LeaveAlertPlanError.readinessEvidenceStale) {
            _ = try LeaveAlertPlanner.plan(
                activity: activity,
                estimate: estimate,
                readinessTarget: target,
                now: minute(410)
            )
        }

        #expect(throws: LeaveAlertPlanError.estimateArrivalDoesNotMatch) {
            _ = try LeaveAlertPlanner.plan(activity: activity, estimate: estimate, now: minute(375))
        }

        let wrongSignature = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt,
            readinessEvidenceSignature: "changed",
            readinessMilestone: estimate.readinessMilestone
        )
        #expect(throws: TravelReadinessPlanError.evidenceMismatch) {
            _ = try TravelReadinessPlan(
                target: target,
                routeEstimate: wrongSignature,
                generatedAt: calculatedAt
            )
        }

        let wrongOccurrence = TravelEstimate(
            occurrenceKey: "another-flight",
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt,
            readinessEvidenceSignature: estimate.readinessEvidenceSignature,
            readinessMilestone: estimate.readinessMilestone
        )
        #expect(throws: TravelReadinessPlanError.occurrenceMismatch) {
            _ = try TravelReadinessPlan(target: target, routeEstimate: wrongOccurrence, generatedAt: calculatedAt)
        }

        let wrongDestination = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: "different-destination",
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt,
            readinessEvidenceSignature: estimate.readinessEvidenceSignature,
            readinessMilestone: estimate.readinessMilestone
        )
        #expect(throws: TravelReadinessPlanError.destinationMismatch) {
            _ = try TravelReadinessPlan(target: target, routeEstimate: wrongDestination, generatedAt: calculatedAt)
        }

        let wrongArrival = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate.addingTimeInterval(60),
            calculatedAt: estimate.calculatedAt,
            readinessEvidenceSignature: estimate.readinessEvidenceSignature,
            readinessMilestone: estimate.readinessMilestone
        )
        #expect(throws: TravelReadinessPlanError.arrivalTargetMismatch) {
            _ = try TravelReadinessPlan(target: target, routeEstimate: wrongArrival, generatedAt: calculatedAt)
        }

        let wrongMilestone = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: estimate.calculatedAt,
            readinessEvidenceSignature: estimate.readinessEvidenceSignature,
            readinessMilestone: target.milestone == .boarding ? .gateReady : .boarding
        )
        #expect(throws: TravelReadinessPlanError.milestoneMismatch) {
            _ = try TravelReadinessPlan(
                target: target,
                routeEstimate: wrongMilestone,
                generatedAt: calculatedAt
            )
        }

        let futureEstimate = TravelEstimate(
            occurrenceKey: estimate.occurrenceKey,
            destinationFingerprint: estimate.destinationFingerprint,
            expectedTravelSeconds: estimate.expectedTravelSeconds,
            distanceMeters: estimate.distanceMeters,
            expectedDepartureDate: estimate.expectedDepartureDate,
            expectedArrivalDate: estimate.expectedArrivalDate,
            calculatedAt: calculatedAt.addingTimeInterval(1),
            readinessEvidenceSignature: estimate.readinessEvidenceSignature,
            readinessMilestone: estimate.readinessMilestone
        )
        #expect(throws: TravelReadinessPlanError.staleEstimate) {
            _ = try TravelReadinessPlan(target: target, routeEstimate: futureEstimate, generatedAt: calculatedAt)
        }
    }

    private var exactTarget: ExactTargetIdentity {
        let identity = ActivityIdentity(
            calendarIdentifier: "travel",
            sourceEventIdentifier: "nw481",
            occurrenceStart: minute(900)
        )
        return ExactTargetIdentity(kind: .calendarEvent, opaqueID: identity.occurrenceKey)
    }

    private var standardFlightFields: [FieldEvidence] {
        [
            field(.departure, value: .instant(minute(900))),
            field(.boarding, value: .instant(minute(840))),
            field(.checkInDeadline, value: .instant(minute(765))),
            field(.airportReady, value: .instant(minute(735)))
        ]
    }

    private func facts(fields: [FieldEvidence]) -> FlightReadinessFacts {
        FlightReadinessFactsBuilder().build(
            exactTarget: exactTarget,
            evidence: [sourceEvidence(fields: fields)]
        )
    }

    private func makeProfile(
        preferredLeadMinutes: Int? = 120,
        unresolved: Set<TravelReadinessAssumption> = [],
        scope: TravelReadinessProfileScope? = nil
    ) -> ReadinessProfile? {
        let preferred = preferredLeadMinutes.flatMap { minutes in
            ReviewedReadinessDuration(
                evidence: field(.airportReady, value: .durationSeconds(minutes * 60), kind: .reviewedValue),
                expectedMeaning: .airportReady
            )
        }
        guard let security = ReviewedReadinessDuration(
            evidence: field(.securityCheckInBuffer, value: .durationSeconds(30 * 60), kind: .reviewedValue),
            expectedMeaning: .securityCheckInBuffer
        ), let parking = ReviewedReadinessDuration(
            evidence: field(.parkingTransitBuffer, value: .durationSeconds(15 * 60), kind: .reviewedValue),
            expectedMeaning: .parkingTransitBuffer
        ), let personal = ReviewedReadinessDuration(
            evidence: field(.personalBuffer, value: .durationSeconds(25 * 60), kind: .reviewedValue),
            expectedMeaning: .personalBuffer
        ) else {
            return nil
        }

        return ReadinessProfile(
            scope: scope ?? .thisFlight(exactTarget),
            preferredAirportArrivalLead: preferred,
            securityCheckInBuffer: security,
            parkingTransitBuffer: parking,
            personalBuffer: personal,
            unresolvedAssumptions: unresolved,
            reviewedAt: minute(350)
        )
    }

    private func reviewedAirport(
        boundTarget: ExactTargetIdentity? = nil
    ) -> ReviewedAirportDestination? {
        ReviewedAirportDestination(
            exactTarget: boundTarget ?? exactTarget,
            destination: ExactDestination(
                name: "Lakeside International Airport",
                displayAddress: "1 Terminal Way",
                latitude: 41.9742,
                longitude: -87.9073
            ),
            evidence: field(
                .location,
                value: .text("Lakeside International Airport"),
                kind: .reviewedValue
            ),
            reviewedAt: minute(350)
        )
    }

    private func readyTarget() throws -> TravelReadinessTarget {
        let outcome = TravelReadinessPlanner().makeTarget(
            facts: facts(fields: standardFlightFields),
            profile: try #require(makeProfile()),
            airport: try #require(reviewedAirport()),
            now: minute(360),
            maximumEvidenceAge: 60 * 60
        )
        guard case let .ready(target) = outcome else {
            throw ReadinessTestError.targetNotReady
        }
        return target
    }

    private func replacing(
        _ target: TravelReadinessTarget,
        sourceEvidenceIDs: [SourceEvidenceID]
    ) -> TravelReadinessTarget {
        TravelReadinessTarget(
            exactTarget: target.exactTarget,
            milestone: target.milestone,
            airportReadyAt: target.airportReadyAt,
            routeArrivalTarget: target.routeArrivalTarget,
            destination: target.destination,
            departureAt: target.departureAt,
            boardingAt: target.boardingAt,
            checkInDeadlineAt: target.checkInDeadlineAt,
            bagDropDeadlineAt: target.bagDropDeadlineAt,
            securityCheckInBufferSeconds: target.securityCheckInBufferSeconds,
            parkingTransitBufferSeconds: target.parkingTransitBufferSeconds,
            personalBufferSeconds: target.personalBufferSeconds,
            isDepartureFallback: target.isDepartureFallback,
            sourceEvidenceIDs: sourceEvidenceIDs,
            evidenceSignature: target.evidenceSignature,
            oldestSourceObservationAt: target.oldestSourceObservationAt,
            sourceEvidenceFreshThrough: target.sourceEvidenceFreshThrough
        )
    }

    private func flightActivity(target: TravelReadinessTarget) -> ActivityOccurrence {
        let start = target.departureAt ?? minute(900)
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "travel",
                sourceEventIdentifier: "nw481",
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "airplane",
            color: .sky,
            title: "NW 481",
            start: start,
            end: start.addingTimeInterval(2 * 60 * 60),
            locationName: target.destination.name,
            locationAddress: target.destination.displayAddress,
            packingItems: [],
            notes: [],
            exactDestination: target.destination
        )
    }

    private func sourceEvidence(
        id: UUID = UUID(uuidString: "10000000-0000-4000-8000-000000000010")!,
        sourceVersion: String = "calendar-v1",
        fields: [FieldEvidence]
    ) -> SourceEvidence {
        SourceEvidence(
            id: SourceEvidenceID(rawValue: id),
            configuredSourceScopeID: ConfiguredSourceScopeID(rawValue: "travel-calendar"),
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: "opaque-travel-calendar"),
            occurrenceIdentity: OpaqueOccurrenceIdentity(rawValue: exactTarget.opaqueID),
            recordKind: .calendarEvent,
            fieldEvidence: fields,
            observedAt: minute(350),
            sourceVersion: sourceVersion
        )
    }

    private func field(
        _ meaning: SourceFieldMeaning,
        value: SourceFieldValue,
        kind: FieldEvidenceKind = .sourceField,
        fingerprint: String? = nil
    ) -> FieldEvidence {
        FieldEvidence(
            meaning: meaning,
            kind: kind,
            opaqueFieldReference: "field-\(meaning.rawValue)",
            valueFingerprint: fingerprint ?? "fingerprint-\(meaning.rawValue)-\(String(describing: value))",
            value: value,
            visibility: .activeView,
            observedAt: minute(350),
            sourceVersion: "evidence-v1"
        )
    }

    private func minute(_ value: Int) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000 + TimeInterval(value * 60))
    }
}

private enum ReadinessTestError: Error {
    case targetNotReady
}
