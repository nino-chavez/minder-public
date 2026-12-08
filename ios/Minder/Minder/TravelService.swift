import CoreLocation
import Foundation
import MapKit
import Observation

struct ExactDestination: Codable, Equatable, Hashable, Sendable {
    let name: String
    let displayAddress: String?
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var fingerprintSource: String {
        String(format: "%.6f|%.6f", latitude, longitude)
    }
}

struct TravelEstimate: Codable, Equatable, Sendable {
    static let freshnessInterval: TimeInterval = 10 * 60

    let occurrenceKey: String
    let destinationFingerprint: String
    let expectedTravelSeconds: TimeInterval
    let distanceMeters: CLLocationDistance
    let expectedDepartureDate: Date
    let expectedArrivalDate: Date
    let calculatedAt: Date
    let readinessEvidenceSignature: String?
    let readinessMilestone: TravelReadinessMilestone?

    init(
        occurrenceKey: String,
        destinationFingerprint: String,
        expectedTravelSeconds: TimeInterval,
        distanceMeters: CLLocationDistance,
        expectedDepartureDate: Date,
        expectedArrivalDate: Date,
        calculatedAt: Date,
        readinessEvidenceSignature: String? = nil,
        readinessMilestone: TravelReadinessMilestone? = nil
    ) {
        self.occurrenceKey = occurrenceKey
        self.destinationFingerprint = destinationFingerprint
        self.expectedTravelSeconds = expectedTravelSeconds
        self.distanceMeters = distanceMeters
        self.expectedDepartureDate = expectedDepartureDate
        self.expectedArrivalDate = expectedArrivalDate
        self.calculatedAt = calculatedAt
        self.readinessEvidenceSignature = readinessEvidenceSignature
        self.readinessMilestone = readinessMilestone
    }

    func isStale(at date: Date, after interval: TimeInterval = freshnessInterval) -> Bool {
        date.timeIntervalSince(calculatedAt) >= interval
    }

    func applying(readinessTarget: TravelReadinessTarget) -> TravelEstimate {
        TravelEstimate(
            occurrenceKey: occurrenceKey,
            destinationFingerprint: destinationFingerprint,
            expectedTravelSeconds: expectedTravelSeconds,
            distanceMeters: distanceMeters,
            expectedDepartureDate: expectedDepartureDate,
            expectedArrivalDate: expectedArrivalDate,
            calculatedAt: calculatedAt,
            readinessEvidenceSignature: readinessTarget.evidenceSignature,
            readinessMilestone: readinessTarget.milestone
        )
    }
}

enum TravelState: Equatable {
    case notCalculated
    case calculating
    case current(TravelEstimate)
    case unavailable(TravelUnavailableReason)
}

enum TravelUnavailableReason: Equatable {
    case noExactDestination
    case locationPermissionNeeded
    case locationDenied
    case locationRestricted
    case locationServicesDisabled
    case insufficientLocationAccuracy
    case locationUnavailable
    case routeUnavailable
    case readinessTargetMismatch
    case readinessEvidenceStale
}

enum LocationAuthorizationState: Equatable {
    case notDetermined
    case enabled
    case denied
    case restricted
    case unavailable
}

enum OneShotLocationError: Error {
    case permissionDenied
    case restricted
    case servicesDisabled
    case unavailable
    case insufficientAccuracy
    case requestInProgress
}

@MainActor
protocol OneShotLocationProviding: AnyObject {
    var authorizationState: LocationAuthorizationState { get }
    func requestCurrentLocation() async throws -> CLLocation
    func cancel()
}

@MainActor
final class CoreLocationOneShotProvider: NSObject, OneShotLocationProviding, CLLocationManagerDelegate {
    private let manager: CLLocationManager
    private var continuation: CheckedContinuation<CLLocation, any Error>?

