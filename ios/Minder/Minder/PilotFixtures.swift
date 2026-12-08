import Foundation

enum PilotFixtures {
    private static let calendar = Calendar(identifier: .gregorian)

    static let now = calendar.date(from: DateComponents(
        year: 2026,
        month: 8,
        day: 20,
        hour: 15,
        minute: 0
    ))!

    static let activities: [ActivityOccurrence] = [
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "synthetic-family",
                sourceEventIdentifier: "maya-gymnastics",
                occurrenceStart: date(hour: 15, minute: 45)
            ),
            childName: "Maya",
            emoji: "🌸",
            color: .berry,
            title: "Gymnastics",
            start: date(hour: 15, minute: 45),
            end: date(hour: 16, minute: 45),
            locationName: "Westside Gymnastics",
            locationAddress: "2300 S Lamar Blvd, Austin, TX",
            packingItems: ["Leotard", "Grip tape", "Water bottle"],
            notes: ["Use the east entrance", "Coach Lee · Mat 3"],
            sourceCalendarTitle: "Synthetic family calendar"
        ),
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "synthetic-family",
                sourceEventIdentifier: "leo-soccer",
                occurrenceStart: date(hour: 16, minute: 15)
            ),
            childName: "Leo",
            emoji: "⚡",
            color: .sunflower,
            title: "Soccer practice",
            start: date(hour: 16, minute: 15),
            end: date(hour: 17, minute: 15),
            locationName: "Zilker Park · Field 4",
            locationAddress: "2100 Barton Springs Rd, Austin, TX",
            packingItems: ["Shin guards", "Cleats", "Sunscreen"],
            notes: ["Field 4 near the tree line"],
            sourceCalendarTitle: "Synthetic family calendar"
        ),
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "synthetic-family",
                sourceEventIdentifier: "sam-pickup",
                occurrenceStart: date(hour: 17, minute: 30)
            ),
            childName: "Sam",
            emoji: "🐬",
            color: .sky,
            title: "Pick up from Montessori",
            start: date(hour: 17, minute: 30),
            end: date(hour: 17, minute: 45),
            locationName: "Sunshine Montessori",
            locationAddress: "1100 W 6th St, Austin, TX",
            packingItems: ["Blue water bottle", "Nap backpack"],
            notes: ["Sign out at the front desk"],
            sourceCalendarTitle: "Synthetic family calendar"
        )
    ]

    private static func date(hour: Int, minute: Int) -> Date {
        calendar.date(from: DateComponents(
            year: 2026,
            month: 8,
            day: 20,
            hour: hour,
            minute: minute
        ))!
    }
}

/// Public-safe, fictional data for App Store candidate screenshots. It uses the
/// current day so the app date agrees with the simulator's visible status bar.
enum AppStorePreviewFixtures {
    private static let calendar = Calendar(identifier: .gregorian)
    private static let sampleDay = calendar.startOfDay(for: .now)

    static let now = calendar.date(
        bySettingHour: 9,
        minute: 41,
        second: 0,
        of: sampleDay
    )!

    static let activities: [ActivityOccurrence] = [
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "sample-family",
                sourceEventIdentifier: "avery-gymnastics",
                occurrenceStart: date(hour: 10, minute: 15)
            ),
            childName: "Avery",
            emoji: "🌸",
            color: .berry,
            title: "Gymnastics",
            start: date(hour: 10, minute: 15),
            end: date(hour: 11, minute: 15),
            locationName: "Westside Gymnastics",
            locationAddress: "2300 S Lamar Blvd, Austin, TX",
            packingItems: ["Leotard", "Grip tape", "Water bottle"],
            notes: ["Use the east entrance", "Coach Morgan · Mat 3"],
            sourceCalendarTitle: "Sample family calendar"
        ),
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "sample-family",
                sourceEventIdentifier: "jordan-soccer",
                occurrenceStart: date(hour: 10, minute: 45)
            ),
            childName: "Jordan",
            emoji: "⚡",
            color: .sunflower,
            title: "Soccer practice",
            start: date(hour: 10, minute: 45),
            end: date(hour: 11, minute: 45),
            locationName: "Riverside Park · Field 4",
            locationAddress: "200 Park Drive, Austin, TX",
            packingItems: ["Shin guards", "Cleats", "Sunscreen"],
            notes: ["Field 4 near the tree line"],
            sourceCalendarTitle: "Sample family calendar"
        ),
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "sample-family",
                sourceEventIdentifier: "riley-pickup",
                occurrenceStart: date(hour: 12, minute: 0)
            ),
            childName: "Riley",
            emoji: "🐬",
            color: .sky,
            title: "School pickup",
            start: date(hour: 12, minute: 0),
            end: date(hour: 12, minute: 15),
            locationName: "Montessori School",
            locationAddress: "1100 W 6th St, Austin, TX",
            packingItems: ["Blue water bottle", "Backpack"],
            notes: ["Sign out at the front desk"],
            sourceCalendarTitle: "Sample family calendar"
        ),
    ]

    private static func date(hour: Int, minute: Int) -> Date {
        calendar.date(
            bySettingHour: hour,
            minute: minute,
            second: 0,
            of: sampleDay
        )!
    }
}
