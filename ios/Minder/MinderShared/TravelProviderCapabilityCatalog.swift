import Foundation

/// The representation Minder actually received. The catalog does not infer a
/// different representation from travel facts.
nonisolated enum TravelInputRepresentation: String, Codable, CaseIterable, Equatable, Hashable, Sendable {
    case share
    case manualPaste
    case sharedHTTPSURL
}

/// A catalog action is deliberately limited to an exact shared URL, one fixed
/// generic HTTPS entry, or no external action.
nonisolated enum TravelProviderAction: Codable, Equatable, Sendable {
    case exactSharedURLOnly
    case fixedGenericEntry(URL)
    case none

    private enum CodingKeys: String, CodingKey { case kind, entryURL }
    private enum Kind: String, Codable { case exactSharedURLOnly, fixedGenericEntry, none }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .exactSharedURLOnly:
            self = .exactSharedURLOnly
        case .fixedGenericEntry:
            self = .fixedGenericEntry(try container.decode(URL.self, forKey: .entryURL))
        case .none:
            self = .none
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .exactSharedURLOnly:
            try container.encode(Kind.exactSharedURLOnly, forKey: .kind)
        case .fixedGenericEntry(let url):
            try container.encode(Kind.fixedGenericEntry, forKey: .kind)
            try container.encode(url, forKey: .entryURL)
        case .none:
            try container.encode(Kind.none, forKey: .kind)
        }
    }
}

nonisolated enum TravelCapabilityFallback: String, Codable, Equatable, Sendable {
    case copyProviderAndConfirmation
    case noExternalAction
}

nonisolated enum TravelCapabilityEvidenceState: String, Codable, Equatable, Sendable {
    case observed
    case implementedOnly
    case validated
    case expired
    case failed
    case unsupported
}

/// One version-controlled provider/app capability. A fixed generic action is
/// usable only when this record has current physical-validation evidence.
nonisolated struct TravelProviderCapability: Codable, Equatable, Sendable {
    let provider: TravelProvider
    let supportedInputs: Set<TravelInputRepresentation>
    let action: TravelProviderAction
    let fallback: TravelCapabilityFallback
    let owner: String?
    let evidenceState: TravelCapabilityEvidenceState
    let lastValidatedAt: Date?
    let reviewDueAt: Date?
}

/// The local catalog and deterministic resolver for safe generic actions. It
/// contains no network behavior, provider credentials, or URL construction.
nonisolated struct TravelProviderCapabilityCatalog: Equatable, Sendable {
    let entries: [TravelProviderCapability]

    static let production = TravelProviderCapabilityCatalog(entries: [
        .init(
            provider: .gmail,
            supportedInputs: [.share, .manualPaste, .sharedHTTPSURL],
            action: .exactSharedURLOnly,
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .observed,
            lastValidatedAt: nil,
            reviewDueAt: nil
        ),
        .init(
            provider: .navan,
            supportedInputs: [.share, .manualPaste, .sharedHTTPSURL],
            action: .exactSharedURLOnly,
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .observed,
            lastValidatedAt: nil,
            reviewDueAt: nil
        ),
        .init(
            provider: .united,
            supportedInputs: [.share, .manualPaste],
            action: .fixedGenericEntry(URL(string: "https://www.united.com/en/us/manageres/mytrips")!),
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .implementedOnly,
            lastValidatedAt: nil,
            reviewDueAt: nil
        ),
        .init(
            provider: .american,
            supportedInputs: [.share, .manualPaste],
            action: .fixedGenericEntry(URL(string: "https://www.aa.com/reservation/view/find-your-trip")!),
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .implementedOnly,
            lastValidatedAt: nil,
            reviewDueAt: nil
        ),
        .init(
            provider: .marriott,
            supportedInputs: [.share, .manualPaste, .sharedHTTPSURL],
            action: .none,
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .unsupported,
            lastValidatedAt: nil,
            reviewDueAt: nil
        ),
        .init(
            provider: .hilton,
            supportedInputs: [.share, .manualPaste, .sharedHTTPSURL],
            action: .none,
            fallback: .copyProviderAndConfirmation,
            owner: "Minder team",
            evidenceState: .unsupported,
            lastValidatedAt: nil,
            reviewDueAt: nil
        )
    ])

    func entry(for provider: TravelProvider) -> TravelProviderCapability? {
        entries.first { $0.provider == provider }
    }

    func fallback(for provider: TravelProvider?) -> TravelCapabilityFallback? {
        provider.flatMap { entry(for: $0)?.fallback }
    }

    func validatedFixedEntry(
        for provider: TravelProvider,
        input: TravelInputRepresentation,
        now: Date
    ) -> TravelProviderCapability? {
        guard let entry = entry(for: provider),
              entry.supportedInputs.contains(input),
              entry.evidenceState == .validated,
              let owner = entry.owner?.trimmingCharacters(in: .whitespacesAndNewlines),
              !owner.isEmpty,
              let lastValidatedAt = entry.lastValidatedAt,
              lastValidatedAt <= now,
              let reviewDueAt = entry.reviewDueAt,
              now <= reviewDueAt,
              case .fixedGenericEntry(let url) = entry.action,
              url.scheme?.lowercased() == "https",
              url.host != nil else {
            return nil
        }
        return entry
    }
}
