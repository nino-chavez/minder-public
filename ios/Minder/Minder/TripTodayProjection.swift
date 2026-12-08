import Foundation

enum TripTodayProjectionKind: String, Equatable {
    case flightDeparture
    case flightArrival
    case lodgingCheckIn
    case lodgingStay
    case lodgingCheckOut
}

/// A read-only day context for one reviewed Trip segment. Departure, arrival,
/// check-in, stay, and check-out identities are projections only; the persisted
/// itinerary remains one exact segment with unchanged UTC instants.
struct TripTodaySegment: Identifiable {
    let segment: TripSegment
    let projectionKind: TripTodayProjectionKind
    let sourceDayKey: String
    let projectionInstant: Date
    let projectionEnd: Date?
    let presentationTimeZone: TimeZone
    let locale: Locale

    var id: String { "\(segment.id.uuidString):\(projectionKind.rawValue):\(sourceDayKey)" }
    var kind: TripSegmentKind { segment.kind }
    var isAllDay: Bool { projectionKind == .lodgingStay }
    var attention: ActivityAttention { segment.attention }
    var title: String { segment.title }

    var emoji: String {
        switch kind {
        case .flight: "✈️"
        case .lodging: "🏨"
        }
    }

    var routeOrLocation: String? {
        switch kind {
        case .flight:
            let route = [segment.originAirportCode, segment.destinationAirportCode]
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            guard route.count == 2 else { return nil }
            return route.joined(separator: " → ")
        case .lodging:
            let address = segment.lodgingAddress?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !address.isEmpty { return address }
            let property = segment.propertyName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return property.isEmpty ? nil : property
        }
    }

    var providerLabel: String {
        guard let provider = segment.provider else { return "Travel source" }
        return provider.rawValue.capitalized
    }

    var provenanceLabel: String {
        "Reviewed local Trip · \(providerLabel) · \(attention.title)"
    }

    var sourceTimeZoneLabel: String {
        let identifier = sourceTimeZoneIdentifier
        let timeZone = TimeZone(identifier: identifier) ?? presentationTimeZone
        return timeZone.abbreviation(for: projectionInstant) ?? identifier
    }

    var localActedOnTime: String {
        formattedTime(projectionInstant, timeZone: presentationTimeZone)
    }

    var sourceActedOnTime: String {
        formattedTime(
            projectionInstant,
            timeZone: TimeZone(identifier: sourceTimeZoneIdentifier) ?? presentationTimeZone
        )
    }

    var compactTimingDescription: String {
        switch projectionKind {
        case .flightDeparture:
            "Departs \(sourceActedOnTime) \(sourceTimeZoneLabel) · local \(localActedOnTime)"
        case .flightArrival:
            "Arrives \(sourceActedOnTime) \(sourceTimeZoneLabel) · local \(localActedOnTime)"
        case .lodgingCheckIn:
            "Check-in \(sourceActedOnTime) \(sourceTimeZoneLabel) · local \(localActedOnTime)"
        case .lodgingStay:
            "Staying today · source \(sourceTimeZoneLabel)"
        case .lodgingCheckOut:
            "Check-out \(sourceActedOnTime) \(sourceTimeZoneLabel) · local \(localActedOnTime)"
        }
    }

    var currentTimingDescription: String {
        switch projectionKind {
        case .flightDeparture:
            guard let projectionEnd else { return compactTimingDescription }
            let arrivalZone = TimeZone(identifier: segment.endTimeZoneIdentifier) ?? presentationTimeZone
            return "In flight · arrives \(formattedTime(projectionEnd, timeZone: arrivalZone))"
        case .lodgingStay:
            return "Staying today · source \(sourceTimeZoneLabel)"
        case .flightArrival, .lodgingCheckIn, .lodgingCheckOut:
            return compactTimingDescription
        }
    }

    func startDescription(relativeTo reference: Date) -> String {
        if isAllDay { return compactTimingDescription }
        let relative = RelativeDateTimeFormatter().localizedString(for: projectionInstant, relativeTo: reference)
        return "\(compactTimingDescription) · \(relative)"
    }

    var accessibilitySummary: String {
        let location = routeOrLocation.map { ". Route or location: \($0)" } ?? ""
        return "\(title). \(compactTimingDescription)\(location). Source: \(providerLabel)."
    }

    private var sourceTimeZoneIdentifier: String {
        switch projectionKind {
        case .flightArrival, .lodgingCheckOut:
            segment.endTimeZoneIdentifier
        case .flightDeparture, .lodgingCheckIn, .lodgingStay:
            segment.startTimeZoneIdentifier
        }
    }

    private func formattedTime(_ instant: Date, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter.string(from: instant)
    }
}

struct TripTodayProjector {
    let calendar: Calendar

