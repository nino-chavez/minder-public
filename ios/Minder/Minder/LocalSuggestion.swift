import CryptoKit
import Foundation

/// A local-only suggestion type. Each type starts disabled until the person
/// explicitly enables it in a future Minder settings surface.
enum LocalSuggestionKind: String, Codable, CaseIterable, Hashable {
    case lodgingAddress
    case departurePacking
}

/// An opaque identifier for the exact reviewed item the suggestion describes.
/// It deliberately contains no provider, calendar, or human-readable detail.
nonisolated struct LocalSuggestionTargetIdentity: Codable, Equatable, Hashable, Sendable {
    let token: UUID

    init(token: UUID) {
        self.token = token
    }

    /// Produces a stable opaque local target identifier without persisting the
    /// source occurrence key. This lets the existing local preference store
    /// scope a dismissal to one Calendar occurrence without retaining its text.
    init(opaqueSourceKey: String) {
        let bytes = Array(SHA256.hash(data: Data(opaqueSourceKey.utf8)))
        token = UUID(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3],
            bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11],
            bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}

enum LocalSuggestionReviewState: String, Codable, Equatable, Hashable {
    case raw
    case reviewed
}

/// Time must be explicitly reviewed. The engine never turns prose, an all-day
/// value, or an absent value into an actionable date.
enum LocalSuggestionTime: Equatable, Hashable {
    case exact(Date)
    case ambiguous
    case absent
}

enum LocalSuggestionPackingOwnership: String, Codable, Equatable, Hashable {
    case local
    case imported
}

/// Packing identity is opaque so only the evidence digest, not item text, is
/// retained for a dismissal.
struct LocalSuggestionPackingItem: Equatable, Hashable {
    let identity: LocalSuggestionTargetIdentity
    let ownership: LocalSuggestionPackingOwnership
    let isComplete: Bool

    init(
        identity: LocalSuggestionTargetIdentity,
        ownership: LocalSuggestionPackingOwnership,
        isComplete: Bool
    ) {
        self.identity = identity
        self.ownership = ownership
        self.isComplete = isComplete
    }
}

struct LocalSuggestionLodgingEvidence: Equatable {
    let target: LocalSuggestionTargetIdentity?
    let attention: ActivityAttention
    let reviewState: LocalSuggestionReviewState
    let stayStart: LocalSuggestionTime
    /// A missing or whitespace-only reviewed address is the only address state
    /// that can produce this suggestion. The address itself is never retained.
    let reviewedAddress: String?
}

struct LocalSuggestionDepartureEvidence: Equatable {
    let target: LocalSuggestionTargetIdentity?
    let attention: ActivityAttention
    let reviewState: LocalSuggestionReviewState
    let departure: LocalSuggestionTime
    let packingItems: [LocalSuggestionPackingItem]
    /// A reviewed structural revision value, hashed before persistence.
    let reviewedRevision: String
}

enum LocalSuggestionEvidence: Equatable {
    case lodging(LocalSuggestionLodgingEvidence)
    case departure(LocalSuggestionDepartureEvidence)
}

enum LocalSuggestionReason: String, Codable, Equatable, Hashable {
    case reviewedLodgingNeedsAddress
    case reviewedDepartureNeedsPacking

    var visibleText: String {
        switch self {
        case .reviewedLodgingNeedsAddress:
            "Add the stay address before you go."
        case .reviewedDepartureNeedsPacking:
            "Finish the local packing items before departure."
        }
    }
}

enum LocalSuggestionVisibleEffect: String, Codable, Equatable, Hashable {
    /// A future Today surface may render this in its own Suggestions list.
    /// This foundation does not render, notify, or navigate.
    case showInTodaySuggestions
}

enum LocalSuggestionReviewDestination: Codable, Equatable, Hashable {
    case reviewedDetails(LocalSuggestionTargetIdentity)
}

struct LocalSuggestion: Equatable, Identifiable {
    let id: String
    let kind: LocalSuggestionKind
    let target: LocalSuggestionTargetIdentity
    /// Digest of only the exact reviewed structured evidence that produced this
    /// suggestion. No raw intake text or packing text is included in storage.
    let evidenceDigest: String
    let reason: LocalSuggestionReason
    let visibleEffect: LocalSuggestionVisibleEffect
    let expiresAt: Date
    let reviewDestination: LocalSuggestionReviewDestination
}

protocol LocalSuggestionClock {
    var now: Date { get }
}

struct SystemLocalSuggestionClock: LocalSuggestionClock {
    var now: Date { .now }
}

protocol LocalSuggestionHashing {
    func digest(components: [String]) -> String
}

struct SHA256LocalSuggestionHasher: LocalSuggestionHashing {
    func digest(components: [String]) -> String {
        let data = Data(components.joined(separator: "\u{1F}").utf8)
        return "v1:" + SHA256.hash(data: data).map { byte in
            let value = String(byte, radix: 16)
            return value.count == 1 ? "0\(value)" : value
        }.joined()
    }
}

protocol LocalSuggestionIdentityProviding {
    func suggestionID(
        kind: LocalSuggestionKind,
        target: LocalSuggestionTargetIdentity,
        evidenceDigest: String
    ) -> String
}

