import Foundation

enum TodayCardItem: Identifiable {
    case calendar(ActivityOccurrence)
    case minder(MinderActivity)
    case trip(TripTodaySegment)
    case importedTask(TrustedTaskTodayCard)

    var id: String {
        switch self {
        case .calendar(let activity):
            "calendar:\(activity.id.occurrenceKey)"
        case .minder(let activity):
            "minder:\(activity.id.uuidString)"
        case .trip(let segment):
            "trip:\(segment.id)"
        case .importedTask(let task):
            "task:\(task.stableID)"
        }
    }

    var title: String {
        switch self {
        case .calendar(let activity): activity.title
        case .minder(let activity): activity.title
        case .trip(let segment): segment.title
        case .importedTask(let task): task.title
        }
    }

    var displayTitle: String {
        switch self {
        case .calendar(let activity):
            activity.childName == "Unassigned"
                ? "\(activity.emoji) \(activity.title)"
                : "\(activity.emoji) \(activity.childName) — \(activity.title)"
        case .minder(let activity):
            activity.people.isEmpty
                ? "\(activity.emoji) \(activity.title)"
                : "\(activity.emoji) \(activity.people.joined(separator: ", ")) — \(activity.title)"
        case .trip(let segment):
            "\(segment.emoji) \(segment.title)"
        case .importedTask(let task): task.title
        }
    }

    var emoji: String {
        switch self {
        case .calendar(let activity): activity.emoji
        case .minder(let activity): activity.emoji
        case .trip(let segment): segment.emoji
        case .importedTask: "✓"
        }
    }

    var color: ActivityColor {
        switch self {
        case .calendar(let activity): activity.color
        case .minder(let activity): activity.color
        case .trip(let segment):
            segment.kind == .flight ? .lavender : .mint
        case .importedTask: .mint
        }
    }

    var isActive: Bool {
        switch self {
        case .calendar(let activity): activity.sourceStatus == .active
        case .minder: true
        case .trip: true
        case .importedTask: true
        }
    }

    var isAllDay: Bool {
        switch self {
        case .calendar(let activity): activity.isAllDay
        case .minder(let activity): activity.scheduleKind == .allDay
        case .trip(let segment): segment.isAllDay
        case .importedTask: false
        }
    }

    var peopleLabel: String? {
        switch self {
        case .calendar(let activity):
            activity.childName == "Unassigned" ? nil : activity.childName
        case .minder(let activity):
            activity.people.isEmpty ? nil : activity.people.joined(separator: ", ")
        case .trip:
            nil
        case .importedTask(let task): task.assigneeLabel
        }
    }

