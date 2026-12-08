#if canImport(MapKit)
import Foundation
import MapKit
import Testing
@testable import Minder

struct TransportMapKitDirectionsBoundaryTests {
    @Test func doesNotCallMapKitWithoutAnExplicitAuthorizedFreshOnlineRequest() async {
        let provider = CountingProvider()
        for request in [
            makeRequest(requested: false),
            makeRequest(routingCapability: .unavailable),
            makeRequest(network: false),
            makeRequest(freshness: .stale),
            makeRequest(mode: .ride)
        ] {
            _ = await TransportMapKitDirectionsBoundary.calculate(request, provider: provider, now: Date(timeIntervalSince1970: 1_800_000_000))
        }
        #expect(provider.calls == 0)
    }

    @Test func routeErrorsRemainVisibleAndRetainTheExactRequest() async {
        let provider = CountingProvider()
        let request = makeRequest()
        let result = await TransportMapKitDirectionsBoundary.calculate(request, provider: provider, now: Date(timeIntervalSince1970: 1_800_000_000))
        #expect(result.status == .failed)
        #expect(result.request.requestID == request.requestID)
        #expect(result.request.originID == request.originID)
        #expect(result.request.destinationID == request.destinationID)
        #expect(provider.calls == 1)
    }

    @Test func reviewedEndpointsDoNotRequireDeviceLocationPermission() async {
        let provider = CountingProvider()
        let result = await TransportMapKitDirectionsBoundary.calculate(
            makeRequest(authorization: .denied),
            provider: provider,
            now: Date(timeIntervalSince1970: 1_800_000_000)
        )
        #expect(result.status == .failed)
        #expect(provider.calls == 1)
    }

    @Test func reviewedMapsHandoffReceivesBothExactEndpointsModeAndTiming() {
        let opener = RecordingMapOpener()
        let request = makeRequest(mode: .transit)
        #expect(opener.open(request))
        let opened = try! #require(opener.request)
        #expect(opened.originID == "origin")
        #expect(opened.destinationID == "destination")
        #expect(opened.origin.placemark.coordinate.latitude == 41.8781)
        #expect(opened.destination.placemark.coordinate.longitude == -87.6230)
        #expect(opened.mode == .transit)
        guard case let .departure(date) = opened.timing else { Issue.record("reviewed departure timing was lost"); return }
        #expect(date == Date(timeIntervalSince1970: 1_800_000_001))
        // The opener accepts only the reviewed request. It has no location
        // provider or device-current-location parameter to call.
        #expect(opener.calls == 1)
    }

    private func makeRequest(
        requested: Bool = true,
        authorization: TransportMapKitLocationAuthorization = .authorized,
        routingCapability: TransportMapKitRoutingCapability = .available,
        network: Bool = true,
        freshness: TransportMapKitFreshness = .current(validThrough: Date(timeIntervalSince1970: 1_800_000_100)),
        mode: TransportMode = .drive
    ) -> TransportMapKitRouteRequest {
        .init(requestID: "route-1", originID: "origin", destinationID: "destination", origin: .init(placemark: .init(coordinate: .init(latitude: 41.8781, longitude: -87.6298))), destination: .init(placemark: .init(coordinate: .init(latitude: 41.8810, longitude: -87.6230))), mode: mode, timing: .departure(Date(timeIntervalSince1970: 1_800_000_001)), freshness: freshness, userRequestedRoute: requested, locationAuthorization: authorization, routingCapability: routingCapability, networkAvailable: network)
    }
}

private final class CountingProvider: TransportMapKitDirectionsProviding, @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    var calls: Int { lock.lock(); defer { lock.unlock() }; return count }
    func calculate(_: MKDirections.Request) async throws -> MKDirections.Response {
        lock.lock(); count += 1; lock.unlock()
        throw CancellationError()
    }
}

private final class RecordingMapOpener: TransportMapKitOpening {
    private(set) var request: TransportMapKitRouteRequest?
    private(set) var calls = 0
    func open(_ request: TransportMapKitRouteRequest) -> Bool { calls += 1; self.request = request; return true }
}
#endif
