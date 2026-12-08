import Foundation

/// Weather is preparation context for one reviewed place and time. It is not a
/// source of transport, property, or itinerary-operational status.
enum WeatherPreparationSource: String, Equatable, Sendable { case weatherKit }
enum WeatherPreparationAvailability: Hashable, Sendable { case available, denied, offline, unavailable, stale, unsupported, uncertain }
enum WeatherPreparationReason: String, CaseIterable, Equatable, Sendable { case precipitation, temperature, wind, severeCondition }

struct WeatherPreparationPlace: Equatable, Sendable {
    let opaquePlaceID: String
    let latitude: Double
    let longitude: Double
    let timeZoneIdentifier: String

    var isWellFormed: Bool {
        !opaquePlaceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && latitude.isFinite && longitude.isFinite
            && (-90...90).contains(latitude) && (-180...180).contains(longitude)
            && TimeZone(identifier: timeZoneIdentifier) != nil
    }
}

struct WeatherPreparationTarget: Equatable, Sendable {
    let itinerarySegmentID: UUID
    let reviewedMoment: TravelItineraryMoment
    let place: WeatherPreparationPlace
    let window: DateInterval
    let evidenceID: String
    let evidenceVersion: String

    var isWellFormed: Bool {
        place.isWellFormed && window.start < window.end
            && window.contains(reviewedMoment.instant)
            && reviewedMoment.timeZoneIdentifier == place.timeZoneIdentifier
            && reviewedMoment.evidenceID == evidenceID
            && !evidenceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !evidenceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var evidenceBinding: String {
        [itinerarySegmentID.uuidString, reviewedMoment.kind.rawValue, String(reviewedMoment.instant.timeIntervalSince1970), place.opaquePlaceID, String(place.latitude), String(place.longitude), place.timeZoneIdentifier, String(window.start.timeIntervalSince1970), String(window.end.timeIntervalSince1970), evidenceID, evidenceVersion].joined(separator: "|")
    }
}

struct WeatherPreparationAttribution: Equatable, Sendable {
    let serviceName: String
    let legalPageURL: URL

    var isWellFormed: Bool {
        !serviceName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && legalPageURL.scheme?.lowercased() == "https" && legalPageURL.host != nil
    }
}

/// Untrusted test data. Only the future WeatherKit adapter may create a live
/// observation, and production remains unavailable below until its gates exist.
struct WeatherPreparationUntrustedForecast: Equatable, Sendable {
    let source: WeatherPreparationSource
    /// Must equal the exact reviewed target binding. A WeatherKit response for
    /// another place, evidence revision, or time window is unusable.
    let targetBinding: String
    let forecastAt: Date
    let observedAt: Date
    let forecastGeneratedAt: Date
    let expiresAt: Date
    let attribution: WeatherPreparationAttribution?
    let precipitationChance: Double
    let apparentTemperatureCelsius: Double
    let windMetersPerSecond: Double
    let severeCondition: Bool
    let sourceVersion: String
}

struct WeatherPreparationFreshnessPolicy: Equatable, Sendable {
    let version: String
    let maximumObservationAge: TimeInterval

    static let v1 = Self(version: "minder.weather-freshness.v1", maximumObservationAge: 900)

    func isWellFormed() -> Bool {
        !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && maximumObservationAge.isFinite && maximumObservationAge > 0
    }

    func availability(for forecast: WeatherPreparationUntrustedForecast, target: WeatherPreparationTarget, now: Date) -> WeatherPreparationAvailability? {
        guard isWellFormed(), forecast.targetBinding == target.evidenceBinding,
              target.window.contains(forecast.forecastAt),
              forecast.observedAt <= forecast.forecastGeneratedAt,
              forecast.forecastGeneratedAt <= now,
              forecast.expiresAt > forecast.forecastGeneratedAt,
              forecast.expiresAt <= forecast.forecastGeneratedAt.addingTimeInterval(maximumObservationAge) else {
            return .uncertain
        }
        return now.timeIntervalSince(forecast.observedAt) > maximumObservationAge ? .stale : nil
    }
}

struct WeatherPreparationThresholds: Equatable, Sendable {
    let version: String
    let precipitationChance: Double
    let lowTemperatureCelsius: Double
    let highTemperatureCelsius: Double
    let windMetersPerSecond: Double

    static let v1 = Self(version: "minder.weather-preparation.v1", precipitationChance: 0.40, lowTemperatureCelsius: 0, highTemperatureCelsius: 32, windMetersPerSecond: 10)

    var isWellFormed: Bool {
        !version.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && (0...1).contains(precipitationChance)
            && lowTemperatureCelsius < highTemperatureCelsius
            && windMetersPerSecond > 0
    }
}

struct WeatherPreparationProposal: Equatable, Sendable {
    let target: WeatherPreparationTarget
    let forecast: WeatherPreparationUntrustedForecast
    let thresholds: WeatherPreparationThresholds
    let reasons: [WeatherPreparationReason]
    let editablePreparationText: String
    let suggestedBufferSeconds: Int
    let generatedAt: Date
    let expiresAt: Date
    let evidenceBinding: String

