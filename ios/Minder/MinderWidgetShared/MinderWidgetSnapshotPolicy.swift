import Foundation

enum MinderWidgetSnapshotPolicy {
    static func content(snapshot: MinderWidgetSnapshot?, at date: Date) -> MinderWidgetContent {
        guard let snapshot else { return .unavailable }
        guard date < snapshot.validUntil else {
            return .stale(refreshedAt: snapshot.generatedAt)
        }

        let timedActivities = snapshot.activities
            .filter { !$0.isAllDay && $0.end > $0.start }
            .sorted { $0.start < $1.start }

        if let current = timedActivities.first(where: { $0.start <= date && $0.end > date }) {
            return .activity(role: .rightNow, activity: current, refreshedAt: snapshot.generatedAt)
        }

        if let upcoming = timedActivities.first(where: { $0.start > date }) {
            return .activity(role: .upNext, activity: upcoming, refreshedAt: snapshot.generatedAt)
        }

        return .empty(refreshedAt: snapshot.generatedAt)
    }

    static func timelineDates(snapshot: MinderWidgetSnapshot?, from date: Date) -> [Date] {
        guard let snapshot else { return [date] }
        guard snapshot.validUntil > date else { return [date] }

        let boundaries = snapshot.activities.flatMap { [$0.start, $0.end] }
            .filter { $0 > date && $0 < snapshot.validUntil }

        return Array(Set([date, snapshot.validUntil] + boundaries)).sorted()
    }
}
