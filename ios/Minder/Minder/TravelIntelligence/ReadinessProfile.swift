import Foundation

struct ReadinessProfile: Equatable, Sendable {
    let scope: TravelReadinessProfileScope
    let preferredAirportArrivalLead: ReviewedReadinessDuration?
    let securityCheckInBuffer: ReviewedReadinessDuration
    let parkingTransitBuffer: ReviewedReadinessDuration
    let personalBuffer: ReviewedReadinessDuration
    let unresolvedAssumptions: Set<TravelReadinessAssumption>
    let reviewedAt: Date

    init?(
        scope: TravelReadinessProfileScope,
        preferredAirportArrivalLead: ReviewedReadinessDuration?,
        securityCheckInBuffer: ReviewedReadinessDuration,
        parkingTransitBuffer: ReviewedReadinessDuration,
        personalBuffer: ReviewedReadinessDuration,
        unresolvedAssumptions: Set<TravelReadinessAssumption> = [],
        reviewedAt: Date
    ) {
        guard preferredAirportArrivalLead?.meaning == .airportReady || preferredAirportArrivalLead == nil,
              securityCheckInBuffer.meaning == .securityCheckInBuffer,
              parkingTransitBuffer.meaning == .parkingTransitBuffer,
              personalBuffer.meaning == .personalBuffer else {
            return nil
        }

        self.scope = scope
        self.preferredAirportArrivalLead = preferredAirportArrivalLead
        self.securityCheckInBuffer = securityCheckInBuffer
        self.parkingTransitBuffer = parkingTransitBuffer
        self.personalBuffer = personalBuffer
        self.unresolvedAssumptions = unresolvedAssumptions
        self.reviewedAt = reviewedAt
    }

    var evidenceSignature: String {
        let durations = [
            preferredAirportArrivalLead,
            securityCheckInBuffer,
            parkingTransitBuffer,
            personalBuffer
        ]
        .compactMap { $0 }
        .map { duration in
            [
                duration.meaning.rawValue,
                String(Int(duration.seconds)),
                duration.evidence.valueFingerprint,
                duration.evidence.sourceVersion
            ].joined(separator: ":")
        }
        .sorted()

        return ([scope.signatureComponent, String(Int(reviewedAt.timeIntervalSince1970))] + durations)
            .joined(separator: "|")
    }
}
