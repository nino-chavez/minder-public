import Foundation

struct FlightReadinessFactsBuilder {
    func build(
        exactTarget: ExactTargetIdentity,
        evidence: [SourceEvidence]
    ) -> FlightReadinessFacts {
        let hasTargetMismatch = evidence.contains { source in
            source.recordKind != exactTarget.kind
                || source.occurrenceIdentity?.rawValue != exactTarget.opaqueID
        }
        let departure = resolve(.departure, from: evidence)
        let boarding = resolve(.boarding, from: evidence)
        let gateReady = resolve(.gateReady, from: evidence)
        let checkIn = resolve(.checkInDeadline, from: evidence)
        let bagDrop = resolve(.bagDropDeadline, from: evidence)
        let airportReady = resolve(.airportReady, from: evidence)
        let resolutions = [departure, boarding, gateReady, checkIn, bagDrop, airportReady]

        return FlightReadinessFacts(
            exactTarget: exactTarget,
            departure: departure.fact,
            boarding: boarding.fact,
            gateReady: gateReady.fact,
            checkInDeadline: checkIn.fact,
            bagDropDeadline: bagDrop.fact,
            airportReady: airportReady.fact,
            conflicts: Set(resolutions.compactMap(\.conflictingMeaning)),
            invalidMeanings: Set(resolutions.compactMap(\.invalidMeaning)),
            hasTargetMismatch: hasTargetMismatch,
            evidenceSignature: evidenceSignature(exactTarget: exactTarget, evidence: evidence)
        )
    }

    private func resolve(
        _ meaning: SourceFieldMeaning,
        from evidence: [SourceEvidence]
    ) -> Resolution {
        let matching = evidence.flatMap { source in
            source.fieldEvidence
                .filter { $0.meaning == meaning }
                .map { (source.id, source.sourceVersion, $0) }
        }
        guard !matching.isEmpty else { return Resolution() }

        let instants = matching.compactMap { entry -> Date? in
            guard case let .instant(value) = entry.2.value else { return nil }
            return value
        }
        guard instants.count == matching.count else {
            return Resolution(invalidMeaning: meaning)
        }

        let distinctInstants = Set(instants)
        guard distinctInstants.count == 1, let value = distinctInstants.first else {
            return Resolution(conflictingMeaning: meaning)
        }

        return Resolution(fact: TravelInstantFact(
            meaning: meaning,
            value: value,
            evidenceIDs: Array(Set(matching.map(\.0))).sorted { $0.rawValue.uuidString < $1.rawValue.uuidString },
            observedAt: matching.map { $0.2.observedAt }.min() ?? .distantPast,
            sourceVersions: Array(Set(matching.map(\.1))).sorted()
        ))
    }

    private func evidenceSignature(
        exactTarget: ExactTargetIdentity,
        evidence: [SourceEvidence]
    ) -> String {
        let components = evidence.flatMap { source in
            source.fieldEvidence.map { field in
                [
                    source.id.rawValue.uuidString.lowercased(),
                    source.sourceVersion,
                    field.meaning.rawValue,
                    field.valueFingerprint,
                    String(Int(field.observedAt.timeIntervalSince1970))
                ].joined(separator: ":")
            }
        }
        .sorted()

        return ([exactTarget.kind.rawValue, exactTarget.opaqueID] + components)
            .joined(separator: "|")
    }
}

private extension FlightReadinessFactsBuilder {
    struct Resolution {
        var fact: TravelInstantFact?
        var conflictingMeaning: SourceFieldMeaning?
        var invalidMeaning: SourceFieldMeaning?
    }
}
