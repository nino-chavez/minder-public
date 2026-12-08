import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct ReviewedCalendarDestinationTests {
    @Test func selectedDestinationPersistsForExactOccurrenceAndMatchingSourceText() throws {
        let directory = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeURL = directory.appending(path: "ReviewedCalendarDestination.store")
        let activity = calendarActivity(location: "Chicago ORD")
        let selected = ExactDestination(
            name: "O'Hare International Airport",
            displayAddress: "Chicago, IL",
            latitude: 41.9742,
            longitude: -87.9073
        )

        do {
            let context = try context(at: storeURL)
            try ReviewedCalendarDestinationStore.save(selected, for: activity, in: context)
            #expect(try ReviewedCalendarDestinationStore.destination(for: activity, in: context) == selected)
            #expect(try context.fetch(FetchDescriptor<ReviewedCalendarDestination>()).count == 1)
        }

        let reopened = try context(at: storeURL)
        #expect(try ReviewedCalendarDestinationStore.destination(for: activity, in: reopened) == selected)
    }

    @Test func changedCalendarLocationInvalidatesSavedDestinationWithoutMutatingCalendar() throws {
        let context = try context()
        let original = calendarActivity(location: "Chicago ORD")
        let changed = calendarActivity(location: "Chicago O'Hare Terminal 3")
        let selected = ExactDestination(
            name: "O'Hare International Airport",
            displayAddress: "Chicago, IL",
            latitude: 41.9742,
            longitude: -87.9073
        )

        try ReviewedCalendarDestinationStore.save(selected, for: original, in: context)

        #expect(try ReviewedCalendarDestinationStore.destination(for: changed, in: context) == nil)
        let stored = try #require(context.fetch(FetchDescriptor<ReviewedCalendarDestination>()).first)
        #expect(stored.sourceLocationFingerprint == ReviewedCalendarDestination.fingerprint(for: original.locationName))
        #expect(changed.locationName == "Chicago O'Hare Terminal 3")
    }

    @Test func sourceCoordinateWinsAndCreatesNoReviewedRecord() throws {
        let context = try context()
        var activity = calendarActivity(location: "Chicago ORD")
        activity.exactDestination = .init(name: "Calendar coordinate", displayAddress: nil, latitude: 41.98, longitude: -87.91)
        let selected = ExactDestination(name: "Other place", displayAddress: nil, latitude: 41, longitude: -87)

        try ReviewedCalendarDestinationStore.save(selected, for: activity, in: context)

        #expect(try ReviewedCalendarDestinationStore.destination(for: activity, in: context) == activity.exactDestination)
        #expect(try context.fetch(FetchDescriptor<ReviewedCalendarDestination>()).isEmpty)
    }

    private func context(at storeURL: URL? = nil) throws -> ModelContext {
        let schema = Schema([ReviewedCalendarDestination.self])
        let configuration = if let storeURL {
            ModelConfiguration(schema: schema, url: storeURL)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        }
        return ModelContext(try ModelContainer(for: schema, configurations: [configuration]))
    }

    private func calendarActivity(location: String) -> ActivityOccurrence {
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        return ActivityOccurrence(
            id: .init(calendarIdentifier: "travel", sourceEventIdentifier: "event", occurrenceStart: start),
            childName: "Nino",
            emoji: "✈️",
            color: .sky,
            title: "Flight",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: location,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Travel"
        )
    }

    private func temporaryDirectory() throws -> URL {
        let directory = URL.temporaryDirectory.appending(path: "MinderReviewedCalendarDestination-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