    /// A changed reviewed place, time, or evidence version invalidates rather
    /// than mutates the proposal or the itinerary milestone.
    func isCurrent(for target: WeatherPreparationTarget, at now: Date) -> Bool {
        evidenceBinding == target.evidenceBinding && expiresAt > now
    }
}

enum WeatherPreparationOutcome: Equatable, Sendable {
    case proposal(WeatherPreparationProposal)
    case unavailable(WeatherPreparationAvailability)
}

enum WeatherPreparationFixtureValidator {
    static func propose(
        target: WeatherPreparationTarget,
        forecast: WeatherPreparationUntrustedForecast,
        thresholds: WeatherPreparationThresholds = .v1,
        freshness: WeatherPreparationFreshnessPolicy = .v1,
        now: Date
    ) -> WeatherPreparationOutcome {
        guard target.isWellFormed, thresholds.isWellFormed else { return .unavailable(.unsupported) }
        guard forecast.source == .weatherKit,
              forecast.expiresAt > now,
              forecast.attribution?.isWellFormed == true,
              forecast.precipitationChance.isFinite, (0...1).contains(forecast.precipitationChance),
              forecast.apparentTemperatureCelsius.isFinite,
              forecast.windMetersPerSecond.isFinite, forecast.windMetersPerSecond >= 0,
              !forecast.sourceVersion.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return .unavailable(.uncertain) }
        if let unavailable = freshness.availability(for: forecast, target: target, now: now) {
            return .unavailable(unavailable)
        }

        var reasons: [WeatherPreparationReason] = []
        if forecast.precipitationChance >= thresholds.precipitationChance { reasons.append(.precipitation) }
        if forecast.apparentTemperatureCelsius <= thresholds.lowTemperatureCelsius || forecast.apparentTemperatureCelsius >= thresholds.highTemperatureCelsius { reasons.append(.temperature) }
        if forecast.windMetersPerSecond >= thresholds.windMetersPerSecond { reasons.append(.wind) }
        if forecast.severeCondition { reasons.append(.severeCondition) }
        guard !reasons.isEmpty else { return .unavailable(.available) }

        let buffer = reasons.contains(.severeCondition) ? 1_800 : reasons.contains(.precipitation) || reasons.contains(.wind) ? 900 : 0
        let text = "Prepare for weather near the reviewed place before \(target.reviewedMoment.kind.rawValue)."
        return .proposal(.init(target: target, forecast: forecast, thresholds: thresholds, reasons: reasons, editablePreparationText: text, suggestedBufferSeconds: buffer, generatedAt: now, expiresAt: forecast.expiresAt, evidenceBinding: target.evidenceBinding))
    }

    static func unavailable(for availability: WeatherPreparationAvailability) -> WeatherPreparationOutcome {
        .unavailable(availability)
    }
}

enum WeatherPreparationRuntimeUnavailable: Equatable, Sendable {
    case weatherKitCapabilityMissing
    case entitlementMissing
    case currentAttributionMissing
    case freshnessPolicyMissing
    case trustedProjectionMissing
}

/// The production adapter may surface one of these concrete conditions, but it
/// must never turn a failed WeatherKit call into a weather or travel claim.
enum WeatherPreparationRuntimeFailure: Equatable, Sendable {
    case capabilityMissing
    case entitlementMissing
    case authorizationDenied
    case networkUnavailable
    case attributionMissing
    case staleOrExpired
    case targetEvidenceChanged
}

enum WeatherPreparationFallbackBoundary {
    /// Static/manual preparation is the only safe result when a live weather
    /// prerequisite fails. This value contains no cached coordinates, forecast,
    /// status, or transport mutation.
    static func outcome(for failure: WeatherPreparationRuntimeFailure) -> WeatherPreparationOutcome {
        switch failure {
        case .authorizationDenied:
            return .unavailable(.denied)
        case .networkUnavailable:
            return .unavailable(.offline)
        case .staleOrExpired:
            return .unavailable(.stale)
        case .capabilityMissing, .entitlementMissing, .attributionMissing, .targetEvidenceChanged:
            return .unavailable(.unavailable)
        }
    }
}

/// An unconstructable token for callers outside this file. A live adapter call
/// requires the no-input runtime boundary to issue it; that boundary currently
/// never does.
struct WeatherPreparationRuntimeAuthority: Sendable {
    fileprivate init() {}
}

/// There is deliberately no runtime entry point that accepts a fixture, a
/// coordinate, a flag, or caller-claimed WeatherKit authority.
enum WeatherPreparationRuntimeBoundary {
    static func currentAvailability() -> [WeatherPreparationRuntimeUnavailable] {
        [.weatherKitCapabilityMissing, .entitlementMissing, .currentAttributionMissing, .freshnessPolicyMissing, .trustedProjectionMissing]
    }

    static func authority() -> WeatherPreparationRuntimeAuthority? { nil }
}
