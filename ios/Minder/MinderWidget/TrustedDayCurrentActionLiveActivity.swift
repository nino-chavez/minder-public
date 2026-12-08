import ActivityKit
import SwiftUI
import WidgetKit

@available(iOS 16.1, *)
struct TrustedDayCurrentActionLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TrustedDayCurrentActionActivityAttributes.self) { context in
            activityView(context: context).activityBackgroundTint(.indigo.opacity(0.18)).widgetURL(context.state.deepLink)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: "figure.walk").accessibilityHidden(true) }
                DynamicIslandExpandedRegion(.trailing) { Text(context.state.countdownEnd, style: .timer).monospacedDigit() }
                DynamicIslandExpandedRegion(.bottom) { Text(context.state.statusCode).lineLimit(1) }
            } compactLeading: { Image(systemName: "figure.walk") }
              compactTrailing: { Text(context.state.countdownEnd, style: .timer).monospacedDigit() }
              minimal: { Image(systemName: "m.circle.fill") }
              .widgetURL(context.state.deepLink)
        }
    }

    private func activityView(context: ActivityViewContext<TrustedDayCurrentActionActivityAttributes>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(TrustedDayCurrentActionActivityCopy.title).font(.headline)
            Text(context.state.statusCode).font(.body).lineLimit(1)
            Text(context.state.countdownEnd, style: .timer).font(.title3.monospacedDigit())
            Text(TrustedDayCurrentActionActivityCopy.detail).font(.caption).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Minder current action. \(context.state.statusCode).")
    }
}
