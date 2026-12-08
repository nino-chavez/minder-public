import SwiftUI
import WidgetKit

struct MinderWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(
            kind: MinderWidgetConfiguration.kind,
            provider: MinderWidgetTimelineProvider()
        ) { entry in
            MinderWidgetView(entry: entry)
        }
        .configurationDisplayName("Minder: Your Day")
        .description("Shows Right Now or Up Next without notes, people, or locations.")
        .supportedFamilies(MinderWidgetConfiguration.supportedFamilies)
    }
}

@main
struct MinderWidgetBundle: WidgetBundle {
    var body: some Widget {
        MinderWidget()
        if #available(iOS 16.1, *) { TrustedDayCurrentActionLiveActivity() }
    }
}
