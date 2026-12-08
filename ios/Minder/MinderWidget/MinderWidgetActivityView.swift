import SwiftUI
import WidgetKit

struct MinderWidgetActivityView: View {
    @Environment(\.widgetFamily) private var widgetFamily

    let role: MinderWidgetActivityRole
    let activity: MinderWidgetActivitySnapshot
    let refreshedAt: Date

    private var presentation: MinderWidgetActivityPresentation {
        MinderWidgetActivityPresentation(
            role: role,
            activity: activity,
            refreshedAt: refreshedAt
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(presentation.roleLabel, systemImage: presentation.roleIcon)
                .font(.headline)
                .foregroundStyle(MinderWidgetPalette.violet)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(activity.emoji)
                    .accessibilityHidden(true)
                Text(activity.title)
                    .font(.title3)
                    .bold()
                    .lineLimit(widgetFamily == .systemSmall ? 2 : 1)
                    .foregroundStyle(MinderWidgetPalette.ink)
                    .privacySensitive()
            }

            Text(presentation.timingText)
                .font(.subheadline)
                .foregroundStyle(MinderWidgetPalette.secondaryInk)
                .privacySensitive()

            Spacer(minLength: 0)

            Label {
                HStack(spacing: 3) {
                    Text("Updated")
                    Text(refreshedAt, style: .relative)
                }
            } icon: {
                Image(systemName: "arrow.clockwise")
            }
            .font(.caption)
            .foregroundStyle(MinderWidgetPalette.secondaryInk)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(presentation.accessibilitySummary)
    }
}
