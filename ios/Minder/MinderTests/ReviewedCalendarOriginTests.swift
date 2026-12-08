import Foundation
import SwiftData
import Testing
@testable import Minder

@MainActor
struct ReviewedCalendarOriginTests {
    @Test func originIsUnavailableAfterTheSourceOccurrenceLocationChanges() throws {
        let schema = Schema([ReviewedCalendarOrigin.self])
        let context = try ModelContext(ModelContainer(for: schema, configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]))
        let original = makeActivity(location: "Home")
        let reviewed = ExactDestination(name: "Home", displayAddress: nil, latitude: 41.88, longitude: -87.63)
        try ReviewedCalendarOriginStore.save(reviewed, for: original, in: context)
        #expect(try ReviewedCalendarOriginStore.origin(for: original, in: context) == reviewed)
        let changed = makeActivity(location: "Office")
        #expect(try ReviewedCalendarOriginStore.origin(for: changed, in: context) == nil)
    }

    private func makeActivity(location: String) -> ActivityOccurrence {
        // The immutable occurrence key is intentionally held constant. Only a
        // source-fingerprint change should invalidate the reviewed origin.
        let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
        return .init(id: .init(calendarIdentifier: "calendar", sourceEventIdentifier: "event", occurrenceStart: start), childName: "Nino", emoji: "📍", color: .sky, title: "Trip", start: start, end: start.addingTimeInterval(600), locationName: location, locationAddress: nil, packingItems: [], notes: [], sourceCalendarTitle: "Personal")
    }
}
