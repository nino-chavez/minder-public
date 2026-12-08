import Foundation
import Testing
@testable import Minder

@MainActor
struct LiveTravelProviderContractTests {
    private let now = Date(timeIntervalSince1970: 1_801_000_000)

    @Test(arguments: [TravelItinerarySegmentKind.flight, .lodging, .rail, .rentalCar, .groundTransfer])
    func providerNeutralCoverageSupportsEachLiveTravelFamily(_ itineraryKind: TravelItinerarySegmentKind) throws {
        let target = try exactTarget(for: itineraryKind)
        let response = try response(target: target, provider: try provider(covering: target.segmentKind), fact: try fact(for: target))
        #expect(LiveTravelFixtureValidator.review(response, for: target, now: now) == .current(response))
    }

    @Test func partialCoverageIsUnsupportedWithoutGuessingAnotherProvider() throws {
        let flight = try exactTarget(for: .flight)
        let lodging = try exactTarget(for: .lodging)
        let flightOnly = try provider(covering: .flight)
        let response = try response(target: lodging, provider: flightOnly)
        #expect(LiveTravelFixtureValidator.review(response, for: lodging, now: now) == .unsupported)
        #expect(flight.segmentKind != lodging.segmentKind)
    }

    @Test func targetProviderAndVersionMismatchAreRejected() throws {
        let target = try exactTarget(for: .flight)
        let otherTarget = try exactTarget(for: .rail)
        let provider = try provider(covering: .flight)
        let valid = try response(target: target, provider: provider)
        #expect(LiveTravelFixtureValidator.review(valid, for: otherTarget, now: now) == .rejected)

        let wrongVersion = try response(target: target, provider: provider, targetVersion: "other-version")
        #expect(LiveTravelFixtureValidator.review(wrongVersion, for: target, now: now) == .rejected)

        let otherProvider = try LiveTravelProviderIdentity(providerID: "provider-other", catalogVersion: provider.catalogVersion, coverage: provider.coverage, supportedHandoffOperations: provider.supportedHandoffOperations)
        let providerMismatch = try response(target: target, provider: otherProvider)
        #expect(LiveTravelFixtureValidator.review(providerMismatch, for: target, now: now) == .rejected)
    }

    @Test func unsupportedFactMilestoneAndEvidenceFailClosed() throws {
        let target = try exactTarget(for: .lodging)
        let provider = try provider(covering: .lodging)
        let unsupported = try LiveTravelFact(kind: .gate, value: "A1", evidence: try evidence(for: target))
        let unsupportedResponse = try response(target: target, provider: provider, fact: unsupported)
        #expect(LiveTravelFixtureValidator.review(unsupportedResponse, for: target, now: now) == .rejected)

        let foreignEvidence = try LiveTravelFieldEvidence(sourceEvidenceID: "unknown", sourceID: target.occurrence.sourceID, sourceEvidenceVersion: nil, observedAt: now.addingTimeInterval(-20))
        let wrongEvidence = try LiveTravelFact(kind: .checkInTime, value: "15:00", evidence: foreignEvidence)
        let wrongEvidenceResponse = try response(target: target, provider: provider, fact: wrongEvidence)
        #expect(LiveTravelFixtureValidator.review(wrongEvidenceResponse, for: target, now: now) == .rejected)
    }

