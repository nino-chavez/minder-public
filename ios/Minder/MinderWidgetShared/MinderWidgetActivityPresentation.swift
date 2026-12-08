import Foundation

struct MinderWidgetActivityPresentation: Equatable, Sendable {
    let roleLabel: String
    let roleIcon: String
    let timingText: String
    let accessibilitySummary: String

    init(
        role: MinderWidgetActivityRole,
        activity: MinderWidgetActivitySnapshot,
        refreshedAt: Date
    ) {
        roleLabel = role == .rightNow ? "Right Now" : "Up Next"
        roleIcon = role == .rightNow ? "play.circle.fill" : "clock.fill"
        timingText = if role == .rightNow {
            "Until \(activity.end.formatted(date: .omitted, time: .shortened))"
        } else {
            "Starts \(activity.start.formatted(date: .omitted, time: .shortened))"
        }
        accessibilitySummary = "\(roleLabel), \(activity.title). \(timingText). Updated \(refreshedAt.formatted(date: .omitted, time: .shortened)). Tap to open this activity in Minder."
    }
}