    override init() {
        manager = CLLocationManager()
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    var authorizationState: LocationAuthorizationState {
        guard CLLocationManager.locationServicesEnabled() else { return .unavailable }
        switch manager.authorizationStatus {
        case .notDetermined: return LocationAuthorizationState.notDetermined
        case .authorizedAlways, .authorizedWhenInUse: return LocationAuthorizationState.enabled
        case .denied: return LocationAuthorizationState.denied
        case .restricted: return LocationAuthorizationState.restricted
        @unknown default: return LocationAuthorizationState.unavailable
        }
    }

    func requestCurrentLocation() async throws -> CLLocation {
        guard continuation == nil else { throw OneShotLocationError.requestInProgress }
        guard CLLocationManager.locationServicesEnabled() else {
            throw OneShotLocationError.servicesDisabled
        }

        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedAlways, .authorizedWhenInUse:
                manager.requestLocation()
            case .denied:
                finish(throwing: OneShotLocationError.permissionDenied)
            case .restricted:
                finish(throwing: OneShotLocationError.restricted)
            @unknown default:
                finish(throwing: OneShotLocationError.unavailable)
            }
        }
    }

    func cancel() {
        finish(throwing: CancellationError())
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied:
            finish(throwing: OneShotLocationError.permissionDenied)
        case .restricted:
            finish(throwing: OneShotLocationError.restricted)
        case .notDetermined:
            break
        @unknown default:
            finish(throwing: OneShotLocationError.unavailable)
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else {
            finish(throwing: OneShotLocationError.unavailable)
            return
        }
        guard location.horizontalAccuracy >= 0, location.horizontalAccuracy <= 500 else {
            finish(throwing: OneShotLocationError.insufficientAccuracy)
            return
        }
        finish(returning: location)
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
        finish(throwing: error)
    }

    private func finish(returning location: CLLocation) {
        let pending = continuation
        continuation = nil
        manager.stopUpdatingLocation()
        pending?.resume(returning: location)
    }

    private func finish(throwing error: any Error) {
        let pending = continuation
        continuation = nil
        manager.stopUpdatingLocation()
        pending?.resume(throwing: error)
    }
}

@MainActor
protocol DriveTimeCalculating: AnyObject {
    func estimate(
        occurrenceKey: String,
        origin: CLLocationCoordinate2D,
        destination: ExactDestination,
        arriveBy: Date
    ) async throws -> TravelEstimate

    func openInMaps(destination: ExactDestination) -> Bool
    func cancel()
}

struct LocalPlaceCandidate: Identifiable, Equatable {
    let id: String
    let destination: ExactDestination
}

enum LocalPlaceResolutionError: Error, Equatable {
    case noLocationText
    case unavailable
}

@MainActor
protocol CalendarPlaceResolving: AnyObject {
    func resolve(locationText: String) async throws -> [LocalPlaceCandidate]
}

@MainActor
final class AppleMapKitCalendarPlaceResolver: CalendarPlaceResolving {
    func resolve(locationText: String) async throws -> [LocalPlaceCandidate] {
        let query = locationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { throw LocalPlaceResolutionError.noLocationText }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        do {
            let response = try await MKLocalSearch(request: request).start()
            return response.mapItems.compactMap { item in
                let coordinate = item.placemark.coordinate
                guard (-90...90).contains(coordinate.latitude), (-180...180).contains(coordinate.longitude) else { return nil }
                let name = item.name?.trimmingCharacters(in: .whitespacesAndNewlines)
                guard let name, !name.isEmpty else { return nil }
                let address = item.placemark.title?.trimmingCharacters(in: .whitespacesAndNewlines)
                return LocalPlaceCandidate(
                    id: "\(name)|\(coordinate.latitude)|\(coordinate.longitude)",
                    destination: .init(name: name, displayAddress: address?.isEmpty == false ? address : nil, latitude: coordinate.latitude, longitude: coordinate.longitude)
                )
            }
        } catch {
            throw LocalPlaceResolutionError.unavailable
        }
    }
}

@MainActor
final class AppleMapKitDriveTimeCalculator: DriveTimeCalculating {
    private var activeDirections: MKDirections?

