import Foundation

/// A local, review-only travel proposal derived from an existing bounded Share
/// envelope. It intentionally does not retain source bytes, fetch a URL, or
/// create an activity.
nonisolated struct TravelIntakeProposal: Codable, Equatable, Sendable {
    let segment: TravelSegmentProposal
    let source: TravelSourceReference
    let uncertainties: [TravelIntakeUncertainty]
}

nonisolated enum TravelSegmentProposal: Codable, Equatable, Sendable {
    case flight(FlightProposal)
    case lodging(LodgingProposal)

    private enum CodingKeys: String, CodingKey { case kind, flight, lodging }
    private enum Kind: String, Codable { case flight, lodging }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .flight: self = .flight(try container.decode(FlightProposal.self, forKey: .flight))
        case .lodging: self = .lodging(try container.decode(LodgingProposal.self, forKey: .lodging))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .flight(let flight):
            try container.encode(Kind.flight, forKey: .kind)
            try container.encode(flight, forKey: .flight)
        case .lodging(let lodging):
            try container.encode(Kind.lodging, forKey: .kind)
            try container.encode(lodging, forKey: .lodging)
        }
    }
}

nonisolated struct FlightProposal: Codable, Equatable, Sendable {
    let provider: TravelProvider?
    let airlineName: String?
    let flightNumber: String
    let originAirportCode: String
    let destinationAirportCode: String
    /// Display facts only. No timezone is inferred from a confirmation's prose.
    let scheduledDepartureText: String?
    let scheduledArrivalText: String?
    let durationText: String?
    let confirmationCode: String?
    let seat: String?
    let terminal: String?
    let gate: String?
    let baggage: String?
}

nonisolated struct LodgingProposal: Codable, Equatable, Sendable {
    let provider: TravelProvider?
    let propertyName: String
    let arrivalText: String?
    let departureText: String?
    let checkInText: String?
    let checkOutText: String?
    let address: String?
    let phone: String?
    let confirmationCode: String?
    let room: String?
    let guestCount: String?
}

nonisolated struct TravelSourceReference: Codable, Equatable, Sendable {
    let provider: TravelProvider?
    /// Present only when the existing Share envelope supplied a safe HTTPS URL.
    let sharedURL: URL?
    let action: TravelSourceAction
    /// The honest non-link state selected by the catalog when no action can run.
    let fallback: TravelCapabilityFallback?
}

nonisolated enum TravelSourceAction: Codable, Equatable, Sendable {
    case exactSharedURL(URL)
    case providerEntry(ProviderEntryCapability)
    case none

    private enum CodingKeys: String, CodingKey { case kind, url, capability }
    private enum Kind: String, Codable { case exactSharedURL, providerEntry, none }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .exactSharedURL: self = .exactSharedURL(try container.decode(URL.self, forKey: .url))
        case .providerEntry: self = .providerEntry(try container.decode(ProviderEntryCapability.self, forKey: .capability))
        case .none: self = .none
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .exactSharedURL(let url):
            try container.encode(Kind.exactSharedURL, forKey: .kind)
            try container.encode(url, forKey: .url)
        case .providerEntry(let capability):
            try container.encode(Kind.providerEntry, forKey: .kind)
            try container.encode(capability, forKey: .capability)
        case .none:
            try container.encode(Kind.none, forKey: .kind)
        }
    }
}

/// A current, physically validated generic provider entry selected from the
/// version-controlled catalog. It is never a reservation-derived URL.
nonisolated struct ProviderEntryCapability: Codable, Equatable, Sendable {
    let provider: TravelProvider
    let entryURL: URL
    let opensInBrowserWhenAppUnavailable: Bool
}

nonisolated enum TravelProvider: String, Codable, Equatable, Hashable, Sendable {
    case american
    case united
    case navan
    case marriott
    case hilton
    case gmail
}

nonisolated enum TravelIntakeUncertainty: String, Codable, Equatable, Sendable {
    case missingFlightRoute
    case missingFlightSchedule
    case missingLodgingStay
    case ambiguousSchedule
    case conflictingCandidates
    case unrecognizedProvider
    case sourceLinkUnavailable
}

enum TravelIntakeParser {
    nonisolated static func parse(_ draft: SharePendingDraft) -> TravelIntakeProposal? {
        parse(
            text: draft.rawSelection,
            explicitSourceURL: draft.sourceURL,
            inputRepresentation: draft.sourceURL.map(isHTTPSURL) == true ? .sharedHTTPSURL : .share
        )
    }

