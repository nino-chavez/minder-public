import CoreLocation
import Foundation
import Testing
@testable import Minder

struct TravelServiceTests {
    @Test @MainActor func typedLocationWithoutCoordinatesNeverRequestsLocationRoutesOrMaps() async {
        let location = FakeOneShotLocationProvider()
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: location, calculator: calculator)
        let activity = activity(destination: nil)

        model.resetIfNeeded(for: activity)
        await model.calculate(for: activity)

        #expect(model.state == .unavailable(.noExactDestination))
        #expect(location.requestCount == 0)
        #expect(calculator.estimateInputs.isEmpty)
        #expect(!model.openInMaps(for: activity))
        #expect(calculator.openedDestinations.isEmpty)
    }

    @Test @MainActor func resetMapsEveryLocationAuthorizationStateWithoutRequestingLocation() {
        let cases: [(LocationAuthorizationState, TravelState)] = [
            (.notDetermined, .unavailable(.locationPermissionNeeded)),
            (.denied, .unavailable(.locationDenied)),
            (.restricted, .unavailable(.locationRestricted)),
            (.unavailable, .unavailable(.locationServicesDisabled)),
            (.enabled, .notCalculated)
        ]

        for (authorization, expectedState) in cases {
            let location = FakeOneShotLocationProvider(authorizationState: authorization)
            let model = ActivityTravelModel(locationProvider: location, calculator: FakeDriveTimeCalculator())

            model.resetIfNeeded(for: activity())

            #expect(model.state == expectedState)
            #expect(location.requestCount == 0)
        }
    }

    @Test @MainActor func calculationMapsLocationAndRouteFailuresHonestly() async {
        let locationFailures: [(any Error, TravelUnavailableReason)] = [
            (OneShotLocationError.permissionDenied, .locationDenied),
            (OneShotLocationError.restricted, .locationRestricted),
            (OneShotLocationError.servicesDisabled, .locationServicesDisabled),
            (OneShotLocationError.insufficientAccuracy, .insufficientLocationAccuracy),
            (OneShotLocationError.unavailable, .locationUnavailable),
            (TravelTestFailure.location, .locationUnavailable)
        ]

        for (error, expectedReason) in locationFailures {
            let location = FakeOneShotLocationProvider(result: .failure(error))
            let model = ActivityTravelModel(locationProvider: location, calculator: FakeDriveTimeCalculator())

            await model.calculate(for: activity())

            #expect(model.state == .unavailable(expectedReason))
        }

        let calculator = FakeDriveTimeCalculator(result: .failure(TravelTestFailure.route))
        let model = ActivityTravelModel(locationProvider: FakeOneShotLocationProvider(), calculator: calculator)
        await model.calculate(for: activity())

        #expect(model.state == .unavailable(.routeUnavailable))
    }

    @Test func freshnessBoundaryIsExplicitAndNeverTreatsTheThresholdAsCurrent() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let estimate = estimate(calculatedAt: now)

        #expect(!estimate.isStale(at: now.addingTimeInterval(TravelEstimate.freshnessInterval - 0.001)))
        #expect(estimate.isStale(at: now.addingTimeInterval(TravelEstimate.freshnessInterval)))
    }

    @Test @MainActor func calculatorReceivesExactDestinationAndArrivalBufferAndMapsUsesTheSameDestination() async throws {
        let destination = ExactDestination(
            name: "North Field",
            displayAddress: "123 North Street",
            latitude: 41.881,
            longitude: -87.623
        )
        let activity = activity(destination: destination)
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: FakeOneShotLocationProvider(), calculator: calculator)

        await model.calculate(for: activity)

        let input = try #require(calculator.estimateInputs.first)
        #expect(input.occurrenceKey == activity.id.occurrenceKey)
        #expect(input.destination == destination)
        #expect(input.origin.latitude == 41.9)
        #expect(input.origin.longitude == -87.6)
        #expect(input.arriveBy == activity.start.addingTimeInterval(-ActivityTravelModel.defaultArrivalBuffer))
        #expect(model.openInMaps(for: activity))
        #expect(calculator.openedDestinations == [destination])
    }

    @Test @MainActor func cancelingARequestNeverPublishesItsLateEstimate() async {
        let location = DeferredOneShotLocationProvider()
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: location, calculator: calculator)
        let activity = activity()

        let task = Task { @MainActor in await model.calculate(for: activity) }
        await Task.yield()
        model.cancel()
        location.succeed(with: origin)
        await task.value

        #expect(model.state == .notCalculated)
    }

    @Test @MainActor func changingTheSameOccurrenceStartRejectsItsLateEstimate() async {
        let location = DeferredOneShotLocationProvider()
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: location, calculator: calculator)
        let original = activity()
        var moved = original
        moved = ActivityOccurrence(
            id: original.id,
            childName: original.childName,
            emoji: original.emoji,
            color: original.color,
            title: original.title,
            start: original.start.addingTimeInterval(900),
            end: original.end.addingTimeInterval(900),
            locationName: original.locationName,
            locationAddress: original.locationAddress,
            packingItems: original.packingItems,
            notes: original.notes,
            exactDestination: original.exactDestination
        )

        let task = Task { @MainActor in await model.calculate(for: original) }
        await Task.yield()
        model.resetIfNeeded(for: moved)
        location.succeed(with: origin)
        await task.value

        #expect(model.state == .notCalculated)
    }

    @Test @MainActor func changingTheSameOccurrenceDestinationRejectsItsLateEstimate() async {
        let location = DeferredOneShotLocationProvider()
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: location, calculator: calculator)
        let original = activity()
        var redirected = original
        redirected.exactDestination = ExactDestination(
            name: "South Field",
            displayAddress: "456 South Street",
            latitude: 41.78,
            longitude: -87.59
        )

        let task = Task { @MainActor in await model.calculate(for: original) }
        await Task.yield()
        model.resetIfNeeded(for: redirected)
        location.succeed(with: origin)
        await task.value

        #expect(model.state == .notCalculated)
    }

    @Test @MainActor func reviewedFlightTargetReplacesTheGenericFiveMinuteArrivalAnchor() async throws {
        let activity = activity()
        let routeTarget = activity.start.addingTimeInterval(-3 * 60 * 60)
        let readinessTarget = try #require(makeReadinessTarget(for: activity, routeTarget: routeTarget))
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(
            locationProvider: FakeOneShotLocationProvider(),
            calculator: calculator
        )

        await model.calculate(for: activity, readinessTarget: readinessTarget)

        let input = try #require(calculator.estimateInputs.first)
        #expect(input.arriveBy == routeTarget)
        #expect(input.arriveBy != activity.start.addingTimeInterval(-ActivityTravelModel.defaultArrivalBuffer))
        guard case let .current(estimate) = model.state else {
            Issue.record("Expected a current readiness estimate")
            return
        }
        #expect(estimate.readinessEvidenceSignature == readinessTarget.evidenceSignature)
        #expect(estimate.readinessMilestone == .boarding)
    }

    @Test @MainActor func staleFlightEvidenceNeverRequestsLocationOrRoute() async throws {
        let activity = activity()
        let location = FakeOneShotLocationProvider()
        let calculator = FakeDriveTimeCalculator()
        let model = ActivityTravelModel(locationProvider: location, calculator: calculator)
        let readinessTarget = try #require(makeReadinessTarget(
            for: activity,
            routeTarget: activity.start.addingTimeInterval(-3 * 60 * 60),
            sourceEvidenceFreshThrough: .distantPast
        ))

        await model.calculate(for: activity, readinessTarget: readinessTarget)

        #expect(model.state == .unavailable(.readinessEvidenceStale))
        #expect(location.requestCount == 0)
        #expect(calculator.estimateInputs.isEmpty)
    }

    private let origin = CLLocation(latitude: 41.9, longitude: -87.6)

    private func activity(destination: ExactDestination? = ExactDestination(
        name: "North Field",
        displayAddress: "123 North Street",
        latitude: 41.881,
        longitude: -87.623
    )) -> ActivityOccurrence {
        let start = Date(timeIntervalSince1970: 1_800_100_000)
        return ActivityOccurrence(
            id: ActivityIdentity(calendarIdentifier: "calendar", sourceEventIdentifier: "event", occurrenceStart: start),
            childName: "Unassigned",
            emoji: "calendar",
            color: .lavender,
            title: "Practice",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: destination?.name ?? "North Field",
            locationAddress: destination?.displayAddress,
            packingItems: [],
            notes: [],
            exactDestination: destination
        )
    }

    private func estimate(calculatedAt: Date) -> TravelEstimate {
        TravelEstimate(
            occurrenceKey: "calendar|event|1800100000",
            destinationFingerprint: "41.881000|-87.623000",
            expectedTravelSeconds: 1_200,
            distanceMeters: 12_000,
            expectedDepartureDate: calculatedAt.addingTimeInterval(3_000),
            expectedArrivalDate: calculatedAt.addingTimeInterval(4_200),
            calculatedAt: calculatedAt
        )
    }

    private func makeReadinessTarget(
        for activity: ActivityOccurrence,
        routeTarget: Date,
        sourceEvidenceFreshThrough: Date = .distantFuture
    ) -> TravelReadinessTarget? {
        guard let destination = activity.exactDestination else { return nil }
        return TravelReadinessTarget(
            exactTarget: ExactTargetIdentity(kind: .calendarEvent, opaqueID: activity.id.occurrenceKey),
            milestone: .boarding,
            airportReadyAt: routeTarget.addingTimeInterval(40 * 60),
            routeArrivalTarget: routeTarget,
            destination: destination,
            departureAt: activity.start,
            boardingAt: activity.start.addingTimeInterval(-60 * 60),
            checkInDeadlineAt: nil,
            bagDropDeadlineAt: nil,
            securityCheckInBufferSeconds: 30 * 60,
            parkingTransitBufferSeconds: 15 * 60,
            personalBufferSeconds: 25 * 60,
            isDepartureFallback: false,
            sourceEvidenceIDs: [],
            evidenceSignature: "readiness-v1",
            oldestSourceObservationAt: activity.start.addingTimeInterval(-24 * 60 * 60),
            sourceEvidenceFreshThrough: sourceEvidenceFreshThrough
        )
    }
}

