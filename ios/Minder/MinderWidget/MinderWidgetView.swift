import SwiftUI
import WidgetKit

struct MinderWidgetView: View {
    let entry: MinderWidgetEntry

    var body: some View {
        Group {
            switch entry.content {
            case .activity(let role, let activity, let refreshedAt):
                MinderWidgetActivityView(
                    role: role,
                    activity: activity,
                    refreshedAt: refreshedAt
                )

            case .empty(let refreshedAt):
                MinderWidgetStatusView(
                    title: "Nothing else today",
                    detail: "Your current Minder day has no upcoming timed activities.",
                    systemImage: "checkmark.circle",
                    tone: .gold,
                    refreshedAt: refreshedAt
                )

            case .stale(let refreshedAt):
                MinderWidgetStatusView(
                    title: "Refresh needed",
                    detail: "Open Minder before relying on this day.",
                    systemImage: "arrow.clockwise.circle",
                    tone: .rose,
                    refreshedAt: refreshedAt
                )

            case .unavailable:
                MinderWidgetStatusView(
                    title: "Open Minder to start",
                    detail: "Minder will prepare a private Home Screen snapshot.",
                    systemImage: "calendar.badge.clock",
                    tone: .violet,
                    refreshedAt: nil
                )
            }
        }
        .padding()
        .containerBackground(for: .widget) {
            MinderWidgetPalette.canvas
        }
        .widgetURL(entry.content.deepLink)
    }
}
