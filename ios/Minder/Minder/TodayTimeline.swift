import Foundation

struct TodayTimeline {
    let activeItems: [TodayCardItem]
    let day: Date
    let referenceDate: Date
    let calendar: Calendar

    init(
        items: [TodayCardItem],
        day: Date,
        referenceDate: Date,
        calendar: Calendar = .current
    ) {
        self.activeItems = TodayCardItem.sorted(items.filter(\.isActive))
        self.day = day
        self.referenceDate = referenceDate
        self.calendar = calendar
    }

    var isReferenceDay: Bool {
        calendar.isDate(day, inSameDayAs: referenceDate)
    }

    var allDay: [TodayCardItem] {
        activeItems.filter(\.isAllDay)
    }

    var hasDrivingItems: Bool {
        activeItems.contains(where: \.canLeadToday)
    }

    var hasReferenceItems: Bool {
        activeItems.contains { !$0.canLeadToday }
    }

    var reference: [TodayCardItem] {
        activeItems.filter { !$0.isAllDay && !$0.canLeadToday }
    }

    private var timedDrivingItems: [TodayCardItem] {
        activeItems.filter { !$0.isAllDay && $0.canLeadToday }
    }

    private var currentItems: [TodayCardItem] {
        guard isReferenceDay else { return [] }
        return timedDrivingItems.filter { item in
            guard let end = item.end else { return false }
            return item.sortDate <= referenceDate && end > referenceDate
        }
    }

    var current: TodayCardItem? {
        currentItems.first
    }

    var concurrent: [TodayCardItem] {
        Array(currentItems.dropFirst())
    }

    var upNext: TodayCardItem? {
        if isReferenceDay {
            return timedDrivingItems.first { $0.sortDate > referenceDate }
        }
        return timedDrivingItems.first
    }

    var earlier: [TodayCardItem] {
        guard isReferenceDay else { return [] }
        let currentIDs = Set(currentItems.map(\.id))
        return timedDrivingItems.filter { item in
            guard !currentIDs.contains(item.id), item.id != upNext?.id else { return false }
            return (item.end ?? item.sortDate) <= referenceDate
        }
    }

    var later: [TodayCardItem] {
        let excludedIDs = Set(
            currentItems.map(\.id)
                + earlier.map(\.id)
                + [upNext?.id].compactMap { $0 }
        )
        return timedDrivingItems.filter { !excludedIDs.contains($0.id) }
    }
}
