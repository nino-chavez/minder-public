import Foundation

struct MinderWidgetDeepLink: Equatable, Sendable {
    static let scheme = "minder"
    static let todayURL = URL(string: "minder://today")

    let source: MinderWidgetActivitySource
    let activityID: String

    var url: URL? {
        var components = URLComponents()
        components.scheme = Self.scheme
        components.host = "activity"
        components.queryItems = [
            URLQueryItem(name: "source", value: source.rawValue),
            URLQueryItem(name: "id", value: activityID),
        ]
        return components.url
    }

    init(source: MinderWidgetActivitySource, activityID: String) {
        self.source = source
        self.activityID = activityID
    }

    init?(url: URL) {
        guard
            url.scheme == Self.scheme,
            url.host == "activity",
            let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
            let sourceValue = components.queryItems?.first(where: { $0.name == "source" })?.value,
            let source = MinderWidgetActivitySource(rawValue: sourceValue),
            let activityID = components.queryItems?.first(where: { $0.name == "id" })?.value,
            !activityID.isEmpty
        else { return nil }

        self.source = source
        self.activityID = activityID
    }
}