    /// This overload exists for deterministic tests and callers that have already
    /// applied the Share envelope boundary. It never stores `text` in its output.
    nonisolated static func parse(
        text: String,
        explicitSourceURL: URL?,
        inputRepresentation: TravelInputRepresentation = .manualPaste,
        catalog: TravelProviderCapabilityCatalog = .production,
        now: Date = .now
    ) -> TravelIntakeProposal? {
        let provider = detectedProvider(in: text)
        let source = sourceReference(
            provider: provider,
            explicitSourceURL: explicitSourceURL,
            inputRepresentation: inputRepresentation,
            catalog: catalog,
            now: now
        )

        if let flight = flight(in: text, provider: provider, hasExplicitSourceURL: explicitSourceURL.map(isHTTPSURL) == true) {
            return .init(segment: .flight(flight.value), source: source, uncertainties: flight.uncertainties)
        }
        if let lodging = lodging(in: text, provider: provider, hasExplicitSourceURL: explicitSourceURL.map(isHTTPSURL) == true) {
            return .init(segment: .lodging(lodging.value), source: source, uncertainties: lodging.uncertainties)
        }
        return nil
    }

    nonisolated static func sourceReference(
        provider: TravelProvider?,
        explicitSourceURL: URL?,
        inputRepresentation: TravelInputRepresentation = .manualPaste,
        catalog: TravelProviderCapabilityCatalog = .production,
        now: Date = .now
    ) -> TravelSourceReference {
        if let explicitSourceURL, isHTTPSURL(explicitSourceURL) {
            return .init(provider: provider, sharedURL: explicitSourceURL, action: .exactSharedURL(explicitSourceURL), fallback: nil)
        }
        if let provider,
           let capability = catalog.validatedFixedEntry(for: provider, input: inputRepresentation, now: now),
           case .fixedGenericEntry(let entryURL) = capability.action {
            return .init(
                provider: provider,
                sharedURL: nil,
                action: .providerEntry(.init(provider: provider, entryURL: entryURL, opensInBrowserWhenAppUnavailable: true)),
                fallback: capability.fallback
            )
        }
        return .init(provider: provider, sharedURL: nil, action: .none, fallback: catalog.fallback(for: provider))
    }

    nonisolated static func capability(
        for provider: TravelProvider,
        inputRepresentation: TravelInputRepresentation = .manualPaste,
        catalog: TravelProviderCapabilityCatalog = .production,
        now: Date = .now
    ) -> ProviderEntryCapability? {
        guard let capability = catalog.validatedFixedEntry(for: provider, input: inputRepresentation, now: now),
              case .fixedGenericEntry(let entryURL) = capability.action else { return nil }
        return .init(provider: provider, entryURL: entryURL, opensInBrowserWhenAppUnavailable: true)
    }

    private nonisolated struct Result<Value: Sendable>: Sendable {
        let value: Value
        let uncertainties: [TravelIntakeUncertainty]
    }

    private nonisolated static func flight(in text: String, provider: TravelProvider?, hasExplicitSourceURL: Bool) -> Result<FlightProposal>? {
        let flightNumbers = allMatches("\\b(?:AA|UA)\\s?\\d{1,4}\\b", in: text)
        guard flightNumbers.count == 1,
              let flightNumber = flightNumbers.first?.uppercased(),
              let route = firstCapture("\\b([A-Z]{3})\\s*(?:→|->|to)\\s*([A-Z]{3})\\b", in: text),
              route.count == 2 else { return nil }

        let schedule = scheduleRange(in: text)
        var uncertainties: [TravelIntakeUncertainty] = []
        if schedule.departure == nil || schedule.arrival == nil { uncertainties.append(.missingFlightSchedule) }
        if provider == nil { uncertainties.append(.unrecognizedProvider) }
        if !hasExplicitSourceURL { uncertainties.append(.sourceLinkUnavailable) }

        return .init(
            value: .init(
                provider: provider,
                airlineName: airlineName(for: provider, flightNumber: flightNumber),
                flightNumber: flightNumber,
                originAirportCode: route[0],
                destinationAirportCode: route[1],
                scheduledDepartureText: schedule.departure,
                scheduledArrivalText: schedule.arrival,
                durationText: firstMatch("\\b\\d+\\s*h(?:\\s*\\d+\\s*m)?\\b", in: text),
                confirmationCode: labeledValue(["confirmation", "record locator", "confirmation code"], in: text),
                seat: labeledValue(["seat"], in: text),
                terminal: labeledValue(["terminal"], in: text),
                gate: labeledValue(["gate"], in: text),
                baggage: labeledValue(["baggage", "bags"], in: text)
            ),
            uncertainties: uncertainties
        )
    }