    var locationName: String? {
        let value: String
        switch self {
        case .calendar(let activity): value = activity.locationName ?? ""
        case .minder(let activity): value = activity.locationName
        case .trip(let segment): return segment.routeOrLocation
        case .importedTask: return nil
        }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    var provenanceLabel: String {
        switch self {
        case .calendar(let activity):
            if let source = activity.sourceCalendarTitle, !source.isEmpty {
                return "From \(source) · \(activity.sourceAttentionRole.title) · read-only"
            }
            return "Imported calendar · \(activity.sourceAttentionRole.title) · read-only"
        case .minder:
            return "In Minder · My day · editable"
        case .trip(let segment):
            return segment.provenanceLabel
        case .importedTask(let task):
            return "From \(task.sourceName) · read-only"
        }
    }

    var sourceFilterLabel: String {
        switch self {
        case .calendar(let activity):
            let title = activity.sourceCalendarTitle?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return title.isEmpty ? "Calendar" : title
        case .minder:
            return "Minder"
        case .trip:
            return "Trip"
        case .importedTask(let task):
            return task.sourceName
        }
    }

    var attentionRole: CalendarAttentionRole {
        switch self {
        case .calendar(let activity):
            activity.sourceAttentionRole
        case .minder:
            .myDay
        case .trip(let segment):
            segment.attention.canLeadToday ? .myDay : .reference
        case .importedTask:
            .reference
        }
    }

    var canLeadToday: Bool {
        switch self {
        case .trip(let segment): segment.attention.canLeadToday
        case .calendar, .minder, .importedTask: attentionRole == .myDay
        }
    }

    var accessibilityKey: String {
        switch self {
        case .calendar(let activity):
            let seconds = Int64(activity.id.occurrenceStart.timeIntervalSince1970.rounded())
            return "calendar-\(activity.id.sourceEventIdentifier)-\(seconds)"
        case .minder(let activity):
            return "minder-\(activity.id.uuidString)"
        case .trip(let segment):
            return "trip-\(segment.id)"
        case .importedTask(let task):
            return "task-\(task.stableID)"
        }
    }

    var sortDate: Date {
        switch self {
        case .calendar(let activity): activity.start
        case .minder(let activity): activity.start ?? .distantFuture
        case .trip(let segment): segment.projectionInstant
        case .importedTask(let task): task.sortDate
        }
    }

    var end: Date? {
        switch self {
        case .calendar(let activity): activity.end
        case .minder(let activity): activity.end
        case .trip(let segment): segment.projectionEnd
        case .importedTask(let task): task.end
        }
    }

    var currentSummary: String {
        switch self {
        case .calendar(let activity):
            return "\(activity.title) runs until \(activity.end.formatted(date: .omitted, time: .shortened)). Imported calendar facts are read-only."
        case .minder(let activity):
            guard let end = activity.end else { return "\(activity.title) is happening now." }
            return "\(activity.title) runs until \(end.formatted(date: .omitted, time: .shortened))."
        case .trip(let segment):
            return segment.accessibilitySummary
        case .importedTask(let task):
            return "\(task.title). Imported task from \(task.sourceName). Read-only; inspect the source for changes."
        }
    }

    var currentTimingDescription: String {
        if case .trip(let segment) = self { return segment.currentTimingDescription }
        if case let .importedTask(task) = self {
            switch task.timing {
            case let .scheduled(block): return "Now · until \(block.end.formatted(date: .omitted, time: .shortened))"
            case .meeting: return "Happening now"
            case .due: return "Due task"
            case .unscheduled: return "Unscheduled task"
            }
        }
        guard !isAllDay else { return "All day" }
        guard let end else { return "Happening now" }
        return "Now · until \(end.formatted(date: .omitted, time: .shortened))"
    }

    var compactTimingDescription: String {
        if case .trip(let segment) = self { return segment.compactTimingDescription }
        if case let .importedTask(task) = self {
            switch task.timing {
            case let .scheduled(block): return "\(block.start.formatted(date: .omitted, time: .shortened))–\(block.end.formatted(date: .omitted, time: .shortened))"
            case let .meeting(start): return start.formatted(date: .omitted, time: .shortened)
            case .due: return "Due"
            case .unscheduled: return "Unscheduled"
            }
        }
        guard !isAllDay else { return "All day" }
        let start = sortDate.formatted(date: .omitted, time: .shortened)
        guard let end else { return start }
        return "\(start)–\(end.formatted(date: .omitted, time: .shortened))"
    }

    func startDescription(relativeTo reference: Date) -> String {
        if case .trip(let segment) = self { return segment.startDescription(relativeTo: reference) }
        if case let .importedTask(task) = self {
            guard task.timing.entersTimeline else { return compactTimingDescription }
            let time = task.sortDate.formatted(date: .omitted, time: .shortened)
            let relative = RelativeDateTimeFormatter().localizedString(for: task.sortDate, relativeTo: reference)
            return "Starts \(time) · \(relative)"
        }
        guard !isAllDay else { return "All day" }
        let time = sortDate.formatted(date: .omitted, time: .shortened)
        let relative = RelativeDateTimeFormatter().localizedString(for: sortDate, relativeTo: reference)
        return "Starts \(time) · \(relative)"
    }

    static func precedes(_ lhs: TodayCardItem, _ rhs: TodayCardItem) -> Bool {
        if lhs.sortDate != rhs.sortDate { return lhs.sortDate < rhs.sortDate }
        if lhs.sourceRank != rhs.sourceRank { return lhs.sourceRank < rhs.sourceRank }
        return lhs.id < rhs.id
    }

    /// Swift's standard sorting closure is nonisolated. These values may wrap a
    /// SwiftData model, so keep comparison on the main actor without weakening
    /// that model's isolation.
    static func sorted(_ values: [TodayCardItem]) -> [TodayCardItem] {
        var result: [TodayCardItem] = []
        result.reserveCapacity(values.count)
        for value in values {
            var insertionIndex = result.count
            var index = 0
            while index < result.count {
                if precedes(value, result[index]) {
                    insertionIndex = index
                    break
                }
                index += 1
            }
            result.insert(value, at: insertionIndex)
        }
        return result
    }

    private var sourceRank: Int {
        switch self {
        case .calendar: 0
        case .minder: 1
        case .trip: 2
        case .importedTask: 3
        }
    }
}
