import Foundation

/// A visible local handoff state. It deliberately keeps the resolver's one-use
/// intent opaque and contains no inferred provider or reservation destination.
enum TripSafeActionFlowResult: Equatable {
    case prepared(ReviewedTravelHandoffConfirmation)
    case cancelled
    case executed(action: ReviewedTravelHandoffAction, url: URL)
    case unavailable(TripSafeActionUnavailableReason)
}

enum TripSafeActionUnavailableReason: Equatable {
    case noPreparedAction
    case invalidReviewedValue
    case intent(ReviewedTravelHandoffIntentRejection)
    case invalidDestination

    var message: String {
        switch self {
        case .noPreparedAction:
            "This action needs a fresh review. Nothing was opened."
        case .invalidReviewedValue:
            "This reviewed value is unavailable for a safe handoff. Nothing was opened."
        case .intent(.expired):
            "This confirmation expired. Review the saved value again before opening anything."
        case .intent(.alreadyConsumed):
            "That confirmation was already used. Review the saved value again before opening anything."
        case .intent(.reviewChanged), .intent(.targetChanged), .intent(.malformedCurrentTarget):
            "The reviewed value changed. Review it again before opening anything."
        case .intent(.unknown):
            "This confirmation is no longer available. Review the saved value again."
        case .invalidDestination:
            "Minder could not make a safe destination from this reviewed value. Nothing was opened."
        }
    }
}

/// Owns the two explicit steps for a local Maps or Phone handoff. Calling
/// `prepare` alone never invokes the supplied executor.
final class TripSafeActionReviewFlow {
    private let resolver: ReviewedTravelHandoffResolver
    private(set) var reviewIdentity: ReviewedTravelHandoffReviewIdentity
    private(set) var confirmation: ReviewedTravelHandoffConfirmation?

    init(resolver: ReviewedTravelHandoffResolver = .init()) {
        self.resolver = resolver
        reviewIdentity = resolver.makeReviewIdentity()
    }

    @discardableResult
    func prepare(
        action: ReviewedTravelHandoffAction,
        reviewedValue: String
    ) -> TripSafeActionFlowResult {
        let confirmation: ReviewedTravelHandoffConfirmation
        switch action {
        case .directions:
            confirmation = resolver.prepareDirections(
                reviewedAddress: reviewedValue,
                reviewIdentity: reviewIdentity
            )
        case .call:
            confirmation = resolver.prepareCall(
                reviewedPhoneNumber: reviewedValue,
                reviewIdentity: reviewIdentity
            )
        }
        self.confirmation = confirmation
        return .prepared(confirmation)
    }

    @discardableResult
    func cancel() -> TripSafeActionFlowResult {
        confirmation = nil
        return .cancelled
    }

    /// A review edit invalidates pending approval even if a later edit restores
    /// the same displayed string.
    func refreshReviewIdentity() {
        reviewIdentity = resolver.makeReviewIdentity()
    }

    @discardableResult
    func confirm(
        currentReviewedValue: String,
        execute: (URL) -> Void
    ) -> TripSafeActionFlowResult {
        guard let confirmation, let intent = confirmation.intent else {
            return .unavailable(confirmation == nil ? .noPreparedAction : .invalidReviewedValue)
        }

        switch resolver.consume(
            intent,
            action: confirmation.action,
            currentReviewedValue: currentReviewedValue,
            reviewIdentity: reviewIdentity
        ) {
        case .authorized(let authorization):
            guard let url = ReviewedLodgingActionURL.make(for: authorization) else {
                return .unavailable(.invalidDestination)
            }
            execute(url)
            return .executed(action: authorization.action, url: url)
        case .rejected(let rejection):
            return .unavailable(.intent(rejection))
        }
    }
}

/// Builds only platform URLs from a resolver-authorized, normalized target.
/// It does not geocode, attach a provider, or manufacture an app deep link.
enum ReviewedLodgingActionURL {
    static func make(for authorization: ReviewedTravelHandoffAuthorization) -> URL? {
        switch authorization.action {
        case .directions:
            var components = URLComponents()
            components.scheme = "https"
            components.host = "maps.apple.com"
            components.path = "/"
            components.queryItems = [URLQueryItem(name: "daddr", value: authorization.displayTarget)]
            return components.url
        case .call:
            return URL(string: "tel:\(authorization.displayTarget)")
        }
    }
}