    func estimate(
        occurrenceKey: String,
        origin: CLLocationCoordinate2D,
        destination: ExactDestination,
        arriveBy: Date
    ) async throws -> TravelEstimate {
        activeDirections?.cancel()

        let request = MKDirections.Request()
        request.source = MKMapItem(placemark: MKPlacemark(coordinate: origin))
        let destinationItem = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        destinationItem.name = destination.name
        request.destination = destinationItem
        request.transportType = .automobile
        request.arrivalDate = arriveBy

        let directions = MKDirections(request: request)
        activeDirections = directions
        defer { if activeDirections === directions { activeDirections = nil } }
        let response = try await directions.calculateETA()
        let calculatedAt = Date.now

        return TravelEstimate(
            occurrenceKey: occurrenceKey,
            destinationFingerprint: destination.fingerprintSource,
            expectedTravelSeconds: response.expectedTravelTime,
            distanceMeters: response.distance,
            expectedDepartureDate: response.expectedDepartureDate,
            expectedArrivalDate: response.expectedArrivalDate,
            calculatedAt: calculatedAt
        )
    }

    func openInMaps(destination: ExactDestination) -> Bool {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: destination.coordinate))
        item.name = destination.name
        return item.openInMaps(launchOptions: [
            MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving
        ])
    }

    func cancel() {
        activeDirections?.cancel()
        activeDirections = nil
    }
}

@MainActor
@Observable
final class ActivityTravelModel {
    nonisolated static let defaultArrivalBuffer: TimeInterval = 5 * 60

    private let locationProvider: any OneShotLocationProviding
    private let calculator: any DriveTimeCalculating
    private(set) var state: TravelState = .notCalculated
    private(set) var activityKey: String?
    private var activityFingerprint: String?
    private var requestToken: UUID?

    init(
        locationProvider: (any OneShotLocationProviding)? = nil,
        calculator: (any DriveTimeCalculating)? = nil
    ) {
        self.locationProvider = locationProvider ?? CoreLocationOneShotProvider()
        self.calculator = calculator ?? AppleMapKitDriveTimeCalculator()
    }

    var locationAuthorization: LocationAuthorizationState {
        locationProvider.authorizationState
    }

    func resetIfNeeded(for activity: ActivityOccurrence?) {
        let nextFingerprint = activity.map(Self.activityFingerprint(for:))
        guard activityFingerprint != nextFingerprint else { return }
        cancel()
        activityFingerprint = nextFingerprint
        activityKey = activity?.id.occurrenceKey
        state = initialState(for: activity)
    }

    func resetIfNeeded(
        for activity: ActivityOccurrence?,
        readinessTarget: TravelReadinessTarget?
    ) {
        let nextFingerprint = activity.map { activity in
            readinessTarget.map { Self.readinessFingerprint(for: activity, target: $0) }
                ?? Self.activityFingerprint(for: activity)
        }
        guard activityFingerprint != nextFingerprint else { return }
        cancel()
        activityFingerprint = nextFingerprint
        activityKey = activity?.id.occurrenceKey
        state = initialState(for: activity, readinessTarget: readinessTarget)
    }

    func calculate(for activity: ActivityOccurrence, arrivalBuffer: TimeInterval = defaultArrivalBuffer) async {
        guard let destination = activity.exactDestination else {
            state = .unavailable(.noExactDestination)
            return
        }

        await calculate(
            for: activity,
            destination: destination,
            arriveBy: activity.start.addingTimeInterval(-arrivalBuffer),
            requestFingerprint: Self.activityFingerprint(for: activity),
            readinessTarget: nil
        )
    }

    func calculate(
        for activity: ActivityOccurrence,
        readinessTarget: TravelReadinessTarget
    ) async {
        guard readinessTarget.exactTarget.opaqueID == activity.id.occurrenceKey,
              activity.exactDestination == readinessTarget.destination else {
            state = .unavailable(.readinessTargetMismatch)
            return
        }
        guard readinessTarget.hasCurrentSourceEvidence(at: .now) else {
            state = .unavailable(.readinessEvidenceStale)
            return
        }

        await calculate(
            for: activity,
            destination: readinessTarget.destination,
            arriveBy: readinessTarget.routeArrivalTarget,
            requestFingerprint: Self.readinessFingerprint(for: activity, target: readinessTarget),
            readinessTarget: readinessTarget
        )
    }