    init(calendar: Calendar = .current) {
        self.calendar = calendar
    }

    func items(from segments: [TripSegment], on selectedDay: Date) -> [TripTodaySegment] {
        segments
            .filter { $0.scheduleResolution == .reviewed }
            .flatMap { projections(for: $0, on: selectedDay) }
            .sorted { lhs, rhs in
                if lhs.projectionInstant != rhs.projectionInstant {
                    return lhs.projectionInstant < rhs.projectionInstant
                }
                if lhs.projectionKind.rawValue != rhs.projectionKind.rawValue {
                    return lhs.projectionKind.rawValue < rhs.projectionKind.rawValue
                }
                return lhs.id < rhs.id
            }
    }

    private func projections(for segment: TripSegment, on selectedDay: Date) -> [TripTodaySegment] {
        switch segment.kind {
        case .flight:
            flightProjections(for: segment, on: selectedDay)
        case .lodging:
            lodgingProjections(for: segment, on: selectedDay)
        }
    }

    private func flightProjections(for segment: TripSegment, on selectedDay: Date) -> [TripTodaySegment] {
        var result: [TripTodaySegment] = []
        if occurs(segment.startInstant, on: selectedDay, in: segment.startTimeZoneIdentifier) {
            result.append(make(
                segment,
                kind: .flightDeparture,
                day: selectedDay,
                instant: segment.startInstant,
                end: segment.endInstant
            ))
        }
        if occurs(segment.endInstant, on: selectedDay, in: segment.endTimeZoneIdentifier) {
            result.append(make(
                segment,
                kind: .flightArrival,
                day: selectedDay,
                instant: segment.endInstant,
                end: nil
            ))
        }
        return result
    }

    private func lodgingProjections(for segment: TripSegment, on selectedDay: Date) -> [TripTodaySegment] {
        var result: [TripTodaySegment] = []
        let isCheckInDay = occurs(segment.startInstant, on: selectedDay, in: segment.startTimeZoneIdentifier)
        let isCheckOutDay = occurs(segment.endInstant, on: selectedDay, in: segment.endTimeZoneIdentifier)

        if isCheckInDay {
            result.append(make(segment, kind: .lodgingCheckIn, day: selectedDay, instant: segment.startInstant, end: nil))
        }
        if isIntermediateStayDay(segment, selectedDay: selectedDay) {
            result.append(make(
                segment,
                kind: .lodgingStay,
                day: selectedDay,
                instant: sourceDayStart(selectedDay, identifier: segment.startTimeZoneIdentifier) ?? segment.startInstant,
                end: nil
            ))
        }
        if isCheckOutDay {
            result.append(make(segment, kind: .lodgingCheckOut, day: selectedDay, instant: segment.endInstant, end: nil))
        }
        return result
    }

    private func isIntermediateStayDay(_ segment: TripSegment, selectedDay: Date) -> Bool {
        guard let selectedStart = sourceDayStart(selectedDay, identifier: segment.startTimeZoneIdentifier),
              let startDay = dayStart(for: segment.startInstant, identifier: segment.startTimeZoneIdentifier),
              let endDay = dayStart(for: segment.endInstant, identifier: segment.endTimeZoneIdentifier) else {
            return false
        }
        return selectedStart > startDay && selectedStart < endDay
    }

    private func occurs(_ instant: Date, on selectedDay: Date, in identifier: String) -> Bool {
        guard let timeZone = TimeZone(identifier: identifier),
              let sourceDay = sourceDayStart(selectedDay, identifier: identifier) else {
            return false
        }
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = timeZone
        return sourceCalendar.isDate(instant, inSameDayAs: sourceDay)
    }

    private func sourceDayStart(_ selectedDay: Date, identifier: String) -> Date? {
        guard let timeZone = TimeZone(identifier: identifier) else { return nil }
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDay)
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = timeZone
        return sourceCalendar.date(from: components)
    }

    private func dayStart(for instant: Date, identifier: String) -> Date? {
        guard let timeZone = TimeZone(identifier: identifier) else { return nil }
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = timeZone
        return sourceCalendar.startOfDay(for: instant)
    }

    private func make(
        _ segment: TripSegment,
        kind: TripTodayProjectionKind,
        day: Date,
        instant: Date,
        end: Date?
    ) -> TripTodaySegment {
        TripTodaySegment(
            segment: segment,
            projectionKind: kind,
            sourceDayKey: dayKey(day),
            projectionInstant: instant,
            projectionEnd: end,
            presentationTimeZone: calendar.timeZone,
            locale: calendar.locale ?? .current
        )
    }

    private func dayKey(_ selectedDay: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDay)
        return "\(components.year ?? 0)-\(padded(components.month ?? 0))-\(padded(components.day ?? 0))"
    }

    private func padded(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }
}
