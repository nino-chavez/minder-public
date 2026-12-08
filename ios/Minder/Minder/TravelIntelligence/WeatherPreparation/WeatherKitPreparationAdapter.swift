import Foundation

#if canImport(WeatherKit) && canImport(CoreLocation)
import CoreLocation
import WeatherKit

/// Compile-time WeatherKit seam. It cannot be called without an authority token
/// issued by the no-input runtime boundary, which is intentionally unavailable.
@available(iOS 16.0, *)
struct WeatherKitPreparationAdapter {
    func fetchUntrustedForecast(for target: WeatherPreparationTarget, authority: WeatherPreparationRuntimeAuthority) async throws -> WeatherPreparationUntrustedForecast {
        let location = CLLocation(latitude: target.place.latitude, longitude: target.place.longitude)
        let service = WeatherService.shared
        let hourly = try await service.weather(for: location, including: .hourly)
        let attribution = try await service.attribution
        guard let hour = hourly.forecast
            .filter({ target.window.contains($0.date) })
            .min(by: { abs($0.date.timeIntervalSince(target.reviewedMoment.instant)) < abs($1.date.timeIntervalSince(target.reviewedMoment.instant)) }) else {
            throw WeatherPreparationAdapterError.noForecastForTarget
        }
        return .init(
            source: .weatherKit,
            targetBinding: target.evidenceBinding,
            forecastAt: hour.date,
            observedAt: hourly.metadata.date,
            forecastGeneratedAt: hourly.metadata.date,
            expiresAt: hourly.metadata.expirationDate,
            attribution: .init(serviceName: attribution.serviceName, legalPageURL: attribution.legalPageURL),
            precipitationChance: hour.precipitationChance,
            apparentTemperatureCelsius: hour.apparentTemperature.converted(to: UnitTemperature.celsius).value,
            windMetersPerSecond: hour.wind.speed.converted(to: UnitSpeed.metersPerSecond).value,
            severeCondition: Self.severeConditions.contains(hour.condition),
            sourceVersion: "weatherkit.hourly.v1"
        )
    }

    private static let severeConditions: Set<WeatherCondition> = [.blizzard, .hail, .hurricane, .strongStorms, .thunderstorms, .tropicalStorm]
}

enum WeatherPreparationAdapterError: Error, Equatable { case noForecastForTarget }
#endif
