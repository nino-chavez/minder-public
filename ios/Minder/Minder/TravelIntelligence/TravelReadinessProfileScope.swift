enum TravelReadinessProfileScope: Equatable, Sendable {
    case thisFlight(ExactTargetIdentity)
    case thisAirport(destinationFingerprint: String)
    case personalDefault

    func applies(to target: ExactTargetIdentity, airport: ExactDestination) -> Bool {
        switch self {
        case let .thisFlight(boundTarget):
            boundTarget == target
        case let .thisAirport(destinationFingerprint):
            destinationFingerprint == airport.fingerprintSource
        case .personalDefault:
            true
        }
    }

    var signatureComponent: String {
        switch self {
        case let .thisFlight(target):
            "thisFlight:\(target.kind.rawValue):\(target.opaqueID)"
        case let .thisAirport(destinationFingerprint):
            "thisAirport:\(destinationFingerprint)"
        case .personalDefault:
            "personalDefault"
        }
    }
}