private enum TravelTestFailure: Error {
    case location
    case route
}

@MainActor
private final class FakeOneShotLocationProvider: OneShotLocationProviding {
    var authorizationState: LocationAuthorizationState
    var result: Result<CLLocation, any Error>
    private(set) var requestCount = 0
    private(set) var cancelCount = 0

    init(
        authorizationState: LocationAuthorizationState = .enabled,
        result: Result<CLLocation, any Error> = .success(CLLocation(latitude: 41.9, longitude: -87.6))
    ) {
        self.authorizationState = authorizationState
        self.result = result
    }

    func requestCurrentLocation() async throws -> CLLocation {
        requestCount += 1
        return try result.get()
    }

    func cancel() {
        cancelCount += 1
    }
}

@MainActor
private final class DeferredOneShotLocationProvider: OneShotLocationProviding {
    var authorizationState: LocationAuthorizationState = .enabled
    private var continuation: CheckedContinuation<CLLocation, any Error>?

    func requestCurrentLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
        }
    }

    func cancel() {
        // Keep the continuation alive so this fake can simulate a late Core Location callback.
    }

    func succeed(with location: CLLocation) {
        let pending = continuation
        continuation = nil
        pending?.resume(returning: location)
    }
}

@MainActor
private final class FakeDriveTimeCalculator: DriveTimeCalculating {
    struct EstimateInput {
        let occurrenceKey: String
        let origin: CLLocationCoordinate2D
        let destination: ExactDestination
        let arriveBy: Date
    }

