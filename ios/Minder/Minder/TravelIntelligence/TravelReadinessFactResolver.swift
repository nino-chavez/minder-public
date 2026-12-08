import Foundation

/// Read-only resolution from one exact, current source fact set to a target that
/// the existing readiness plan can verify. This type does not fetch, infer, or
/// write source data.
struct TravelReadinessFactResolver {

    enum Result: Equatable, Sendable {
        case ready(TravelReadinessTarget)
        case unresolved(Set<Reason>)
    }

    enum Reason: Equatable, Hashable, Sendable {
        case mismatchedTargetEvidence
        case conflictingFact(SourceFieldMeaning)
        case invalidFact(SourceFieldMeaning)
        case staleFact(SourceFieldMeaning)
        case missingReviewedAirport
        case mismatchedReviewedAirport
        case mismatchedReadinessProfile
        case unresolvedAssumptions(Set<TravelReadinessAssumption>)
        case invalidDuration(SourceFieldMeaning)
        case invalidOrdering(earlier: SourceFieldMeaning, later: SourceFieldMeaning)
        case missingOperationalMilestone
        case missingReviewedDepartureLead
        /// The frozen target has no `gateReadyAt`, so a gate timestamp cannot
        /// be carried and revalidated honestly by this contract.
        case requiresGateReadyTargetContract
    }

    func resolve(
        facts: FlightReadinessFacts,
        profile: ReadinessProfile,
        airport: ReviewedAirportDestination?,
        now: Date,
        maximumEvidenceAge: TimeInterval
    ) -> Result {
        var reasons = Set(facts.conflicts.map(Reason.conflictingFact))
        reasons.formUnion(facts.invalidMeanings.map(Reason.invalidFact))
        if facts.hasTargetMismatch {
            reasons.insert(.mismatchedTargetEvidence)
        }
        guard maximumEvidenceAge >= 0 else {
            reasons.insert(.invalidDuration(.routeDuration))
            return .unresolved(reasons)
        }

        for fact in facts.operationalFacts where fact.isStale(at: now, after: maximumEvidenceAge) {
            reasons.insert(.staleFact(fact.meaning))
        }
        guard let airport else {
            reasons.insert(.missingReviewedAirport)
            return .unresolved(reasons)
        }
        if airport.exactTarget != facts.exactTarget {
            reasons.insert(.mismatchedReviewedAirport)
        }
        if !profile.scope.applies(to: facts.exactTarget, airport: airport.destination) {
            reasons.insert(.mismatchedReadinessProfile)
        }
        if !profile.unresolvedAssumptions.isEmpty {
            reasons.insert(.unresolvedAssumptions(profile.unresolvedAssumptions))
        }
        for duration in [
            profile.securityCheckInBuffer,
            profile.parkingTransitBuffer,
            profile.personalBuffer,
            profile.preferredAirportArrivalLead
        ].compactMap({ $0 }) where duration.seconds < 0 {
            reasons.insert(.invalidDuration(duration.meaning))
        }
        reasons.formUnion(orderingReasons(for: facts))
        guard reasons.isEmpty else { return .unresolved(reasons) }

        let securityBuffer = profile.securityCheckInBuffer.seconds
        let candidates = operationalCandidates(from: facts, securityBuffer: securityBuffer)
        let sourceCandidates = candidates.filter { $0.milestone != .reviewedDepartureLead }
        let selected: Candidate
        if let first = sourceCandidates.min(by: candidatePrecedes) {
            selected = first
        } else if let departure = facts.departure,
                  let lead = profile.preferredAirportArrivalLead {
            selected = .init(
                airportReadyAt: departure.value.addingTimeInterval(-lead.seconds),
                milestone: .reviewedDepartureLead,
                sourceFact: departure
            )
        } else if facts.departure != nil {
            return .unresolved([.missingReviewedDepartureLead])
        } else {
            return .unresolved([.missingOperationalMilestone])
        }

        // `TravelReadinessTarget` cannot retain a gate-ready fact. Refuse to
        // make an unverifiable target instead of treating an evidence ID as a time.
        guard selected.milestone != .gateReady else {
            return .unresolved([.requiresGateReadyTargetContract])
        }

        let routeArrivalTarget = selected.airportReadyAt
            .addingTimeInterval(-profile.parkingTransitBuffer.seconds)
            .addingTimeInterval(-profile.personalBuffer.seconds)
        let isDepartureFallback = selected.milestone == .reviewedDepartureLead
        let oldestObservation = facts.operationalFacts.map(\.observedAt).min() ?? .distantPast
        let signature = [
            facts.evidenceSignature,
            profile.evidenceSignature,
            airport.evidenceSignature,
            selected.milestone.rawValue
        ].joined(separator: "|")
        let operationalEvidenceIDs = Array(Set(
            facts.operationalFacts.flatMap(\.evidenceIDs)
        )).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString }

        return .ready(TravelReadinessTarget(
            exactTarget: facts.exactTarget,
            milestone: selected.milestone,
            airportReadyAt: selected.airportReadyAt,
            routeArrivalTarget: routeArrivalTarget,
            destination: airport.destination,
            departureAt: facts.departure?.value,
            boardingAt: facts.boarding?.value,
            checkInDeadlineAt: facts.checkInDeadline?.value,
            bagDropDeadlineAt: facts.bagDropDeadline?.value,
            securityCheckInBufferSeconds: securityBuffer,
            parkingTransitBufferSeconds: profile.parkingTransitBuffer.seconds,
            personalBufferSeconds: profile.personalBuffer.seconds,
            isDepartureFallback: isDepartureFallback,
            // Every operational fact contributes to the target's fields and
            // evidence signature, including a non-selected departure or
            // check-in fact. Bind all of their opaque IDs for revalidation.
            sourceEvidenceIDs: operationalEvidenceIDs,
            evidenceSignature: signature,
            oldestSourceObservationAt: oldestObservation,
            sourceEvidenceFreshThrough: oldestObservation.addingTimeInterval(maximumEvidenceAge)
        ))
    }
}

private extension TravelReadinessFactResolver {
    struct Candidate {
        let airportReadyAt: Date
        let milestone: TravelReadinessMilestone
        let sourceFact: TravelInstantFact
    }

    func operationalCandidates(
        from facts: FlightReadinessFacts,
        securityBuffer: TimeInterval
    ) -> [Candidate] {
        var candidates: [Candidate] = []
        if let airportReady = facts.airportReady {
            candidates.append(.init(airportReadyAt: airportReady.value, milestone: .explicitAirportReady, sourceFact: airportReady))
        }
        if let checkIn = facts.checkInDeadline {
            candidates.append(.init(airportReadyAt: checkIn.value.addingTimeInterval(-securityBuffer), milestone: .checkInDeadline, sourceFact: checkIn))
        }
        if let bagDrop = facts.bagDropDeadline {
            candidates.append(.init(airportReadyAt: bagDrop.value.addingTimeInterval(-securityBuffer), milestone: .bagDropDeadline, sourceFact: bagDrop))
        }
        if let gateReady = facts.gateReady {
            candidates.append(.init(airportReadyAt: gateReady.value.addingTimeInterval(-securityBuffer), milestone: .gateReady, sourceFact: gateReady))
        }
        if let boarding = facts.boarding {
            candidates.append(.init(airportReadyAt: boarding.value.addingTimeInterval(-securityBuffer), milestone: .boarding, sourceFact: boarding))
        }
        return candidates
    }

    func orderingReasons(for facts: FlightReadinessFacts) -> Set<Reason> {
        guard let departure = facts.departure?.value else { return [] }
        let earlierFacts: [(SourceFieldMeaning, Date?)] = [
            (.airportReady, facts.airportReady?.value),
            (.checkInDeadline, facts.checkInDeadline?.value),
            (.bagDropDeadline, facts.bagDropDeadline?.value),
            (.gateReady, facts.gateReady?.value),
            (.boarding, facts.boarding?.value)
        ]
        return Set(earlierFacts.compactMap { meaning, value in
            guard let value else { return nil }
            return value < departure
                ? nil
                : .invalidOrdering(earlier: meaning, later: .departure)
        })
    }

    func candidatePrecedes(_ lhs: Candidate, _ rhs: Candidate) -> Bool {
        if lhs.airportReadyAt != rhs.airportReadyAt {
            return lhs.airportReadyAt < rhs.airportReadyAt
        }
        return priority(lhs.milestone) < priority(rhs.milestone)
    }

    func priority(_ milestone: TravelReadinessMilestone) -> Int {
        switch milestone {
        case .explicitAirportReady: 0
        case .checkInDeadline: 1
        case .bagDropDeadline: 2
        case .gateReady: 3
        case .boarding: 4
        case .reviewedDepartureLead: 5
        }
    }
}
