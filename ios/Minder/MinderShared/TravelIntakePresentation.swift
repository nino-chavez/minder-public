import Foundation

/// Presentation and persistence rules for a reviewed travel proposal. These
/// rules keep the share extension and host editor consistent without storing a
/// new travel record or retaining source content beyond Minder's existing
/// activity fields.
enum TravelIntakePresentation {
    nonisolated static let sourceActionURLPrefix = "Minder source action URL: "
    nonisolated static let sharedSourceURLPrefix = "Shared source URL: "

    nonisolated static func proposal(for draft: SharePendingDraft) -> TravelIntakeProposal? {
        TravelIntakeParser.parse(draft)
    }

    nonisolated static func proposedTitle(for proposal: TravelIntakeProposal?) -> String? {
        guard let proposal else { return nil }
        switch proposal.segment {
        case .flight(let flight):
            return "\(flight.flightNumber) · \(flight.originAirportCode) → \(flight.destinationAirportCode)"
        case .lodging(let lodging):
            return lodging.propertyName
        }
    }

    nonisolated static func detailLines(for proposal: TravelIntakeProposal) -> [String] {
        switch proposal.segment {
        case .flight(let flight):
            return compactLines([
                providerLine(flight.provider, fallback: flight.airlineName),
                "Flight: \(flight.flightNumber)",
                "Route: \(flight.originAirportCode) → \(flight.destinationAirportCode)",
                scheduleLine(departure: flight.scheduledDepartureText, arrival: flight.scheduledArrivalText),
                labeled("Duration", flight.durationText),
                labeled("Confirmation", flight.confirmationCode),
                labeled("Seat", flight.seat),
                labeled("Terminal", flight.terminal),
                labeled("Gate", flight.gate),
                labeled("Baggage", flight.baggage)
            ])
        case .lodging(let lodging):
            return compactLines([
                providerLine(lodging.provider, fallback: nil),
                "Property: \(lodging.propertyName)",
                stayLine(arrival: lodging.arrivalText, departure: lodging.departureText),
                labeled("Check-in", lodging.checkInText),
                labeled("Check-out", lodging.checkOutText),
                labeled("Address", lodging.address),
                labeled("Phone", lodging.phone),
                labeled("Confirmation", lodging.confirmationCode),
                labeled("Room", lodging.room),
                labeled("Guests", lodging.guestCount)
            ])
        }
    }

    nonisolated static func notes(from proposal: TravelIntakeProposal, appendingTo notes: [String]) -> [String] {
        var result = notes
        for line in detailLines(for: proposal) where !containsEquivalent(line, in: result) {
            result.append(line)
        }
        if let action = sourceAction(for: proposal), !containsEquivalent(action.persistenceLine, in: result) {
            result.append(action.persistenceLine)
        }
        return result
    }

    nonisolated static func sourceAction(for proposal: TravelIntakeProposal) -> SavedTravelSourceAction? {
        switch proposal.source.action {
        case .exactSharedURL(let url):
            return SavedTravelSourceAction(url: url, label: "Open source", persistenceLine: "\(sharedSourceURLPrefix)\(url.absoluteString)")
        case .providerEntry(let capability):
            guard let action = genericProviderAction(for: capability.entryURL) else { return nil }
            return action
        case .none:
            return nil
        }
    }

    nonisolated static func savedSourceAction(in notes: [String]) -> SavedTravelSourceAction? {
        for note in notes {
            if let value = value(after: sharedSourceURLPrefix, in: note), let url = validHTTPSURL(value) {
                return .init(url: url, label: "Open source", persistenceLine: "\(sharedSourceURLPrefix)\(url.absoluteString)")
            }
        }
        for note in notes {
            if let value = value(after: sourceActionURLPrefix, in: note), let url = validHTTPSURL(value), let action = genericProviderAction(for: url) {
                return action
            }
        }
        return nil
    }

    nonisolated static func uncertaintyDescription(_ uncertainty: TravelIntakeUncertainty) -> String {
        switch uncertainty {
        case .missingFlightRoute: "Flight route needs review"
        case .missingFlightSchedule: "Flight schedule needs review"
        case .missingLodgingStay: "Stay dates need review"
        case .ambiguousSchedule: "Schedule needs review"
        case .conflictingCandidates: "Travel details conflict"
        case .unrecognizedProvider: "Provider was not recognized"
        case .sourceLinkUnavailable: "No safe source link is available"
        }
    }

    private nonisolated static func genericProviderAction(for url: URL) -> SavedTravelSourceAction? {
        guard let url = validHTTPSURL(url.absoluteString) else { return nil }
        if url == TravelIntakeParser.capability(for: .american)?.entryURL {
            return .init(url: url, label: "Open American", persistenceLine: "\(sourceActionURLPrefix)\(url.absoluteString)")
        }
        if url == TravelIntakeParser.capability(for: .united)?.entryURL {
            return .init(url: url, label: "Open United", persistenceLine: "\(sourceActionURLPrefix)\(url.absoluteString)")
        }
        return nil
    }

    private nonisolated static func validHTTPSURL(_ string: String) -> URL? {
        guard let url = URL(string: string.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "https",
              url.host != nil else { return nil }
        return url
    }

    private nonisolated static func value(after prefix: String, in note: String) -> String? {
        guard note.hasPrefix(prefix) else { return nil }
        return String(note.dropFirst(prefix.count))
    }

    private nonisolated static func containsEquivalent(_ line: String, in notes: [String]) -> Bool {
        let normalized = line.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return notes.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized }
    }

    private nonisolated static func providerLine(_ provider: TravelProvider?, fallback: String?) -> String? {
        if let provider { return "Provider: \(provider.displayName)" }
        return fallback.map { "Provider: \($0)" }
    }

    private nonisolated static func scheduleLine(departure: String?, arrival: String?) -> String? {
        switch (departure, arrival) {
        case let (.some(departure), .some(arrival)): "Schedule: \(departure) – \(arrival)"
        case let (.some(departure), .none): "Departure: \(departure)"
        case let (.none, .some(arrival)): "Arrival: \(arrival)"
        case (.none, .none): nil
        }
    }

    private nonisolated static func stayLine(arrival: String?, departure: String?) -> String? {
        switch (arrival, departure) {
        case let (.some(arrival), .some(departure)): "Stay: \(arrival) – \(departure)"
        case let (.some(arrival), .none): "Arrival: \(arrival)"
        case let (.none, .some(departure)): "Departure: \(departure)"
        case (.none, .none): nil
        }
    }

    private nonisolated static func labeled(_ label: String, _ value: String?) -> String? {
        value.map { "\(label): \($0)" }
    }

    private nonisolated static func compactLines(_ lines: [String?]) -> [String] {
        lines.compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
}

private extension TravelProvider {
    nonisolated var displayName: String {
        switch self {
        case .american: "American"
        case .united: "United"
        case .navan: "Navan"
        case .marriott: "Marriott"
        case .hilton: "Hilton"
        case .gmail: "Gmail"
        }
    }
}