    private func calculate(
        for activity: ActivityOccurrence,
        destination: ExactDestination,
        arriveBy: Date,
        requestFingerprint fingerprint: String,
        readinessTarget: TravelReadinessTarget?
    ) async {

        if activityFingerprint != fingerprint {
            cancel()
            activityFingerprint = fingerprint
        }
        activityKey = activity.id.occurrenceKey

        switch locationProvider.authorizationState {
        case .denied:
            state = .unavailable(.locationDenied)
            return
        case .restricted:
            state = .unavailable(.locationRestricted)
            return
        case .unavailable:
            state = .unavailable(.locationServicesDisabled)
            return
        case .notDetermined, .enabled:
            break
        }

        let token = UUID()
        requestToken = token
        state = .calculating

        let origin: CLLocation
        do {
            origin = try await locationProvider.requestCurrentLocation()
        } catch {
            guard isCurrentRequest(token: token, fingerprint: fingerprint, activity: activity) else { return }
            requestToken = nil
            state = .unavailable(locationFailureReason(for: error))
            return
        }

        do {
            let estimate = try await calculator.estimate(
                occurrenceKey: activity.id.occurrenceKey,
                origin: origin.coordinate,
                destination: destination,
                arriveBy: arriveBy
            )
            guard isCurrentRequest(token: token, fingerprint: fingerprint, activity: activity) else { return }
            requestToken = nil
            state = .current(readinessTarget.map(estimate.applying(readinessTarget:)) ?? estimate)
        } catch {
            guard isCurrentRequest(token: token, fingerprint: fingerprint, activity: activity) else { return }
            requestToken = nil
            state = .unavailable(.routeUnavailable)
        }
    }

    func cancel() {
        requestToken = nil
        locationProvider.cancel()
        calculator.cancel()
        state = .notCalculated
    }

    func openInMaps(for activity: ActivityOccurrence) -> Bool {
        guard let destination = activity.exactDestination else { return false }
        return calculator.openInMaps(destination: destination)
    }

    private func initialState(for activity: ActivityOccurrence?) -> TravelState {
        guard activity?.exactDestination != nil else { return .unavailable(.noExactDestination) }
        switch locationProvider.authorizationState {
        case .notDetermined: return .unavailable(.locationPermissionNeeded)
        case .denied: return .unavailable(.locationDenied)
        case .restricted: return .unavailable(.locationRestricted)
        case .unavailable: return .unavailable(.locationServicesDisabled)
        case .enabled: return .notCalculated
        }
    }

    private func initialState(
        for activity: ActivityOccurrence?,
        readinessTarget: TravelReadinessTarget?
    ) -> TravelState {
        if let readinessTarget,
           activity?.id.occurrenceKey != readinessTarget.exactTarget.opaqueID
            || activity?.exactDestination != readinessTarget.destination {
            return .unavailable(.readinessTargetMismatch)
        }
        if let readinessTarget, !readinessTarget.hasCurrentSourceEvidence(at: .now) {
            return .unavailable(.readinessEvidenceStale)
        }
        return initialState(for: activity)
    }

    private func isCurrentRequest(token: UUID, fingerprint: String, activity: ActivityOccurrence) -> Bool {
        requestToken == token
            && activityFingerprint == fingerprint
            && activityKey == activity.id.occurrenceKey
    }

    private static func activityFingerprint(for activity: ActivityOccurrence) -> String {
        "\(activity.id.occurrenceKey)|\(Int(activity.start.timeIntervalSince1970))|\(activity.exactDestination?.fingerprintSource ?? "none")"
    }

    private static func readinessFingerprint(
        for activity: ActivityOccurrence,
        target: TravelReadinessTarget
    ) -> String {
        [
            activityFingerprint(for: activity),
            target.evidenceSignature,
            String(Int(target.routeArrivalTarget.timeIntervalSince1970)),
            target.destination.fingerprintSource
        ].joined(separator: "|")
    }

    private func locationFailureReason(for error: any Error) -> TravelUnavailableReason {
        guard let error = error as? OneShotLocationError else { return .locationUnavailable }
        switch error {
        case .permissionDenied: return .locationDenied
        case .restricted: return .locationRestricted
        case .servicesDisabled: return .locationServicesDisabled
        case .insufficientAccuracy: return .insufficientLocationAccuracy
        case .unavailable, .requestInProgress: return .locationUnavailable
        }
    }
}
