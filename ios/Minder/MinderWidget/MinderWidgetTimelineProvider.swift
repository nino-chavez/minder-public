import Foundation
import WidgetKit

struct MinderWidgetTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> MinderWidgetEntry {
        previewEntry(at: .now)
    }

    func getSnapshot(in context: Context, completion: @escaping (MinderWidgetEntry) -> Void) {
        if context.isPreview {
            completion(previewEntry(at: .now))
            return
        }

        completion(MinderWidgetEntry(date: .now, snapshot: try? MinderWidgetSnapshotStore.shared.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<MinderWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = try? MinderWidgetSnapshotStore.shared.load()
        let entries = MinderWidgetSnapshotPolicy.timelineDates(snapshot: snapshot, from: now)
            .map { MinderWidgetEntry(date: $0, snapshot: snapshot) }
        let policy: TimelineReloadPolicy = snapshot == nil
            ? .after(now.addingTimeInterval(15 * 60))
            : .never
        completion(Timeline(entries: entries, policy: policy))
    }

    private func previewEntry(at date: Date) -> MinderWidgetEntry {
        let start = date.addingTimeInterval(25 * 60)
        let snapshot = MinderWidgetSnapshot(
            generatedAt: date,
            validUntil: date.addingTimeInterval(30 * 60),
            activities: [
                MinderWidgetActivitySnapshot(
                    id: "preview-activity",
                    source: .minder,
                    title: "Pick up groceries",
                    emoji: "🛒",
                    start: start,
                    end: start.addingTimeInterval(45 * 60),
                    isAllDay: false
                ),
            ]
        )
        return MinderWidgetEntry(date: date, snapshot: snapshot)
    }
}
