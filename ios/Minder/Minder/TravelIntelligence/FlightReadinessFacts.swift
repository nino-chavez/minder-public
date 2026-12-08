import Foundation

struct FlightReadinessFacts: Equatable, Sendable {
    let exactTarget: ExactTargetIdentity
    let departure: TravelInstantFact?
    let boarding: TravelInstantFact?
    let gateReady: TravelInstantFact?
    let checkInDeadline: TravelInstantFact?
    let bagDropDeadline: TravelInstantFact?
    let airportReady: TravelInstantFact?
    let conflicts: Set<SourceFieldMeaning>
    let invalidMeanings: Set<SourceFieldMeaning>
    let hasTargetMismatch: Bool
    let evidenceSignature: String

    var operationalFacts: [TravelInstantFact] {
        [airportReady, checkInDeadline, bagDropDeadline, gateReady, boarding, departure]
            .compactMap { $0 }
    }
}