    @Test func futureObservationExpiryAndInvalidCorrectionFailClosed() throws {
        let target = try exactTarget(for: .flight)
        let provider = try provider(covering: .flight)
        let future = try response(target: target, provider: provider, observedAt: now.addingTimeInterval(1), retrievedAt: now.addingTimeInterval(2), expiresAt: now.addingTimeInterval(60))
        #expect(LiveTravelFixtureValidator.review(future, for: target, now: now) == .rejected)

        let expired = try response(target: target, provider: provider, expiresAt: now)
        #expect(LiveTravelFixtureValidator.review(expired, for: target, now: now) == .stale(lastReviewed: nil))
        #expect(throws: LiveTravelProviderContractError.invalidCorrectionLineage) {
            try response(target: target, provider: provider, responseID: "same", replacesResponseID: "same")
        }
    }

    @Test func globalSemanticsRejectCrossKindCoverageEvenWhenAProviderClaimsIt() throws {
        #expect(throws: LiveTravelProviderContractError.invalidSemanticCoverage(.lodging)) {
            try LiveTravelProviderCoverage(segmentKind: .lodging, factKinds: [.gate], milestones: [])
        }
        #expect(throws: LiveTravelProviderContractError.invalidSemanticCoverage(.flight)) {
            try LiveTravelProviderCoverage(segmentKind: .flight, factKinds: [.returnTime], milestones: [.returnAt])
        }
        #expect(throws: LiveTravelProviderContractError.invalidSemanticCoverage(.groundTransport)) {
            try LiveTravelProviderCoverage(segmentKind: .groundTransport, factKinds: [.checkOutTime], milestones: [.checkInDeadline])
        }
    }

    @Test func fieldEvidenceVersionAndBoundedFreshnessFailClosed() throws {
        let target = try exactTarget(for: .flight)
        let provider = try provider(covering: .flight)
        let binding = try #require(target.sourceEvidence.first)
        let wrongVersionEvidence = try LiveTravelFieldEvidence(sourceEvidenceID: binding.id, sourceID: binding.sourceID, sourceEvidenceVersion: "changed-version", observedAt: now.addingTimeInterval(-20))
        let wrongVersionFact = try LiveTravelFact(kind: .operationalStatus, value: "on time", evidence: wrongVersionEvidence)
        #expect(LiveTravelFixtureValidator.review(try response(target: target, provider: provider, fact: wrongVersionFact), for: target, now: now) == .rejected)

        let excessiveExpiry = try response(target: target, provider: provider, expiresAt: now.addingTimeInterval(901))
        #expect(LiveTravelFixtureValidator.review(excessiveExpiry, for: target, now: now) == .rejected)
        let oldObservation = try response(target: target, provider: provider, observedAt: now.addingTimeInterval(-901))
        #expect(LiveTravelFixtureValidator.review(oldObservation, for: target, now: now) == .stale(lastReviewed: nil))
    }

    @Test func fieldEvidenceMustFallWithinTheResponseFreshnessWindow() throws {
        let target = try exactTarget(for: .flight)
        let provider = try provider(covering: .flight)
        let responseObservedAt = now.addingTimeInterval(-30)
        let binding = try #require(target.sourceEvidence.first)
        func field(_ kind: LiveTravelFactKind, observedAt: Date) throws -> LiveTravelFact {
            try .init(kind: kind, value: "reviewed", evidence: .init(sourceEvidenceID: binding.id, sourceID: binding.sourceID, sourceEvidenceVersion: binding.version, observedAt: observedAt))
        }

        let atBoundary = try response(target: target, provider: provider, fact: field(.operationalStatus, observedAt: responseObservedAt), observedAt: responseObservedAt)
        #expect(LiveTravelFixtureValidator.review(atBoundary, for: target, now: now) == .current(atBoundary))

        let oldField = try response(target: target, provider: provider, fact: field(.operationalStatus, observedAt: responseObservedAt.addingTimeInterval(-1)), observedAt: responseObservedAt)
        #expect(LiveTravelFixtureValidator.review(oldField, for: target, now: now) == .stale(lastReviewed: nil))

        let mixed = try response(target: target, provider: provider, facts: [field(.operationalStatus, observedAt: responseObservedAt), field(.departureTime, observedAt: responseObservedAt.addingTimeInterval(-1))], observedAt: responseObservedAt)
        #expect(LiveTravelFixtureValidator.review(mixed, for: target, now: now) == .stale(lastReviewed: nil))
    }

    @Test func changedSourceEvidenceCannotRemainCurrentAndCannotUseCorrectionLineage() throws {
        let original = try exactTarget(for: .flight)
        let originalBinding = try #require(original.sourceEvidence.first)
        let changedBinding = LiveTravelSourceEvidenceBinding(id: originalBinding.id, sourceID: original.occurrence.sourceID, version: "v2")
        let changed = try LiveTravelTarget(segmentID: original.segmentID, segmentKind: original.segmentKind, providerID: original.providerID, occurrence: original.occurrence, sourceEvidence: [changedBinding])
        let provider = try provider(covering: .flight)
        let oldResponse = try response(target: original, provider: provider, responseID: "old")
        let newlyObserved = try response(target: changed, provider: provider, responseID: "new")
        #expect(LiveTravelFixtureValidator.review(newlyObserved, for: changed, now: now, lastReviewed: oldResponse) == .changed(newlyObserved))

        let falseCorrection = try response(target: changed, provider: provider, responseID: "new-correction", replacesResponseID: "old")
        #expect(LiveTravelFixtureValidator.review(falseCorrection, for: changed, now: now, lastReviewed: oldResponse) == .rejected)
    }

    @Test func stateAndOfflineFallbackRemainDistinct() throws {
        let target = try exactTarget(for: .rail)
        let provider = try provider(covering: .rail)
        let reviewed = try response(target: target, provider: provider, responseID: "old", state: .current)
        let unavailable = try response(target: target, provider: provider, responseID: "unavailable", state: .unavailable)
        let cancelled = try response(target: target, provider: provider, responseID: "cancelled", state: .cancelled)
        let changed = try response(target: target, provider: provider, responseID: "changed", state: .changed)
        let recovered = try response(target: target, provider: provider, responseID: "recovered", state: .recovered)
        #expect(LiveTravelFixtureValidator.review(unavailable, for: target, now: now, lastReviewed: reviewed) == .unavailable(lastReviewed: reviewed))
        #expect(LiveTravelFixtureValidator.review(cancelled, for: target, now: now) == .cancelled(cancelled))
        #expect(LiveTravelFixtureValidator.review(changed, for: target, now: now) == .changed(changed))
        #expect(LiveTravelFixtureValidator.review(recovered, for: target, now: now) == .recovered(recovered))
        let uncertain = try response(target: target, provider: provider, responseID: "uncertain", state: .uncertain)
        #expect(LiveTravelFixtureValidator.review(uncertain, for: target, now: now) == .uncertain)
    }

    @Test func replayAndCollisionAreBoundToTheWholeResponse() throws {
        let target = try exactTarget(for: .rentalCar)
        let provider = try provider(covering: .rentalCar)
        let original = try response(target: target, provider: provider, responseID: "response-a")
        #expect(LiveTravelFixtureValidator.review(original, for: target, now: now, lastReviewed: original) == .replay)
        let altered = try response(target: target, provider: provider, responseID: "response-a", state: .changed)
        #expect(LiveTravelFixtureValidator.review(altered, for: target, now: now, lastReviewed: original) == .collision)
    }

    @Test func correctionLineageMustBindProviderTargetOccurrenceVersionAndPriorResponse() throws {
        let target = try exactTarget(for: .rentalCar)
        let provider = try provider(covering: .rentalCar)
        let prior = try response(target: target, provider: provider, responseID: "prior")
        let validCorrection = try response(target: target, provider: provider, responseID: "corrected", state: .changed, replacesResponseID: "prior")
        #expect(LiveTravelFixtureValidator.review(validCorrection, for: target, now: now, lastReviewed: prior) == .changed(validCorrection))

        let wrongPrior = try response(target: target, provider: provider, responseID: "wrong-prior", state: .changed, replacesResponseID: "not-prior")
        #expect(LiveTravelFixtureValidator.review(wrongPrior, for: target, now: now, lastReviewed: prior) == .rejected)
        let otherProvider = try LiveTravelProviderIdentity(providerID: "provider-other", catalogVersion: provider.catalogVersion, coverage: provider.coverage, supportedHandoffOperations: provider.supportedHandoffOperations)
        let providerChangedPrior = try response(target: target, provider: otherProvider, responseID: "provider-prior")
        #expect(LiveTravelFixtureValidator.review(validCorrection, for: target, now: now, lastReviewed: providerChangedPrior) == .rejected)
    }

    @Test func specialistHandoffRequiresExactSuppliedHTTPSAndProductionStaysUnavailable() throws {
        let target = try exactTarget(for: .groundTransfer)
        let provider = try provider(covering: .groundTransport)
        #expect(throws: LiveTravelProviderContractError.invalidHandoff) {
            try SpecialistTravelHandoff(provider: provider, target: target, operation: .viewStatus, suppliedURL: URL(string: "http://provider.invalid/anything")!, validatedAt: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(60), now: now)
        }
        let noHandoffAuthority = try LiveTravelProviderIdentity(providerID: provider.providerID, catalogVersion: provider.catalogVersion, coverage: provider.coverage)
        #expect(throws: LiveTravelProviderContractError.invalidHandoff) {
            try SpecialistTravelHandoff(provider: noHandoffAuthority, target: target, operation: .viewStatus, suppliedURL: URL(string: "https://provider.invalid/exact-reviewed-destination")!, validatedAt: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(60), now: now)
        }
        let handoff = try SpecialistTravelHandoff(provider: provider, target: target, operation: .viewStatus, suppliedURL: URL(string: "https://provider.invalid/exact-reviewed-destination")!, validatedAt: now.addingTimeInterval(-1), validThrough: now.addingTimeInterval(60), now: now)
        #expect(LiveTravelRuntimeBoundary.authority() == nil)
        #expect(LiveTravelRuntimeBoundary.handoffAvailability(for: handoff, now: now) == .unavailable(lastReviewed: nil))
    }

    @Test func unsupportedItineraryKindsNeverBecomeFlights() throws {
        let note = try TravelItineraryFixtures.segment(kind: .note, sortOrdinal: 0, moments: [])
        #expect(throws: LiveTravelProviderContractError.unsupportedSegment(.note)) {
            try LiveTravelTarget(segment: note, providerID: "provider-generic")
        }
    }

    private func exactTarget(for kind: TravelItinerarySegmentKind) throws -> LiveTravelTarget {
        try .init(segment: try segment(for: kind), providerID: "provider-generic")
    }

    private func segment(for kind: TravelItinerarySegmentKind) throws -> TravelItinerarySegment {
        let moments: [TravelItineraryMoment]
        switch kind {
        case .flight: moments = [try moment(.departure, 60), try moment(.arrival, 120)]
        case .lodging: moments = [try moment(.checkInOpens, 60), try moment(.checkOut, 2_000)]
        case .rail: moments = [try moment(.departure, 60), try moment(.arrival, 120)]
        case .rentalCar: moments = [try moment(.pickup, 60), try moment(.returnAt, 120)]
        case .groundTransfer: moments = [try moment(.pickup, 60), try moment(.arrival, 120)]
        default: moments = []
        }
        return try TravelItineraryFixtures.segment(kind: kind, sortOrdinal: 0, moments: moments)
    }

    private func moment(_ kind: TravelItineraryMomentKind, _ minutes: TimeInterval) throws -> TravelItineraryMoment {
        try TravelItineraryFixtures.moment(kind, minutes)
    }

    private func provider(covering kind: LiveTravelSegmentKind) throws -> LiveTravelProviderIdentity {
        let facts: Set<LiveTravelFactKind>
        let milestones: Set<LiveTravelMilestone>
        switch kind {
        case .flight: facts = [.operationalStatus, .cancellation, .departureTime, .arrivalTime, .boardingTime, .gate]; milestones = [.boarding, .departure, .arrival]
        case .lodging: facts = [.operationalStatus, .cancellation, .checkInTime, .checkOutTime]; milestones = [.checkInOpens, .checkInDeadline]
        case .rail: facts = [.operationalStatus, .cancellation, .departureTime, .arrivalTime]; milestones = [.departure, .arrival]
        case .rentalCar: facts = [.operationalStatus, .cancellation, .pickupTime, .returnTime]; milestones = [.pickup, .returnAt]
        case .groundTransport: facts = [.operationalStatus, .cancellation, .pickupTime, .transferTime]; milestones = [.pickup, .arrival, .transferDeparture, .transferArrival]
        }
        return try .init(providerID: "provider-generic", catalogVersion: "catalog-v1", coverage: [try .init(segmentKind: kind, factKinds: facts, milestones: milestones)], supportedHandoffOperations: [.viewStatus])
    }

    private func fact(for target: LiveTravelTarget) throws -> LiveTravelFact {
        let kind: LiveTravelFactKind = target.segmentKind == .lodging ? .checkInTime : .operationalStatus
        return try .init(kind: kind, value: "reviewed value", evidence: try evidence(for: target))
    }

    private func evidence(for target: LiveTravelTarget) throws -> LiveTravelFieldEvidence {
        let source = try #require(target.sourceEvidence.first)
        return try .init(sourceEvidenceID: source.id, sourceID: source.sourceID, sourceEvidenceVersion: source.version, observedAt: now.addingTimeInterval(-20))
    }

    private func response(
        target: LiveTravelTarget,
        provider: LiveTravelProviderIdentity,
        responseID: String = "response-a",
        targetVersion: String? = nil,
        state: LiveTravelUpdateState = .current,
        fact: LiveTravelFact? = nil,
        facts: [LiveTravelFact]? = nil,
        observedAt: Date? = nil,
        retrievedAt: Date? = nil,
        expiresAt: Date? = nil,
        replacesResponseID: String? = nil
    ) throws -> UntrustedLiveTravelResponse {
        try .init(responseID: responseID, provider: provider, target: target, targetVersion: targetVersion ?? target.occurrence.version, state: state, facts: facts ?? fact.map { [$0] } ?? [], observedAt: observedAt ?? now.addingTimeInterval(-30), retrievedAt: retrievedAt ?? now.addingTimeInterval(-10), expiresAt: expiresAt ?? now.addingTimeInterval(60), replacesResponseID: replacesResponseID)
    }
}