    private nonisolated static func lodging(in text: String, provider: TravelProvider?, hasExplicitSourceURL: Bool) -> Result<LodgingProposal>? {
        guard containsAny(["check-in", "check in", "check-out", "check out", "hotel", "stay"], in: text),
              let propertyName = labeledValue(["property", "hotel", "hotel name"], in: text) ?? propertyNameNearStay(in: text) else { return nil }

        let stay = stayRange(in: text)
        var uncertainties: [TravelIntakeUncertainty] = []
        if stay.arrival == nil || stay.departure == nil { uncertainties.append(.missingLodgingStay) }
        if provider == nil { uncertainties.append(.unrecognizedProvider) }
        if !hasExplicitSourceURL { uncertainties.append(.sourceLinkUnavailable) }

        return .init(
            value: .init(
                provider: provider,
                propertyName: propertyName,
                arrivalText: stay.arrival,
                departureText: stay.departure,
                checkInText: labeledValue(["check-in", "check in"], in: text),
                checkOutText: labeledValue(["check-out", "check out"], in: text),
                address: labeledValue(["address"], in: text),
                phone: labeledValue(["phone", "telephone"], in: text),
                confirmationCode: labeledValue(["confirmation", "confirmation number", "confirmation code"], in: text),
                room: labeledValue(["room"], in: text),
                guestCount: labeledValue(["guests", "guest count"], in: text)
            ),
            uncertainties: uncertainties
        )
    }

    private nonisolated static func detectedProvider(in text: String) -> TravelProvider? {
        let matches: [(String, TravelProvider)] = [
            ("american airlines", .american), ("\\bAA\\s?\\d{1,4}\\b", .american),
            ("united", .united), ("\\bUA\\s?\\d{1,4}\\b", .united),
            ("navan", .navan), ("marriott", .marriott), ("hilton", .hilton), ("gmail", .gmail)
        ]
        let found = matches.compactMap { pattern, provider in firstMatch(pattern, in: text).map { _ in provider } }
        return Set(found).count == 1 ? found.first : nil
    }

    private nonisolated static func airlineName(for provider: TravelProvider?, flightNumber: String) -> String? {
        if flightNumber.hasPrefix("AA") || provider == .american { return "American Airlines" }
        if flightNumber.hasPrefix("UA") || provider == .united { return "United" }
        return nil
    }

    private nonisolated static func scheduleRange(in text: String) -> (departure: String?, arrival: String?) {
        guard let values = firstCapture("((?:[A-Za-z]{3},?\\s+)?[A-Za-z]{3,9}\\s+\\d{1,2},?\\s*(?:\\d{4})?\\s*(?:at\\s*)?\\d{1,2}:\\d{2}\\s*(?:AM|PM|am|pm)?)\\s*(?:-|–|to)\\s*((?:[A-Za-z]{3},?\\s+)?[A-Za-z]{3,9}\\s+\\d{1,2},?\\s*(?:\\d{4})?\\s*(?:at\\s*)?\\d{1,2}:\\d{2}\\s*(?:AM|PM|am|pm)?)", in: text), values.count == 2 else {
            return (labeledValue(["departure"], in: text), labeledValue(["arrival"], in: text))
        }
        return (values[0], values[1])
    }

    private nonisolated static func stayRange(in text: String) -> (arrival: String?, departure: String?) {
        guard let values = firstCapture("((?:[A-Za-z]{3},?\\s+)?[A-Za-z]{3,9}\\s+\\d{1,2}(?:,?\\s*\\d{4})?)\\s*(?:-|–|to)\\s*((?:[A-Za-z]{3},?\\s+)?[A-Za-z]{3,9}\\s+\\d{1,2}(?:,?\\s*\\d{4})?)", in: text), values.count == 2 else {
            return (labeledValue(["arrival", "check-in", "check in"], in: text), labeledValue(["departure", "check-out", "check out"], in: text))
        }
        return (values[0], values[1])
    }

    private nonisolated static func propertyNameNearStay(in text: String) -> String? {
        let lines = text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard let index = lines.firstIndex(where: { containsAny(["check-in", "check in", "stay"], in: $0) }), index > 0 else { return nil }
        let candidate = lines[index - 1]
        let isGenericLabel = ["hotel", "stay", "lodging"].contains(candidate.lowercased())
        return candidate.count >= 3 && !candidate.contains(":") && !isGenericLabel ? candidate : nil
    }

    private nonisolated static func labeledValue(_ labels: [String], in text: String) -> String? {
        for label in labels {
            if let value = firstCapture("(?:^|\\n)[ \\t]*" + NSRegularExpression.escapedPattern(for: label) + "[ \\t]*:?[ \\t]*([^\\n]+)", in: text)?.first {
                let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleaned.isEmpty { return cleaned }
            }
        }
        return nil
    }

    private nonisolated static func containsAny(_ values: [String], in text: String) -> Bool {
        values.contains { text.range(of: $0, options: .caseInsensitive) != nil }
    }

    private nonisolated static func isHTTPSURL(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host != nil
    }

    private nonisolated static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let range = text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) else { return nil }
        return String(text[range])
    }

    private nonisolated static func allMatches(_ pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }
    }

    private nonisolated static func firstCapture(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              match.numberOfRanges > 1 else { return nil }
        return (1..<match.numberOfRanges).compactMap { range in
            Range(match.range(at: range), in: text).map { String(text[$0]) }
        }
    }
}
