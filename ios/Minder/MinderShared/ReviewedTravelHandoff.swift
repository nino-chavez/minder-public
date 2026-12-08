import Foundation

/// The only reviewed travel actions this local foundation can prepare. It does
/// not know how to open Maps, place a call, or construct a provider URL.
enum ReviewedTravelHandoffAction: String, Equatable, Sendable {
    case directions
    case call
}

/// A UI-owned revision identifier. The UI creates a new identity whenever the
/// reviewed target changes, which invalidates any confirmation from the prior
/// review state.
struct ReviewedTravelHandoffReviewIdentity: Equatable, Hashable, Sendable {
    fileprivate let value: UUID
}

/// An opaque, one-use approval handle. Its action and target remain in the
/// resolver's in-memory record instead of being editable token fields.
struct ReviewedTravelHandoffIntent: Equatable, Hashable, Sendable {
    fileprivate let value: UUID
}

enum ReviewedTravelHandoffValidation: Equatable, Sendable {
    case ready
    case rejected(ReviewedTravelHandoffRejection)
}

enum ReviewedTravelHandoffRejection: Equatable, Sendable {
    case empty
    case malformedAddress
    case malformedPhoneNumber
}

/// The only safe fallback in this foundation is showing a copyable target to
/// the person. It cannot open an external app by itself.
enum ReviewedTravelHandoffFallback: Equatable, Sendable {
    case copyExactTarget(String)
    case unavailable
}

/// Makes the non-executing boundary visible to a later UI layer.
enum ReviewedTravelHandoffExecutionState: Equatable, Sendable {
    case requiresExplicitConfirmation
}

/// What a later UI must show before it may ask the resolver to consume a
/// one-use intent. `displayTarget` is always the exact normalized target that
/// the resolver bound to the intent; no provider or deep-link target exists.
struct ReviewedTravelHandoffConfirmation: Equatable, Sendable {
    let action: ReviewedTravelHandoffAction
    let displayTarget: String?
    let validation: ReviewedTravelHandoffValidation
    let fallback: ReviewedTravelHandoffFallback
    let executionState: ReviewedTravelHandoffExecutionState
    let intent: ReviewedTravelHandoffIntent?
}

/// The result of consuming a confirmation token. This authorizes a later UI
/// handoff only; it deliberately contains no executable URL or app command.
struct ReviewedTravelHandoffAuthorization: Equatable, Sendable {
    let action: ReviewedTravelHandoffAction
    let displayTarget: String
    let fallback: ReviewedTravelHandoffFallback
}

enum ReviewedTravelHandoffConsumption: Equatable, Sendable {
    case authorized(ReviewedTravelHandoffAuthorization)
    case rejected(ReviewedTravelHandoffIntentRejection)
}

enum ReviewedTravelHandoffIntentRejection: Equatable, Sendable {
    case unknown
    case expired
    case alreadyConsumed
    case reviewChanged
    case targetChanged
    case malformedCurrentTarget
}

protocol ReviewedTravelHandoffClock {
    var now: Date { get }
}

struct SystemReviewedTravelHandoffClock: ReviewedTravelHandoffClock {
    var now: Date { .now }
}

protocol ReviewedTravelHandoffIdentityGenerating {
    func makeIdentity() -> UUID
}

struct SystemReviewedTravelHandoffIdentityGenerator: ReviewedTravelHandoffIdentityGenerating {
    func makeIdentity() -> UUID { UUID() }
}

/// Local, deterministic preparation and approval for reviewed lodging
/// directions and phone calls. This object stores only normalized reviewed
/// targets for the lifetime of its tokens; it never retains an intake document.
final class ReviewedTravelHandoffResolver {
    private struct PendingIntent {
        let action: ReviewedTravelHandoffAction
        let target: String
        let reviewIdentity: ReviewedTravelHandoffReviewIdentity
        let expiresAt: Date
    }

    private let clock: any ReviewedTravelHandoffClock
    private let identityGenerator: any ReviewedTravelHandoffIdentityGenerating
    private let tokenLifetime: TimeInterval
    private var pendingIntents: [UUID: PendingIntent] = [:]
    /// Rejections outlive their pending authority without retaining a target.
    private var retiredIntentRejections: [UUID: ReviewedTravelHandoffIntentRejection] = [:]

    init(
        clock: any ReviewedTravelHandoffClock = SystemReviewedTravelHandoffClock(),
        identityGenerator: any ReviewedTravelHandoffIdentityGenerating = SystemReviewedTravelHandoffIdentityGenerator(),
        tokenLifetime: TimeInterval = 60
    ) {
        self.clock = clock
        self.identityGenerator = identityGenerator
        self.tokenLifetime = max(0, tokenLifetime)
    }

    func makeReviewIdentity() -> ReviewedTravelHandoffReviewIdentity {
        .init(value: identityGenerator.makeIdentity())
    }

    /// Test-only-safe observability: this reveals a count, never a target.
    var pendingIntentCount: Int { pendingIntents.count }

    func prepareDirections(
        reviewedAddress: String,
        reviewIdentity: ReviewedTravelHandoffReviewIdentity
    ) -> ReviewedTravelHandoffConfirmation {
        prepare(action: .directions, reviewedValue: reviewedAddress, reviewIdentity: reviewIdentity)
    }

    func prepareCall(
        reviewedPhoneNumber: String,
        reviewIdentity: ReviewedTravelHandoffReviewIdentity
    ) -> ReviewedTravelHandoffConfirmation {
        prepare(action: .call, reviewedValue: reviewedPhoneNumber, reviewIdentity: reviewIdentity)
    }

