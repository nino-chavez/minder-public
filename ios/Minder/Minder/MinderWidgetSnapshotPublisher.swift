import Foundation
import WidgetKit

struct MinderWidgetSnapshotPublisher {
    static let freshnessInterval: TimeInterval = 30 * 60

    private let store: MinderWidgetSnapshotStore

    init(store: MinderWidgetSnapshotStore = .shared) {
        self.store = store
    }

    func publish(
        items: [TodayCardItem],
        completedItemIDs: Set<String>,
        at date: Date = .now
    ) throws {
        let snapshot = Self.snapshot(
            items: items,
            completedItemIDs: completedItemIDs,
            at: date
        )
        try store.save(snapshot)
        WidgetCenter.shared.reloadTimelines(ofKind: MinderWidgetConfiguration.kind)
    }

    static func snapshot(
        items: [TodayCardItem],
        completedItemIDs: Set<String>,
        at date: Date
    ) -> MinderWidgetSnapshot {
        let activities = items.compactMap { item -> MinderWidgetActivitySnapshot? in
            guard
                item.isActive,
                item.canLeadToday,
                !completedItemIDs.contains(item.id),
                let end = item.end,
                end > item.sortDate
            else { return nil }

            let source: MinderWidgetActivitySource
            let activityID: String
            switch item {
            case .calendar(let activity):
                source = .calendar
                activityID = activity.id.occurrenceKey
            case .minder(let activity):
                source = .minder
                activityID = activity.id.uuidString
            case .trip:
                // The widget remains activity-only until Today projection is
                // accepted on device; Trip segments are deliberately omitted.
                return nil
            case .importedTask:
                // Imported tasks have no widget authority in this release.
                return nil
            }

            return MinderWidgetActivitySnapshot(
                id: activityID,
                source: source,
                title: item.title,
                emoji: item.emoji,
                start: item.sortDate,
                end: end,
                isAllDay: item.isAllDay
            )
        }

        return MinderWidgetSnapshot(
            generatedAt: date,
            validUntil: date.addingTimeInterval(freshnessInterval),
            activities: activities.sorted { $0.start < $1.start }
        )
    }
}