    var result: Result<TravelEstimate, any Error>?
    private(set) var estimateInputs: [EstimateInput] = []
    private(set) var openedDestinations: [ExactDestination] = []
    private(set) var cancelCount = 0

    init(result: Result<TravelEstimate, any Error>? = nil) {
        self.result = result
    }

    func estimate(
        occurrenceKey: String,
        origin: CLLocationCoordinate2D,
        destination: ExactDestination,
        arriveBy: Date
    ) async throws -> TravelEstimate {
        estimateInputs.append(EstimateInput(
            occurrenceKey: occurrenceKey,
            origin: origin,
            destination: destination,
            arriveBy: arriveBy
        ))
        if let result {
            return try result.get()
        }
        return TravelEstimate(
            occurrenceKey: occurrenceKey,
            destinationFingerprint: destination.fingerprintSource,
            expectedTravelSeconds: 1_200,
            distanceMeters: 12_000,
            expectedDepartureDate: arriveBy.addingTimeInterval(-1_200),
            expectedArrivalDate: arriveBy,
            calculatedAt: Date(timeIntervalSince1970: 1_800_000_000)
        )
    }

    func openInMaps(destination: ExactDestination) -> Bool {
        openedDestinations.append(destination)
        return true
    }

    func cancel() {
        cancelCount += 1
    }
}
