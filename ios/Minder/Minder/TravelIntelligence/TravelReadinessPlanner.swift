import Foundation

struct TravelReadinessPlanner {
    func makeTarget(
        facts: FlightReadinessFacts,
        profile: ReadinessProfile,
        airport: ReviewedAirportDestination?,
        now: Date,
        maximumEvidenceAge: TimeInterval
    ) -> TravelReadinessOutcome {
        var blockers = Set(facts.conflicts.map(TravelReadinessBlocker.conflictingFact))
        blockers.formUnion(facts.invalidMeanings.map(TravelReadinessBlocker.invalidFact))
        if facts.hasTargetMismatch {
            blockers.insert(.mismatchedTargetEvidence)
        }

        for fact in facts.operationalFacts where fact.isStale(at: now, after: maximumEvidenceAge) {
            blockers.insert(.staleFact(fact.meaning))
        }
        guard let airport else {
            blockers.insert(.missingReviewedAirport)
            return .blocked(blockers)
        }
        if airport.exactTarget != facts.exactTarget {
            blockers.insert(.mismatchedReviewedAirport)
        }
        if !profile.scope.applies(to: facts.exactTarget, airport: airport.destination) {
            blockers.insert(.mismatchedReadinessProfile)
        }
        guard blockers.isEmpty else { return .blocked(blockers) }
        guard profile.unresolvedAssumptions.isEmpty else {
            return .needsReview(profile.unresolvedAssumptions)
        }

        let security = profile.securityCheckInBuffer.seconds
        var candidates: [(Date, TravelReadinessMilestone, TravelInstantFact)] = []

        if let fact = facts.airportReady {
            candidates.append((fact.value, .explicitAirportReady, fact))
        }
        if let fact = facts.checkInDeadline {
            candidates.append((fact.value.addingTimeInterval(-security), .checkInDeadline, fact))
        }
        if let fact = facts.bagDropDeadline {
            candidates.append((fact.value.addingTimeInterval(-security), .bagDropDeadline, fact))
        }
        if let fact = facts.gateReady {
            candidates.append((fact.value.addingTimeInterval(-security), .gateReady, fact))
        }
        if let fact = facts.boarding {
            candidates.append((fact.value.addingTimeInterval(-security), .boarding, fact))
        }

        let sourceMilestoneCount = candidates.count
        if let departure = facts.departure,
           let lead = profile.preferredAirportArrivalLead {
            candidates.append((
                departure.value.addingTimeInterval(-lead.seconds),
                .reviewedDepartureLead,
                departure
            ))
        } else if sourceMilestoneCount == 0, facts.departure != nil {
            blockers.insert(.missingReviewedDepartureLead)
        }

        guard blockers.isEmpty else { return .blocked(blockers) }
        guard let selected = candidates.min(by: candidatePrecedes) else {
            return .blocked([.missingOperationalMilestone])
        }

        let routeArrivalTarget = selected.0
            .addingTimeInterval(-profile.parkingTransitBuffer.seconds)
            .addingTimeInterval(-profile.personalBuffer.seconds)
        let signature = [
            facts.evidenceSignature,
            profile.evidenceSignature,
            airport.evidenceSignature,
            selected.1.rawValue
        ].joined(separator: "|")

        let oldestSourceObservationAt = facts.operationalFacts.map(\.observedAt).min() ?? .distantPast
        return .ready(TravelReadinessTarget(
            exactTarget: facts.exactTarget,
            milestone: selected.1,
            airportReadyAt: selected.0,
            routeArrivalTarget: routeArrivalTarget,
            destination: airport.destination,
            departureAt: facts.departure?.value,
            boardingAt: facts.boarding?.value,
            checkInDeadlineAt: facts.checkInDeadline?.value,
            bagDropDeadlineAt: facts.bagDropDeadline?.value,
            securityCheckInBufferSeconds: security,
            parkingTransitBufferSeconds: profile.parkingTransitBuffer.seconds,
            personalBufferSeconds: profile.personalBuffer.seconds,
            isDepartureFallback: sourceMilestoneCount == 0 && selected.1 == .reviewedDepartureLead,
            sourceEvidenceIDs: selected.2.evidenceIDs,
            evidenceSignature: signature,
            oldestSourceObservationAt: oldestSourceObservationAt,
            sourceEvidenceFreshThrough: oldestSourceObservationAt.addingTimeInterval(maximumEvidenceAge)
        ))
    }

    private func candidatePrecedes(
        _ lhs: (Date, TravelReadinessMilestone, TravelInstantFact),
        _ rhs: (Date, TravelReadinessMilestone, TravelInstantFact)
    ) -> Bool {
        if lhs.0 != rhs.0 { return lhs.0 < rhs.0 }
        return priority(lhs.1) < priority(rhs.1)
    }

    private func priority(_ milestone: TravelReadinessMilestone) -> Int {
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
