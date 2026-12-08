struct TravelActivityClassifier {
    func classify(evidence: [SourceEvidence]) -> TravelActivityClassification {
        let meanings = Set(evidence.flatMap { $0.fieldEvidence.map(\.meaning) })
        let flightMeanings: Set<SourceFieldMeaning> = [
            .boarding,
            .gateReady,
            .checkInDeadline,
            .bagDropDeadline,
            .departure,
            .airportReady
        ]

        if !meanings.isDisjoint(with: flightMeanings) {
            return .flight
        }

        let ordinaryKinds: Set<SourceRecordKind> = [
            .calendarEvent,
            .minderActivity,
            .minderTask,
            .reminder,
            .externalTask
        ]
        if meanings.contains(.start), evidence.contains(where: { ordinaryKinds.contains($0.recordKind) }) {
            return .ordinary
        }

        return .unresolved
    }
}