struct DeterministicLocalSuggestionIdentityProvider: LocalSuggestionIdentityProviding {
    func suggestionID(
        kind: LocalSuggestionKind,
        target: LocalSuggestionTargetIdentity,
        evidenceDigest: String
    ) -> String {
        "\(kind.rawValue):\(target.token.uuidString.lowercased()):\(evidenceDigest)"
    }
}

/// Typed, deterministic eligibility only. It has no UI, notification,
/// background, provider, network, model, Calendar, or persistence side effect.
struct LocalSuggestionEngine {
    let clock: any LocalSuggestionClock
    let hasher: any LocalSuggestionHashing
    let identityProvider: any LocalSuggestionIdentityProviding
    let departureLeadTime: TimeInterval

    init(
        clock: any LocalSuggestionClock = SystemLocalSuggestionClock(),
        hasher: any LocalSuggestionHashing = SHA256LocalSuggestionHasher(),
        identityProvider: any LocalSuggestionIdentityProviding = DeterministicLocalSuggestionIdentityProvider(),
        departureLeadTime: TimeInterval = 24 * 60 * 60
    ) {
        self.clock = clock
        self.hasher = hasher
        self.identityProvider = identityProvider
        self.departureLeadTime = departureLeadTime
    }

    func suggestions(
        from evidence: [LocalSuggestionEvidence],
        preferences: LocalSuggestionPreferenceState
    ) -> [LocalSuggestion] {
        evidence.compactMap { suggestion(from: $0, preferences: preferences) }
    }

    func suggestion(
        from evidence: LocalSuggestionEvidence,
        preferences: LocalSuggestionPreferenceState
    ) -> LocalSuggestion? {
        switch evidence {
        case .lodging(let lodging):
            suggestion(for: lodging, preferences: preferences)
        case .departure(let departure):
            suggestion(for: departure, preferences: preferences)
        }
    }

    private func suggestion(
        for lodging: LocalSuggestionLodgingEvidence,
        preferences: LocalSuggestionPreferenceState
    ) -> LocalSuggestion? {
        let kind = LocalSuggestionKind.lodgingAddress
        guard preferences.isEnabled(kind), lodging.attention == .priority, lodging.reviewState == .reviewed,
              let target = lodging.target,
              case .exact(let stayStart) = lodging.stayStart,
              stayStart > clock.now,
              isMissing(lodging.reviewedAddress) else {
            return nil
        }

        let digest = hasher.digest(components: [
            kind.rawValue,
            target.token.uuidString.lowercased(),
            timeFingerprint(stayStart),
            "address:missing",
        ])
        return makeSuggestion(
            kind: kind,
            target: target,
            digest: digest,
            reason: .reviewedLodgingNeedsAddress,
            expiresAt: stayStart,
            preferences: preferences
        )
    }

    private func suggestion(
        for departure: LocalSuggestionDepartureEvidence,
        preferences: LocalSuggestionPreferenceState
    ) -> LocalSuggestion? {
        let kind = LocalSuggestionKind.departurePacking
        guard preferences.isEnabled(kind), departure.attention == .priority, departure.reviewState == .reviewed,
              let target = departure.target,
              case .exact(let departureTime) = departure.departure,
              departureTime > clock.now,
              departureTime.timeIntervalSince(clock.now) <= departureLeadTime else {
            return nil
        }

        let incompleteLocalItems = departure.packingItems
            .filter { $0.ownership == .local && !$0.isComplete }
            .sorted { $0.identity.token.uuidString < $1.identity.token.uuidString }
        guard !incompleteLocalItems.isEmpty else { return nil }

        let digest = hasher.digest(components: [
            kind.rawValue,
            target.token.uuidString.lowercased(),
            timeFingerprint(departureTime),
            departure.reviewedRevision,
        ] + incompleteLocalItems.map { "\($0.identity.token.uuidString.lowercased()):incomplete" })
        return makeSuggestion(
            kind: kind,
            target: target,
            digest: digest,
            reason: .reviewedDepartureNeedsPacking,
            expiresAt: departureTime,
            preferences: preferences
        )
    }

    private func makeSuggestion(
        kind: LocalSuggestionKind,
        target: LocalSuggestionTargetIdentity,
        digest: String,
        reason: LocalSuggestionReason,
        expiresAt: Date,
        preferences: LocalSuggestionPreferenceState
    ) -> LocalSuggestion? {
        let suggestion = LocalSuggestion(
            id: identityProvider.suggestionID(kind: kind, target: target, evidenceDigest: digest),
            kind: kind,
            target: target,
            evidenceDigest: digest,
            reason: reason,
            visibleEffect: .showInTodaySuggestions,
            expiresAt: expiresAt,
            reviewDestination: .reviewedDetails(target)
        )
        return preferences.isDismissed(suggestion, at: clock.now) ? nil : suggestion
    }

    private func isMissing(_ value: String?) -> Bool {
        value?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true
    }

    private func timeFingerprint(_ date: Date) -> String {
        String(Int64(date.timeIntervalSince1970.rounded(.towardZero)))
    }
}