    /// The caller supplies its current reviewed value again at confirmation
    /// time. This rejects a stale token even when a UI accidentally keeps the
    /// old review identity after an edit.
    func consume(
        _ intent: ReviewedTravelHandoffIntent,
        action: ReviewedTravelHandoffAction,
        currentReviewedValue: String,
        reviewIdentity: ReviewedTravelHandoffReviewIdentity
    ) -> ReviewedTravelHandoffConsumption {
        guard let pending = pendingIntents[intent.value] else {
            return .rejected(retiredIntentRejections[intent.value] ?? .unknown)
        }
        guard clock.now <= pending.expiresAt else {
            retire(intent, as: .expired)
            return .rejected(.expired)
        }
        guard pending.reviewIdentity == reviewIdentity else {
            retire(intent, as: .reviewChanged)
            return .rejected(.reviewChanged)
        }
        guard pending.action == action else {
            retire(intent, as: .targetChanged)
            return .rejected(.targetChanged)
        }
        guard let currentTarget = normalizedTarget(for: action, reviewedValue: currentReviewedValue) else {
            retire(intent, as: .malformedCurrentTarget)
            return .rejected(.malformedCurrentTarget)
        }
        guard pending.target == currentTarget else {
            retire(intent, as: .targetChanged)
            return .rejected(.targetChanged)
        }

        retire(intent, as: .alreadyConsumed)
        return .authorized(.init(
            action: pending.action,
            displayTarget: pending.target,
            fallback: .copyExactTarget(pending.target)
        ))
    }

    private func retire(
        _ intent: ReviewedTravelHandoffIntent,
        as rejection: ReviewedTravelHandoffIntentRejection
    ) {
        pendingIntents.removeValue(forKey: intent.value)
        retiredIntentRejections[intent.value] = rejection
    }

    private func prepare(
        action: ReviewedTravelHandoffAction,
        reviewedValue: String,
        reviewIdentity: ReviewedTravelHandoffReviewIdentity
    ) -> ReviewedTravelHandoffConfirmation {
        guard let target = normalizedTarget(for: action, reviewedValue: reviewedValue) else {
            return .init(
                action: action,
                displayTarget: nil,
                validation: .rejected(rejection(for: action, value: reviewedValue)),
                fallback: .unavailable,
                executionState: .requiresExplicitConfirmation,
                intent: nil
            )
        }

        let tokenID = identityGenerator.makeIdentity()
        pendingIntents[tokenID] = .init(
            action: action,
            target: target,
            reviewIdentity: reviewIdentity,
            expiresAt: clock.now.addingTimeInterval(tokenLifetime)
        )
        return .init(
            action: action,
            displayTarget: target,
            validation: .ready,
            fallback: .copyExactTarget(target),
            executionState: .requiresExplicitConfirmation,
            intent: .init(value: tokenID)
        )
    }

    private func normalizedTarget(
        for action: ReviewedTravelHandoffAction,
        reviewedValue: String
    ) -> String? {
        switch action {
        case .directions:
            normalizedAddress(reviewedValue)
        case .call:
            normalizedPhoneNumber(reviewedValue)
        }
    }

    private func rejection(
        for action: ReviewedTravelHandoffAction,
        value: String
    ) -> ReviewedTravelHandoffRejection {
        guard !collapsedWhitespace(value).isEmpty else { return .empty }
        switch action {
        case .directions:
            return .malformedAddress
        case .call:
            return .malformedPhoneNumber
        }
    }

    /// Directions are safe only for a complete street-and-locality target. We
    /// preserve its words and punctuation, changing whitespace only.
    private func normalizedAddress(_ value: String) -> String? {
        let target = collapsedWhitespace(value)
        guard !target.isEmpty,
              target.count <= 240,
              !target.contains("://"),
              !target.contains("@") else {
            return nil
        }

        let components = target.split(separator: ",", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard components.count >= 2,
              components.allSatisfy({ !$0.isEmpty }),
              let street = components.first,
              street.unicodeScalars.contains(where: CharacterSet.decimalDigits.contains),
              street.unicodeScalars.contains(where: CharacterSet.letters.contains),
              components.dropFirst().contains(where: { $0.unicodeScalars.contains(where: CharacterSet.letters.contains) }) else {
            return nil
        }
        return components.joined(separator: ", ")
    }

    /// Phone punctuation and whitespace do not carry meaning for a handoff.
    /// The normal form preserves an optional leading plus and the exact digits,
    /// without adding a country code, extension, or provider-specific route.
    private func normalizedPhoneNumber(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let allowed = CharacterSet.decimalDigits
            .union(.whitespacesAndNewlines)
            .union(CharacterSet(charactersIn: "+-()."))
        guard trimmed.unicodeScalars.allSatisfy(allowed.contains) else { return nil }

        let scalars = Array(trimmed.unicodeScalars)
        let plusIndices = scalars.indices.filter { scalars[$0] == "+" }
        guard plusIndices.count <= 1,
              plusIndices.first.map({ $0 == scalars.firstIndex(where: { !CharacterSet.whitespacesAndNewlines.contains($0) }) }) ?? true else {
            return nil
        }

        var depth = 0
        for scalar in scalars {
            if scalar == "(" { depth += 1 }
            if scalar == ")" {
                depth -= 1
                if depth < 0 { return nil }
            }
        }
        guard depth == 0 else { return nil }

        let digits = String(String.UnicodeScalarView(scalars.filter(CharacterSet.decimalDigits.contains)))
        guard (7...15).contains(digits.count) else { return nil }
        return plusIndices.isEmpty ? digits : "+\(digits)"
    }

    private func collapsedWhitespace(_ value: String) -> String {
        value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
