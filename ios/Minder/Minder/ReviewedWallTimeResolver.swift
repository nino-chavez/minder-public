import Foundation

struct ReviewedWallTime: Equatable {
    let instant: Date
    let canonicalValue: String
}

enum ReviewedWallTimeResolver {
    /// Resolves minute-precision wall-clock components only when exactly one
    /// instant maps to them in the reviewed timezone. Enumerating the bounded
    /// UTC window handles non-hour transitions, including Lord Howe's
    /// 30-minute fold, without assuming the size of a timezone transition.
    static func resolve(
        _ wallTime: Date,
        timeZoneIdentifier: String,
        displayCalendar: Calendar = .current
    ) throws -> ReviewedWallTime {
        guard let timeZone = TimeZone(identifier: timeZoneIdentifier) else {
            throw TripPersistenceError.unresolvedSchedule
        }

        let requested = displayCalendar.dateComponents(
            [.year, .month, .day, .hour, .minute],
            from: wallTime
        )
        guard requested.year != nil,
              requested.month != nil,
              requested.day != nil,
              requested.hour != nil,
              requested.minute != nil else {
            throw TripPersistenceError.unresolvedSchedule
        }

        var utcCalendar = Calendar(identifier: .gregorian)
        utcCalendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        guard let nominalUTC = utcCalendar.date(from: requested) else {
            throw TripPersistenceError.unresolvedSchedule
        }

        var sourceCalendar = Calendar(identifier: .gregorian)
        sourceCalendar.timeZone = timeZone
        let minute: TimeInterval = 60
        let searchRadiusMinutes = 36 * 60
        let searchStart = nominalUTC.addingTimeInterval(-Double(searchRadiusMinutes) * minute)
        var matches: [Date] = []

        for offset in 0...(searchRadiusMinutes * 2) {
            let candidate = searchStart.addingTimeInterval(Double(offset) * minute)
            if sourceCalendar.dateComponents([.year, .month, .day, .hour, .minute], from: candidate) == requested {
                matches.append(candidate)
                if matches.count > 1 { break }
            }
        }

        guard matches.count == 1, let instant = matches.first else {
            throw TripPersistenceError.unresolvedSchedule
        }
        return ReviewedWallTime(instant: instant, canonicalValue: canonical(requested))
    }

    private static func canonical(_ components: DateComponents) -> String {
        let year = components.year ?? 0
        let month = padded(components.month ?? 0)
        let day = padded(components.day ?? 0)
        let hour = padded(components.hour ?? 0)
        let minute = padded(components.minute ?? 0)
        return "\(year)-\(month)-\(day) \(hour):\(minute)"
    }

    private static func padded(_ value: Int) -> String {
        value < 10 ? "0\(value)" : String(value)
    }
}
