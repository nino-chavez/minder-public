import Foundation
import WidgetKit

struct MinderWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: MinderWidgetSnapshot?

    var content: MinderWidgetContent {
        MinderWidgetSnapshotPolicy.content(snapshot: snapshot, at: date)
    }
}
