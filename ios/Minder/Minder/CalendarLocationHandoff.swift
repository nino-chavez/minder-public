import Foundation

/// A read-only source-fact handoff from Activity details: Join a meeting or
/// open Apple Maps for directions. It never geocodes, never invents a conference
/// URL, and never writes Calendar.
nonisolated enum CalendarLocationHandoff: Equatable, Sendable {
    case join(URL)
    case directions(URL)

    var url: URL {
        switch self {
        case .join(let url), .directions(let url):
            url
        }
    }

    var accessibilityHint: String {
        switch self {
        case .join:
            "Opens the meeting in its app"
        case .directions:
            "Opens Apple Maps for directions"
        }
    }
}

nonisolated enum CalendarLocationHandoffResolver {
    static func locationHandoff(
        locationName: String?,
        exactDestination: ExactDestination?
    ) -> CalendarLocationHandoff? {
        if locationIsSolelyURL(locationName), let url = firstOpenableURL(in: locationName) {
            return isMapsURL(url) ? .directions(url) : .join(url)
        }
        if hasRejectedScheme(locationName) {
            return nil
        }
        // Without a reviewed map place, only a recognized street address becomes
        // Directions. A room name ("Austin-8-Armadillo (824)") or a bare venue
        // name is not a place Maps can be trusted to resolve: on device it sent
        // a conference room to "8 Armadillo Rd". Choose map place covers those.
        let query = exactDestination == nil
            ? recognizedAddress(in: locationQuery(from: locationName))
            : locationQuery(from: locationName)
        guard let mapsURL = mapsDirectionsURL(
            query: query,
            destination: exactDestination
        ) else { return nil }
        return .directions(mapsURL)
    }

    static func joinHandoff(
        sourceURL: URL?,
        locationName: String?,
        conferenceURL: URL? = nil
    ) -> CalendarLocationHandoff? {
        let locationURL = firstOpenableURL(in: locationName)
        if let source = openableURL(sourceURL), !isMapsURL(source) {
            if locationIsSolelyURL(locationName), source == locationURL {
                return nil
            }
            return .join(source)
        }
        if locationIsSolelyURL(locationName) {
            return nil
        }
        if let locationURL, !isMapsURL(locationURL) {
            return .join(locationURL)
        }
        if let conference = conferenceURL, isConferencingHost(conference) {
            return .join(conference)
        }
        return nil
    }

    /// Hosts whose links are meetings, not arbitrary pages. Only these are
    /// taken from event notes (Nino, 2026-09-22): a Meet or Zoom link in the
    /// notes becomes Join; any other link in the notes is ignored.
    private static let conferencingHosts = [
        "meet.google.com", "zoom.us", "teams.microsoft.com", "teams.live.com", "webex.com",
    ]

    static func isConferencingHost(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else { return false }
        return conferencingHosts.contains { host == $0 || host.hasSuffix("." + $0) }
    }

    /// The first known-conferencing link in an event's notes, or nil.
    static func conferenceURL(inNotes notes: String?) -> URL? {
        guard let text = whitespaceTrimmed(notes),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return detector.matches(in: text, options: [], range: range)
            .compactMap(\.url)
            .first(where: isConferencingHost)
    }

    static func displayName(for url: URL) -> String {
        let host = (url.host ?? "")
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let stripped = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        if stripped.contains("zoom") { return "Zoom" }
        if stripped.contains("meet.google") { return "Google Meet" }
        if stripped.contains("teams.microsoft") || stripped.contains("teams.live") {
            return "Microsoft Teams"
        }
        if stripped.contains("webex") { return "Webex" }
        if !stripped.isEmpty { return stripped }
        return "Meeting link"
    }

    static func mapsDirectionsURL(query: String?, destination: ExactDestination?) -> URL? {
        let target: String
        if let destination {
            target = "\(destination.latitude),\(destination.longitude)"
        } else if let query {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            target = trimmed
        } else {
            return nil
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "maps.apple.com"
        components.path = "/"
        components.queryItems = [URLQueryItem(name: "daddr", value: target)]
        return components.url
    }

    static func openableURL(_ url: URL?) -> URL? {
        guard let url, let scheme = url.scheme?.lowercased() else { return nil }
        switch scheme {
        case "http", "https", "zoommtg", "msteams", "facetime", "facetime-audio", "webex":
            return url
        default:
            return nil
        }
    }

    static func firstOpenableURL(in text: String?) -> URL? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let direct = openableURL(URL(string: trimmed)) {
            return direct
        }
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else {
            return nil
        }
        let range = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let match = detector.firstMatch(in: trimmed, options: [], range: range)
        guard let match, let url = match.url else { return nil }
        return openableURL(url)
    }

    static func locationIsSolelyURL(_ locationName: String?) -> Bool {
        guard let text = whitespaceTrimmed(locationName) else { return false }
        guard let url = firstOpenableURL(in: text) else { return false }
        return placeRemainder(afterRemoving: url, from: text) == nil
    }

    private static func locationQuery(from locationName: String?) -> String? {
        guard let text = whitespaceTrimmed(locationName) else { return nil }
        guard let url = firstOpenableURL(in: text) else { return text }
        return placeRemainder(afterRemoving: url, from: text) ?? text
    }

    /// The first span `NSDataDetector` recognizes as a postal address, the same
    /// test Apple Calendar uses before it makes a location tappable.
    static func recognizedAddress(in text: String?) -> String? {
        guard let text = whitespaceTrimmed(text),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.address.rawValue)
        else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = detector.firstMatch(in: text, options: [], range: range),
              let span = Range(match.range, in: text)
        else { return nil }
        return whitespaceTrimmed(String(text[span]))
    }

    private static func hasRejectedScheme(_ locationName: String?) -> Bool {
        guard let text = whitespaceTrimmed(locationName),
              let url = URL(string: text),
              let scheme = url.scheme,
              !scheme.isEmpty
        else { return false }
        return openableURL(url) == nil
    }

    private static func placeRemainder(afterRemoving url: URL, from text: String) -> String? {
        let remainder = strip(url, from: text).trimmingCharacters(in: .whitespacesAndNewlines)
        let emptied = remainder.trimmingCharacters(
            in: CharacterSet.punctuationCharacters.union(.whitespacesAndNewlines)
        )
        return emptied.isEmpty ? nil : remainder
    }

    private static func whitespaceTrimmed(_ value: String?) -> String? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func isMapsURL(_ url: URL) -> Bool {
        let host = (url.host ?? "").lowercased()
        return host == "maps.apple.com" || host == "maps.google.com" || host.hasSuffix(".maps.apple.com")
    }

    private static func strip(_ url: URL, from text: String) -> String {
        var remainder = text
        for candidate in [url.absoluteString, url.absoluteString.removingPercentEncoding].compactMap({ $0 }) {
            remainder = remainder.replacingOccurrences(of: candidate, with: " ", options: .caseInsensitive)
        }
        return remainder
    }

}
