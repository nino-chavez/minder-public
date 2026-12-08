import Foundation
import Testing
@testable import Minder

struct ReviewedTravelHandoffTests {
    @Test func reviewedLodgingAddressShowsItsExactTargetAndCopyFallback() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()

        let confirmation = fixture.resolver.prepareDirections(
            reviewedAddress: "  1403   Irving Street,  Rahway, NJ  ",
            reviewIdentity: review
        )

        #expect(confirmation.action == .directions)
        #expect(confirmation.displayTarget == "1403 Irving Street, Rahway, NJ")
        #expect(confirmation.validation == .ready)
        #expect(confirmation.fallback == .copyExactTarget("1403 Irving Street, Rahway, NJ"))
        #expect(confirmation.executionState == .requiresExplicitConfirmation)
        #expect(confirmation.intent != nil)
    }

    @Test func reviewedPhoneShowsNormalizedDigitsWithoutAnImplicitCall() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()

        let confirmation = fixture.resolver.prepareCall(
            reviewedPhoneNumber: "+1 (312) 555-0180",
            reviewIdentity: review
        )

        #expect(confirmation.action == .call)
        #expect(confirmation.displayTarget == "+13125550180")
        #expect(confirmation.validation == .ready)
        #expect(confirmation.fallback == .copyExactTarget("+13125550180"))
        #expect(confirmation.executionState == .requiresExplicitConfirmation)
        #expect(confirmation.intent != nil)
    }

    @Test func emptyMalformedAndAmbiguousTargetsFailClosed() {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()

        let emptyAddress = fixture.resolver.prepareDirections(reviewedAddress: "  ", reviewIdentity: review)
        #expect(emptyAddress.validation == .rejected(.empty))
        #expect(emptyAddress.displayTarget == nil)
        #expect(emptyAddress.fallback == .unavailable)
        #expect(emptyAddress.intent == nil)

        let ambiguousAddress = fixture.resolver.prepareDirections(reviewedAddress: "Hotel lobby", reviewIdentity: review)
        #expect(ambiguousAddress.validation == .rejected(.malformedAddress))

        let providerLikeAddress = fixture.resolver.prepareDirections(
            reviewedAddress: "https://www.united.com, Chicago",
            reviewIdentity: review
        )
        #expect(providerLikeAddress.validation == .rejected(.malformedAddress))

        let malformedPhone = fixture.resolver.prepareCall(reviewedPhoneNumber: "Call the front desk", reviewIdentity: review)
        #expect(malformedPhone.validation == .rejected(.malformedPhoneNumber))
        #expect(malformedPhone.intent == nil)
    }

    @Test func editedAddressAndPhoneCannotConsumeTheirOriginalIntent() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()

        let addressIntent = try #require(fixture.resolver.prepareDirections(
            reviewedAddress: "1403 Irving Street, Rahway, NJ",
            reviewIdentity: review
        ).intent)
        let editedAddress = fixture.resolver.consume(
            addressIntent,
            action: .directions,
            currentReviewedValue: "1500 Main Street, Rahway, NJ",
            reviewIdentity: review
        )
        #expect(editedAddress == .rejected(.targetChanged))
        #expect(fixture.resolver.pendingIntentCount == 0)
        let restoredAddress = fixture.resolver.consume(
            addressIntent,
            action: .directions,
            currentReviewedValue: "1403 Irving Street, Rahway, NJ",
            reviewIdentity: review
        )
        #expect(restoredAddress == .rejected(.targetChanged))

        let phoneIntent = try #require(fixture.resolver.prepareCall(
            reviewedPhoneNumber: "312-555-0180",
            reviewIdentity: review
        ).intent)
        let editedPhone = fixture.resolver.consume(
            phoneIntent,
            action: .call,
            currentReviewedValue: "312-555-0199",
            reviewIdentity: review
        )
        #expect(editedPhone == .rejected(.targetChanged))
        #expect(fixture.resolver.pendingIntentCount == 0)
    }

    @Test func changedReviewIdentityAndExpiredIntentAreRejected() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()
        let changedReview = fixture.resolver.makeReviewIdentity()
        let intent = try #require(fixture.resolver.prepareDirections(
            reviewedAddress: "1403 Irving Street, Rahway, NJ",
            reviewIdentity: review
        ).intent)

        let changed = fixture.resolver.consume(
            intent,
            action: .directions,
            currentReviewedValue: "1403 Irving Street, Rahway, NJ",
            reviewIdentity: changedReview
        )
        #expect(changed == .rejected(.reviewChanged))
        #expect(fixture.resolver.pendingIntentCount == 0)
        let restoredReview = fixture.resolver.consume(
            intent,
            action: .directions,
            currentReviewedValue: "1403 Irving Street, Rahway, NJ",
            reviewIdentity: review
        )
        #expect(restoredReview == .rejected(.reviewChanged))

        let expiringIntent = try #require(fixture.resolver.prepareCall(
            reviewedPhoneNumber: "312-555-0180",
            reviewIdentity: review
        ).intent)
        fixture.clock.now = fixture.clock.now.addingTimeInterval(61)
        let expired = fixture.resolver.consume(
            expiringIntent,
            action: .call,
            currentReviewedValue: "312-555-0180",
            reviewIdentity: review
        )
        #expect(expired == .rejected(.expired))
        #expect(fixture.resolver.pendingIntentCount == 0)
        let repeatedExpired = fixture.resolver.consume(
            expiringIntent,
            action: .call,
            currentReviewedValue: "312-555-0180",
            reviewIdentity: review
        )
        #expect(repeatedExpired == .rejected(.expired))
    }

    @Test func malformedCurrentTargetRetiresItsPendingAuthority() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()
        let intent = try #require(fixture.resolver.prepareCall(
            reviewedPhoneNumber: "312-555-0180",
            reviewIdentity: review
        ).intent)

        let malformed = fixture.resolver.consume(
            intent,
            action: .call,
            currentReviewedValue: "call the desk",
            reviewIdentity: review
        )
        #expect(malformed == .rejected(.malformedCurrentTarget))
        #expect(fixture.resolver.pendingIntentCount == 0)
        let restored = fixture.resolver.consume(
            intent,
            action: .call,
            currentReviewedValue: "312-555-0180",
            reviewIdentity: review
        )
        #expect(restored == .rejected(.malformedCurrentTarget))
    }

    @Test func oneUseConsumptionAuthorizesOnlyTheReviewedCopyableTarget() throws {
        let fixture = ResolverFixture()
        let review = fixture.resolver.makeReviewIdentity()
        let intent = try #require(fixture.resolver.prepareCall(
            reviewedPhoneNumber: "312.555.0180",
            reviewIdentity: review
        ).intent)

        let first = fixture.resolver.consume(
            intent,
            action: .call,
            currentReviewedValue: "3125550180",
            reviewIdentity: review
        )
        #expect(first == .authorized(.init(
            action: .call,
            displayTarget: "3125550180",
            fallback: .copyExactTarget("3125550180")
        )))
        #expect(fixture.resolver.pendingIntentCount == 0)

        let second = fixture.resolver.consume(
            intent,
            action: .call,
            currentReviewedValue: "3125550180",
            reviewIdentity: review
        )
        #expect(second == .rejected(.alreadyConsumed))
    }
}

private final class ResolverFixture {
    let clock = MutableClock(now: Date(timeIntervalSince1970: 1_788_000_000))
    let resolver: ReviewedTravelHandoffResolver

    init() {
        resolver = .init(
            clock: clock,
            identityGenerator: SequentialIdentityGenerator(),
            tokenLifetime: 60
        )
    }
}

private final class MutableClock: ReviewedTravelHandoffClock {
    var now: Date

    init(now: Date) {
        self.now = now
    }
}

private final class SequentialIdentityGenerator: ReviewedTravelHandoffIdentityGenerating {
    private var next = 1

    func makeIdentity() -> UUID {
        defer { next += 1 }
        return UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(next)))
    }
}
