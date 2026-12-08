import Foundation

enum MinderWidgetContent: Equatable, Sendable {
    case activity(role: MinderWidgetActivityRole, activity: MinderWidgetActivitySnapshot, refreshedAt: Date)
    case empty(refreshedAt: Date)
    case stale(refreshedAt: Date)
    case unavailable

    var deepLink: URL? {
        if case .activity(_, let activity, _) = self {
            return MinderWidgetDeepLink(source: activity.source, activityID: activity.id).url
        }
        return MinderWidgetDeepLink.todayURL
    }
}
