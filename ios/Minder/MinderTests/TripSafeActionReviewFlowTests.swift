import Foundation
import Testing
@testable import Minder

struct TripSafeActionReviewFlowTests {
    @Test func preparationAndCancellationNeverInvokeAnExternalAction() {
        let flow = TripSafeActionReviewFlow()
        let spy = URLExecutionSpy()

        let prepared = flow.prepare(
            action: .directions,
            reviewedValue: "1403 Irving Street, Rahway, NJ"
        )
        guard case .prepared(let confirmation) = prepared else {
            Issue.record("Expected a visible confirmation")
            return
        }
        #expect(confirmation.intent != nil)
        #expect(spy.urls.isEmpty)

        #expect(flow.cancel() == .cancelled)
        #expect(spy.urls.isEmpty)
        #expect(flow.confirm(
            currentReviewedValue: "1403 Irving Street, Rahway, NJ",
            execute: spy.execute
        ) == .unavailable(.noPreparedAction))
        #expect(spy.urls.isEmpty)
    }

    @Test func onlySecondExplicitConfirmInvokesInjectedExecutorOnce() {
        let flow = TripSafeActionReviewFlow()
        let spy = URLExecutionSpy()
        let number = "+1 (312) 555-0180"

        _ = flow.prepare(action: .call, reviewedValue: number)
        #expect(spy.urls.isEmpty)

        #expect(flow.confirm(currentReviewedValue: number, execute: spy.execute) == .executed(
            action: .call,
            url: URL(string: "tel:+13125550180")!
        ))
        #expect(spy.urls == [URL(string: "tel:+13125550180")!])

        #expect(flow.confirm(currentReviewedValue: number, execute: spy.execute) == .unavailable(.intent(.alreadyConsumed)))
        #expect(spy.urls == [URL(string: "tel:+13125550180")!])
    }

    @Test func editedOrExpiredReviewCannotExecuteAndNeedsFreshPreparation() {
        let editedFlow = TripSafeActionReviewFlow()
        let editedSpy = URLExecutionSpy()
        _ = editedFlow.prepare(action: .directions, reviewedValue: "1403 Irving Street, Rahway, NJ")
        editedFlow.refreshReviewIdentity()
        #expect(editedFlow.confirm(
            currentReviewedValue: "1403 Irving Street, Rahway, NJ",
            execute: editedSpy.execute
        ) == .unavailable(.intent(.reviewChanged)))
        #expect(editedSpy.urls.isEmpty)

        let clock = TripSafeActionMutableClock(now: Date(timeIntervalSince1970: 1_788_000_000))
        let expiringFlow = TripSafeActionReviewFlow(
            resolver: .init(clock: clock, tokenLifetime: 1)
        )
        let expiringSpy = URLExecutionSpy()
        _ = expiringFlow.prepare(action: .call, reviewedValue: "312-555-0180")
        clock.now = clock.now.addingTimeInterval(2)
        #expect(expiringFlow.confirm(
            currentReviewedValue: "312-555-0180",
            execute: expiringSpy.execute
        ) == .unavailable(.intent(.expired)))
        #expect(expiringSpy.urls.isEmpty)
    }

    @Test func invalidOrMissingValuesRemainUnavailableAndNeverExecute() {
        let invalidFlow = TripSafeActionReviewFlow()
        let invalidSpy = URLExecutionSpy()
        _ = invalidFlow.prepare(action: .call, reviewedValue: "front desk")
        #expect(invalidFlow.confirm(
            currentReviewedValue: "front desk",
            execute: invalidSpy.execute
        ) == .unavailable(.invalidReviewedValue))
        #expect(invalidSpy.urls.isEmpty)

        let missingFlow = TripSafeActionReviewFlow()
        let missingSpy = URLExecutionSpy()
        _ = missingFlow.prepare(action: .directions, reviewedValue: "")
        #expect(missingFlow.confirm(currentReviewedValue: "", execute: missingSpy.execute) == .unavailable(.invalidReviewedValue))
        #expect(missingSpy.urls.isEmpty)
    }

    @Test func directionsUsesPercentEncodedExactAddressAndCallUsesExactNormalizedNumber() {
        let flow = TripSafeActionReviewFlow()
        let spy = URLExecutionSpy()
        let address = "1403 King & Queen Street, Rahway, NJ"
        _ = flow.prepare(action: .directions, reviewedValue: address)

        guard case .executed(_, let mapsURL) = flow.confirm(currentReviewedValue: address, execute: spy.execute) else {
            Issue.record("Expected a Maps handoff")
            return
        }
        let components = URLComponents(url: mapsURL, resolvingAgainstBaseURL: false)
        #expect(mapsURL.scheme == "https")
        #expect(mapsURL.host == "maps.apple.com")
        #expect(components?.queryItems == [URLQueryItem(name: "daddr", value: address)])
        #expect(mapsURL.absoluteString.contains("%26"))
        #expect(!mapsURL.absoluteString.contains(" "))
    }
}

private final class URLExecutionSpy {
    private(set) var urls: [URL] = []

    func execute(_ url: URL) {
        urls.append(url)
    }
}

private final class TripSafeActionMutableClock: ReviewedTravelHandoffClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}
