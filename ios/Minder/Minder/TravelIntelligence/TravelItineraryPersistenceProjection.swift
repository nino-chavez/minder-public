import Foundation

/// A read-only projection of the full itinerary graph. It deliberately keeps
/// each operational moment distinct; consumers cannot mistake a hotel check-in
/// for the stay, a ground pickup for the transfer arrival, or parking start for
/// a flight departure.
enum TravelItineraryTodayProjectionKind: String, Equatable {
    case checkInOpens
    case checkInDeadline
    case bagDropDeadline
    case checkOut
    case pickup
    case returnAt
    case gateReady
    case boarding
    case departure
    case arrival
    case stationArrival
    case transferDeparture
    case transferArrival
    case minimumChangeComplete
    case start
    case end
    case lodgingStay

    init(moment: TravelItineraryMomentKind) {
        switch moment {
        case .checkInOpens: self = .checkInOpens
        case .checkInDeadline: self = .checkInDeadline
        case .bagDropDeadline: self = .bagDropDeadline
        case .checkOut: self = .checkOut
        case .pickup: self = .pickup
        case .returnAt: self = .returnAt
        case .gateReady: self = .gateReady
        case .boarding: self = .boarding
        case .departure: self = .departure
        case .arrival: self = .arrival
        case .stationArrival: self = .stationArrival
        case .transferDeparture: self = .transferDeparture
        case .transferArrival: self = .transferArrival
        case .minimumChangeComplete: self = .minimumChangeComplete
        case .start: self = .start
        case .end: self = .end
        }
    }
}

struct TravelItineraryTodaySegment: Identifiable, Equatable {
    let segment: TravelItinerarySegment
    let projectionKind: TravelItineraryTodayProjectionKind
    let sourceDayKey: String
    let projectionInstant: Date
    let timeZoneIdentifier: String

    var id: String {
        "\(segment.id.uuidString):\(segment.occurrence.version):\(projectionKind.rawValue):\(sourceDayKey)"
    }

    var isAllDay: Bool { projectionKind == .lodgingStay }
}

struct TravelItineraryTodayProjector {
    let calendar: Calendar

    init(calendar: Calendar = .current) { self.calendar = calendar }

    func items(from itinerary: TravelItinerary, on selectedDay: Date) -> [TravelItineraryTodaySegment] {
        itinerary.orderedSegments.flatMap { projections(for: $0, on: selectedDay) }
            .sorted {
                if $0.projectionInstant != $1.projectionInstant { return $0.projectionInstant < $1.projectionInstant }
                if $0.segment.sortOrdinal != $1.segment.sortOrdinal { return $0.segment.sortOrdinal < $1.segment.sortOrdinal }
                return $0.id < $1.id
            }
    }

    private func projections(for segment: TravelItinerarySegment, on selectedDay: Date) -> [TravelItineraryTodaySegment] {
        var items = segment.moments.compactMap { moment -> TravelItineraryTodaySegment? in
            guard occurs(moment.instant, on: selectedDay, timeZoneIdentifier: moment.timeZoneIdentifier) else { return nil }
            return .init(
                segment: segment,
                projectionKind: .init(moment: moment.kind),
                sourceDayKey: dayKey(selectedDay),
                projectionInstant: moment.instant,
                timeZoneIdentifier: moment.timeZoneIdentifier
            )
        }
        if segment.kind == .lodging, isIntermediateLodgingDay(segment, selectedDay: selectedDay) {
            guard let checkIn = segment.moment(.checkInOpens) else { return items }
            items.append(.init(
                segment: segment,
                projectionKind: .lodgingStay,
                sourceDayKey: dayKey(selectedDay),
                projectionInstant: sourceDayStart(selectedDay, timeZoneIdentifier: checkIn.timeZoneIdentifier) ?? checkIn.instant,
                timeZoneIdentifier: checkIn.timeZoneIdentifier
            ))
        }
        return items
    }

    private func isIntermediateLodgingDay(_ segment: TravelItinerarySegment, selectedDay: Date) -> Bool {
        guard let checkIn = segment.moment(.checkInOpens), let checkOut = segment.moment(.checkOut),
              let selected = sourceDayStart(selectedDay, timeZoneIdentifier: checkIn.timeZoneIdentifier),
              let start = dayStart(checkIn.instant, timeZoneIdentifier: checkIn.timeZoneIdentifier),
              let end = dayStart(checkOut.instant, timeZoneIdentifier: checkOut.timeZoneIdentifier) else { return false }
        return selected > start && selected < end
    }

    private func occurs(_ instant: Date, on selectedDay: Date, timeZoneIdentifier: String) -> Bool {
        guard let zone = TimeZone(identifier: timeZoneIdentifier),
              let sourceDay = sourceDayStart(selectedDay, timeZoneIdentifier: timeZoneIdentifier) else { return false }
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = zone
        return sourceCalendar.isDate(instant, inSameDayAs: sourceDay)
    }

    private func sourceDayStart(_ selectedDay: Date, timeZoneIdentifier: String) -> Date? {
        guard let zone = TimeZone(identifier: timeZoneIdentifier) else { return nil }
        let components = calendar.dateComponents([.year, .month, .day], from: selectedDay)
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = zone
        return sourceCalendar.date(from: components)
    }

    private func dayStart(_ instant: Date, timeZoneIdentifier: String) -> Date? {
        guard let zone = TimeZone(identifier: timeZoneIdentifier) else { return nil }
        var sourceCalendar = Calendar(identifier: calendar.identifier)
        sourceCalendar.locale = calendar.locale
        sourceCalendar.timeZone = zone
        return sourceCalendar.startOfDay(for: instant)
    }

    private func dayKey(_ day: Date) -> String {
        let values = calendar.dateComponents([.year, .month, .day], from: day)
        return "\(values.year ?? 0)-\(String(format: "%02d", values.month ?? 0))-\(String(format: "%02d", values.day ?? 0))"
    }
}
