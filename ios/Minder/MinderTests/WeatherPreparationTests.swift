import Foundation
import Testing
@testable import Minder

struct WeatherPreparationTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func exactTargetProducesEditableSourcedBufferWithoutChangingMilestone() throws {
        let target = try target()
        let result = WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, precipitation: 0.40, wind: 10), now: now)
        guard case let .proposal(proposal) = result else { Issue.record("Expected proposal"); return }
        #expect(proposal.reasons == [.precipitation, .wind])
        #expect(proposal.suggestedBufferSeconds == 900)
        #expect(proposal.target.reviewedMoment.instant == target.reviewedMoment.instant)
        #expect(proposal.editablePreparationText.contains("departure"))
        #expect(proposal.forecast.source == .weatherKit)
        #expect(proposal.forecast.attribution?.serviceName == "Apple Weather")
    }

    @Test func thresholdBoundariesAreDeterministic() throws {
        let target = try target()
        let threshold = WeatherPreparationThresholds.v1
        #expect(reasonSet(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, precipitation: threshold.precipitationChance - 0.01), now: now)).isEmpty)
        #expect(reasonSet(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, precipitation: threshold.precipitationChance), now: now)) == [.precipitation])
        #expect(reasonSet(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, precipitation: 0, temperature: threshold.lowTemperatureCelsius), now: now)) == [.temperature])
        #expect(reasonSet(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, precipitation: 0, temperature: threshold.highTemperatureCelsius), now: now)) == [.temperature])
    }

    @Test func malformedPlaceWindowTimezoneAndFutureOrStaleWeatherFailClosed() throws {
        let valid = try target()
        let wrongCoordinate = WeatherPreparationTarget(itinerarySegmentID: valid.itinerarySegmentID, reviewedMoment: valid.reviewedMoment, place: .init(opaquePlaceID: "place", latitude: 99, longitude: 0, timeZoneIdentifier: "America/Chicago"), window: valid.window, evidenceID: valid.evidenceID, evidenceVersion: valid.evidenceVersion)
        let wrongZone = WeatherPreparationTarget(itinerarySegmentID: valid.itinerarySegmentID, reviewedMoment: valid.reviewedMoment, place: .init(opaquePlaceID: "place", latitude: 41, longitude: -87, timeZoneIdentifier: "America/New_York"), window: valid.window, evidenceID: valid.evidenceID, evidenceVersion: valid.evidenceVersion)
        let wrongWindow = WeatherPreparationTarget(itinerarySegmentID: valid.itinerarySegmentID, reviewedMoment: valid.reviewedMoment, place: valid.place, window: DateInterval(start: now.addingTimeInterval(1), end: now.addingTimeInterval(2)), evidenceID: valid.evidenceID, evidenceVersion: valid.evidenceVersion)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: wrongCoordinate, forecast: forecast(for: valid), now: now)) == .unsupported)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: wrongZone, forecast: forecast(for: valid), now: now)) == .unsupported)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: wrongWindow, forecast: forecast(for: valid), now: now)) == .unsupported)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: valid, forecast: forecast(for: valid, observedAt: now.addingTimeInterval(1)), now: now)) == .uncertain)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: valid, forecast: forecast(for: valid, expiresAt: now), now: now)) == .uncertain)
    }

    @Test func missingAttributionAndOperationalStatusClaimsAreNotAccepted() throws {
        let target = try target()
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, attribution: nil), now: now)) == .uncertain)
        let result = WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, severe: true), now: now)
        guard case let .proposal(proposal) = result else { Issue.record("Expected proposal"); return }
        #expect(proposal.reasons.contains(.severeCondition))
        #expect(proposal.target.reviewedMoment.kind == .departure)
        #expect(!proposal.editablePreparationText.localizedCaseInsensitiveContains("flight status"))
    }

    @Test func changedReviewedEvidenceInvalidatesRatherThanUpdatesProposal() throws {
        let original = try target(evidenceVersion: "v1")
        guard case let .proposal(proposal) = WeatherPreparationFixtureValidator.propose(target: original, forecast: forecast(for: original), now: now) else { Issue.record("Expected proposal"); return }
        let changed = try target(evidenceVersion: "v2")
        #expect(!proposal.isCurrent(for: changed, at: now))
        #expect(proposal.isCurrent(for: original, at: now))
    }

    @Test func exactBindingRejectsAnotherPlaceEvidenceAndForecastOutsideReviewedWindow() throws {
        let target = try target()
        let anotherPlace = try Self.makeTarget(now: now, placeID: "reviewed-place-2")
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: anotherPlace), now: now)) == .uncertain)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, binding: "another-evidence-binding"), now: now)) == .uncertain)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, forecastAt: target.window.end.addingTimeInterval(1)), now: now)) == .uncertain)
    }

    @Test func reviewedMomentEvidenceMustMatchTheWeatherTargetEvidence() throws {
        let valid = try target()
        let mismatchedMoment = try TravelItineraryMoment(kind: valid.reviewedMoment.kind, instant: valid.reviewedMoment.instant, timeZoneIdentifier: valid.reviewedMoment.timeZoneIdentifier, evidenceID: "different-itinerary-evidence")
        let mismatched = WeatherPreparationTarget(itinerarySegmentID: valid.itinerarySegmentID, reviewedMoment: mismatchedMoment, place: valid.place, window: valid.window, evidenceID: valid.evidenceID, evidenceVersion: valid.evidenceVersion)
        #expect(!mismatched.isWellFormed)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: mismatched, forecast: forecast(for: valid), now: now)) == .unsupported)
    }

    @Test func freshnessRejectsOldFutureGeneratedAndBadExpiryAndDerivesStale() throws {
        let target = try target()
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, observedAt: now.addingTimeInterval(-901), generatedAt: now.addingTimeInterval(-1)), now: now)) == .stale)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, generatedAt: now.addingTimeInterval(1)), now: now)) == .uncertain)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, expiresAt: now.addingTimeInterval(901)), now: now)) == .uncertain)
        #expect(unavailable(WeatherPreparationFixtureValidator.propose(target: target, forecast: forecast(for: target, expiresAt: now.addingTimeInterval(-1)), now: now)) == .uncertain)
    }

    @Test func directWeatherKitAdapterHasNoProductionAuthority() throws {
        #expect(WeatherPreparationRuntimeBoundary.authority() == nil)
        let sourceRoot = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let adapterSource = try String(contentsOf: sourceRoot.appendingPathComponent("Minder/TravelIntelligence/WeatherPreparation/WeatherKitPreparationAdapter.swift"))
        #expect(adapterSource.contains("authority: WeatherPreparationRuntimeAuthority"))
        #expect(adapterSource.contains("filter({ target.window.contains($0.date) })"))
        #expect(adapterSource.contains("UnitTemperature.celsius"))
        #expect(adapterSource.contains("UnitSpeed.metersPerSecond"))
        #expect(adapterSource.contains("attribution.legalPageURL"))
    }

    @Test func denialOfflineUnavailableAndUnsupportedRemainExplicitAndRuntimeCannotBeEnabled() {
        for state in [WeatherPreparationAvailability.denied, .offline, .unavailable, .stale, .unsupported] {
            #expect(unavailable(WeatherPreparationFixtureValidator.unavailable(for: state)) == state)
        }
        #expect(WeatherPreparationRuntimeBoundary.currentAvailability() == [.weatherKitCapabilityMissing, .entitlementMissing, .currentAttributionMissing, .freshnessPolicyMissing, .trustedProjectionMissing])
    }

    @Test func runtimeFailureAlwaysFallsBackToManualStaticPreparation() {
        #expect(unavailable(WeatherPreparationFallbackBoundary.outcome(for: .authorizationDenied)) == .denied)
        #expect(unavailable(WeatherPreparationFallbackBoundary.outcome(for: .networkUnavailable)) == .offline)
        #expect(unavailable(WeatherPreparationFallbackBoundary.outcome(for: .staleOrExpired)) == .stale)
        for failure in [WeatherPreparationRuntimeFailure.capabilityMissing, .entitlementMissing, .attributionMissing, .targetEvidenceChanged] {
            #expect(unavailable(WeatherPreparationFallbackBoundary.outcome(for: failure)) == .unavailable)
        }
    }

    @Test func targetRetainsNoLocationHistory() throws {
        let target = try target()
        let mirrorNames = Mirror(reflecting: target).children.compactMap(\.label)
        #expect(!mirrorNames.contains("locationHistory"))
        #expect(target.place.opaquePlaceID == "reviewed-place-1")
    }

    private func target(evidenceVersion: String = "v1", placeID: String = "reviewed-place-1") throws -> WeatherPreparationTarget {
        try Self.makeTarget(now: now, evidenceVersion: evidenceVersion, placeID: placeID)
    }

    private static func makeTarget(now: Date, evidenceVersion: String = "v1", placeID: String = "reviewed-place-1") throws -> WeatherPreparationTarget {
        let moment = try TravelItineraryMoment(kind: .departure, instant: now.addingTimeInterval(3_600), timeZoneIdentifier: "America/Chicago", evidenceID: "itinerary-evidence")
        return .init(itinerarySegmentID: UUID(uuidString: "11111111-1111-1111-1111-111111111111")!, reviewedMoment: moment, place: .init(opaquePlaceID: placeID, latitude: 41.9742, longitude: -87.9073, timeZoneIdentifier: "America/Chicago"), window: DateInterval(start: now.addingTimeInterval(3_000), end: now.addingTimeInterval(4_000)), evidenceID: "itinerary-evidence", evidenceVersion: evidenceVersion)
    }

    private func forecast(for target: WeatherPreparationTarget, precipitation: Double = 0.6, temperature: Double = 20, wind: Double = 2, severe: Bool = false, observedAt: Date? = nil, generatedAt: Date? = nil, forecastAt: Date? = nil, expiresAt: Date? = nil, binding: String? = nil, attribution: WeatherPreparationAttribution? = .init(serviceName: "Apple Weather", legalPageURL: URL(string: "https://weatherkit.apple.com/legal")!)) -> WeatherPreparationUntrustedForecast {
        .init(source: .weatherKit, targetBinding: binding ?? target.evidenceBinding, forecastAt: forecastAt ?? target.reviewedMoment.instant, observedAt: observedAt ?? now.addingTimeInterval(-1), forecastGeneratedAt: generatedAt ?? now.addingTimeInterval(-1), expiresAt: expiresAt ?? now.addingTimeInterval(600), attribution: attribution, precipitationChance: precipitation, apparentTemperatureCelsius: temperature, windMetersPerSecond: wind, severeCondition: severe, sourceVersion: "weatherkit.hourly.v1")
    }

    private func reasonSet(_ outcome: WeatherPreparationOutcome) -> [WeatherPreparationReason] {
        guard case let .proposal(proposal) = outcome else { return [] }
        return proposal.reasons
    }

    private func unavailable(_ outcome: WeatherPreparationOutcome) -> WeatherPreparationAvailability? {
        guard case let .unavailable(value) = outcome else { return nil }
        return value
    }
}
