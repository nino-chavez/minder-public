import Foundation
import SwiftData
import Testing
@testable import Minder

/// A property-for-property test fixture for the unversioned schema written by
/// production commit `ac6e748`. The released app did not define versioned model
/// types, so the test target provides the smallest faithful historic shape.
private enum LegacyMinderSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(1, 0, 0) }

    static var models: [any PersistentModel.Type] {
        [MinderOverlay.self, LeaveAlertReceipt.self, ActivityAppearance.self, MinderActivity.self, PreparationRoutine.self]
    }

    @Model
    final class MinderOverlay {
        @Attribute(.unique) var occurrenceKey: String
        var detailText: String
        var localPeopleStorage: [String]?
        var localNotesStorage: [String]?
        var localRemindersStorage: [String]?
        var localTasksStorage: [String]?
        var localPackingItemsStorage: [String]?
        var packedItems: [String]
        var isComplete: Bool
        var updatedAt: Date
        var calendarIdentifier: String?
        var sourceEventIdentifier: String?
        var occurrenceStart: Date?
        var sourceTitle: String?
        var sourceCalendarTitle: String?
        var reviewStateRaw: String?
        var reviewReasonRaw: String?

        init(
            occurrenceKey: String,
            detailText: String = "",
            localPeopleStorage: [String]? = [],
            localNotesStorage: [String]? = [],
            localRemindersStorage: [String]? = [],
            localTasksStorage: [String]? = [],
            localPackingItemsStorage: [String]? = [],
            packedItems: [String] = [],
            isComplete: Bool = false,
            updatedAt: Date = .now,
            calendarIdentifier: String? = nil,
            sourceEventIdentifier: String? = nil,
            occurrenceStart: Date? = nil,
            sourceTitle: String? = nil,
            sourceCalendarTitle: String? = nil,
            reviewStateRaw: String? = nil,
            reviewReasonRaw: String? = nil
        ) {
            self.occurrenceKey = occurrenceKey
            self.detailText = detailText
            self.localPeopleStorage = localPeopleStorage
            self.localNotesStorage = localNotesStorage
            self.localRemindersStorage = localRemindersStorage
            self.localTasksStorage = localTasksStorage
            self.localPackingItemsStorage = localPackingItemsStorage
            self.packedItems = packedItems
            self.isComplete = isComplete
            self.updatedAt = updatedAt
            self.calendarIdentifier = calendarIdentifier
            self.sourceEventIdentifier = sourceEventIdentifier
            self.occurrenceStart = occurrenceStart
            self.sourceTitle = sourceTitle
            self.sourceCalendarTitle = sourceCalendarTitle
            self.reviewStateRaw = reviewStateRaw
            self.reviewReasonRaw = reviewReasonRaw
        }
    }

    @Model
    final class LeaveAlertReceipt {
        @Attribute(.unique) var occurrenceKey: String
        var notificationIdentifier: String
        var leaveBy: Date
        var deliveryDate: Date
        var travelSeconds: Double
        var estimateCalculatedAt: Date
        var sourceStart: Date = Date.distantPast
        var destinationFingerprint: String = ""
        var calendarIdentifier: String = ""
        var fingerprint: String
        var updatedAt: Date

        init(
            occurrenceKey: String,
            notificationIdentifier: String,
            leaveBy: Date,
            deliveryDate: Date,
            travelSeconds: Double,
            estimateCalculatedAt: Date,
            sourceStart: Date,
            destinationFingerprint: String,
            calendarIdentifier: String,
            fingerprint: String,
            updatedAt: Date
        ) {
            self.occurrenceKey = occurrenceKey
            self.notificationIdentifier = notificationIdentifier
            self.leaveBy = leaveBy
            self.deliveryDate = deliveryDate
            self.travelSeconds = travelSeconds
            self.estimateCalculatedAt = estimateCalculatedAt
            self.sourceStart = sourceStart
            self.destinationFingerprint = destinationFingerprint
            self.calendarIdentifier = calendarIdentifier
            self.fingerprint = fingerprint
            self.updatedAt = updatedAt
        }
    }

    @Model
    final class ActivityAppearance {
        @Attribute(.unique) var stableKey: String
        var calendarIdentifier: String
        var sourceEventIdentifier: String
        var emoji: String
        var colorRaw: String
        var updatedAt: Date

        init(stableKey: String, calendarIdentifier: String, sourceEventIdentifier: String, emoji: String, colorRaw: String, updatedAt: Date) {
            self.stableKey = stableKey
            self.calendarIdentifier = calendarIdentifier
            self.sourceEventIdentifier = sourceEventIdentifier
            self.emoji = emoji
            self.colorRaw = colorRaw
            self.updatedAt = updatedAt
        }
    }

    @Model
    final class MinderActivity {
        @Attribute(.unique) var id: UUID
        var title: String
        var scheduleKindRaw: String
        var start: Date?
        var end: Date?
        var timeZoneIdentifier: String?
        var locationName: String
        var people: [String]
        var notes: [String]
        var packingItems: [String]
        var packedItemNames: [String] = []
        var reminders: [String]
        var tasks: [String]
        var emoji: String
        var colorRaw: String
        var isComplete: Bool = false
        var createdAt: Date
        var updatedAt: Date

        init(
            id: UUID,
            title: String,
            scheduleKindRaw: String,
            start: Date?,
            end: Date?,
            timeZoneIdentifier: String?,
            locationName: String,
            people: [String],
            notes: [String],
            packingItems: [String],
            packedItemNames: [String],
            reminders: [String],
            tasks: [String],
            emoji: String,
            colorRaw: String,
            isComplete: Bool,
            createdAt: Date,
            updatedAt: Date
        ) {
            self.id = id
            self.title = title
            self.scheduleKindRaw = scheduleKindRaw
            self.start = start
            self.end = end
            self.timeZoneIdentifier = timeZoneIdentifier
            self.locationName = locationName
            self.people = people
            self.notes = notes
            self.packingItems = packingItems
            self.packedItemNames = packedItemNames
            self.reminders = reminders
            self.tasks = tasks
            self.emoji = emoji
            self.colorRaw = colorRaw
            self.isComplete = isComplete
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }

    @Model
    final class PreparationRoutine {
        @Attribute(.unique) var id: UUID
        var title: String
        var activityKind: String?
        var packingItems: [String]
        var handoffNote: String?
        var createdAt: Date
        var updatedAt: Date

        init(id: UUID, title: String, activityKind: String?, packingItems: [String], handoffNote: String?, createdAt: Date, updatedAt: Date) {
            self.id = id
            self.title = title
            self.activityKind = activityKind
            self.packingItems = packingItems
            self.handoffNote = handoffNote
            self.createdAt = createdAt
            self.updatedAt = updatedAt
        }
    }
}

/// The schema immediately before the full provider-neutral itinerary model.
/// It is intentionally a literal persistence shape, not a fixture built with
/// current `Trip` or `TripSegment` types.
private enum LegacyMinderTripSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { .init(2, 0, 0) }

    static var models: [any PersistentModel.Type] { [Trip.self, TripSegment.self, TripTravelSourceReference.self] }

    @Model
    final class Trip {
        @Attribute(.unique) var id: UUID
        var title: String
        var segmentIDs: [UUID]
        var createdAt: Date
        var updatedAt: Date
        var version: Int

        init(id: UUID, title: String, segmentIDs: [UUID], createdAt: Date, updatedAt: Date, version: Int) {
            self.id = id
            self.title = title
            self.segmentIDs = segmentIDs
            self.createdAt = createdAt
            self.updatedAt = updatedAt
            self.version = version
        }
    }

    @Model
    final class TripSegment {
        @Attribute(.unique) var id: UUID
        var tripID: UUID
        var kindRaw: String
        var title: String
        var dedupeIdentity: String
        var startInstant: Date
        var endInstant: Date
        var startTimeZoneIdentifier: String
        var endTimeZoneIdentifier: String
        var reviewedStartWallTime: String
        var reviewedEndWallTime: String
        var scheduleResolutionRaw: String
        var providerRaw: String?
        var flightNumber: String?
        var originAirportCode: String?
        var destinationAirportCode: String?
        var propertyName: String?
        var lodgingAddress: String?
        var lodgingPhone: String?
        var sourceReferenceIDs: [UUID]
        var attentionRaw: String?
        var createdAt: Date
        var updatedAt: Date
        var version: Int

        init(
            id: UUID, tripID: UUID, kindRaw: String, title: String, dedupeIdentity: String,
            startInstant: Date, endInstant: Date, startTimeZoneIdentifier: String, endTimeZoneIdentifier: String,
            reviewedStartWallTime: String, reviewedEndWallTime: String, scheduleResolutionRaw: String,
            providerRaw: String?, flightNumber: String?, originAirportCode: String?, destinationAirportCode: String?,
            propertyName: String?, lodgingAddress: String?, lodgingPhone: String?, sourceReferenceIDs: [UUID],
            attentionRaw: String?, createdAt: Date, updatedAt: Date, version: Int
        ) {
            self.id = id; self.tripID = tripID; self.kindRaw = kindRaw; self.title = title; self.dedupeIdentity = dedupeIdentity
            self.startInstant = startInstant; self.endInstant = endInstant; self.startTimeZoneIdentifier = startTimeZoneIdentifier; self.endTimeZoneIdentifier = endTimeZoneIdentifier
            self.reviewedStartWallTime = reviewedStartWallTime; self.reviewedEndWallTime = reviewedEndWallTime; self.scheduleResolutionRaw = scheduleResolutionRaw
            self.providerRaw = providerRaw; self.flightNumber = flightNumber; self.originAirportCode = originAirportCode; self.destinationAirportCode = destinationAirportCode
            self.propertyName = propertyName; self.lodgingAddress = lodgingAddress; self.lodgingPhone = lodgingPhone; self.sourceReferenceIDs = sourceReferenceIDs
            self.attentionRaw = attentionRaw; self.createdAt = createdAt; self.updatedAt = updatedAt; self.version = version
        }
    }

    @Model
    final class TripTravelSourceReference {
        @Attribute(.unique) var id: UUID
        var segmentID: UUID
        var providerRaw: String?
        var inputKindRaw: String
        var inputFingerprint: String
        var receivedAt: Date
        var reviewedAt: Date?
        var extractorVersion: String
        var retainedEvidenceFields: [String]
        var exactSharedHTTPSURLString: String?

        init(id: UUID, segmentID: UUID, providerRaw: String?, inputKindRaw: String, inputFingerprint: String, receivedAt: Date, reviewedAt: Date?, extractorVersion: String, retainedEvidenceFields: [String], exactSharedHTTPSURLString: String?) {
            self.id = id; self.segmentID = segmentID; self.providerRaw = providerRaw; self.inputKindRaw = inputKindRaw; self.inputFingerprint = inputFingerprint
            self.receivedAt = receivedAt; self.reviewedAt = reviewedAt; self.extractorVersion = extractorVersion; self.retainedEvidenceFields = retainedEvidenceFields; self.exactSharedHTTPSURLString = exactSharedHTTPSURLString
        }
    }
}

@MainActor
struct MinderSchemaMigrationTests {
    private let legacyActivityID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    private let legacyDate = Date(timeIntervalSince1970: 1_777_420_800)
    private let historicalTripID = UUID(uuidString: "a1111111-1111-1111-1111-111111111111")!
    private let historicalFlightID = UUID(uuidString: "a2222222-2222-2222-2222-222222222222")!
    private let historicalLodgingID = UUID(uuidString: "a3333333-3333-3333-3333-333333333333")!
    private let historicalFlightSourceID = UUID(uuidString: "a4444444-4444-4444-4444-444444444444")!
    private let historicalLodgingSourceID = UUID(uuidString: "a5555555-5555-5555-5555-555555555555")!

    @Test func v1FixtureMatchesTheStoredEntityAndPropertyNamesAtAc6e748() throws {
        let schema = Schema(versionedSchema: LegacyMinderSchemaV1.self)
        let actual = Dictionary(uniqueKeysWithValues: schema.entities.map { entity in
            (entity.name, Set(entity.properties.map(\.name)))
        })

        #expect(Set(actual.keys) == Set(Self.legacyProperties.keys))
        for (entity, properties) in Self.legacyProperties {
            #expect(actual[entity] == properties)
        }
    }

    @Test func ac6e748ShapeMigratesWithoutLosingLegacyDataAndAcceptsRoadmapModels() throws {
        let location = try temporaryStoreLocation()
        defer { try? FileManager.default.removeItem(at: location.directory) }

        try writeLegacyStore(at: location.store)

        let currentSchema = MinderModelContainer.currentSchema
        let configuration = ModelConfiguration(schema: currentSchema, url: location.store)
        let container = try MinderModelContainer.makePersistent(configuration: configuration)
        let context = ModelContext(container)

        let activity = try #require(
            try context.fetch(FetchDescriptor<MinderActivity>()).first { $0.id == legacyActivityID }
        )
        #expect(activity.title == "Legacy travel prep")
        #expect(activity.notes == ["Created before roadmap persistence"])
        #expect(activity.packedItemNames == ["Passport"])
        // The installed schema had no attention column. Nil is the deliberate
        // migration value and resolves to the product's legacy priority behavior.
        #expect(activity.attentionRaw == nil)
        #expect(activity.attention == .priority)

        let overlay = try #require(
            try context.fetch(FetchDescriptor<MinderOverlay>()).first { $0.occurrenceKey == "legacy-occurrence" }
        )
        #expect(overlay.detailText == "Meet at Terminal 1")
        #expect(overlay.localPeople == ["Nino"])
        #expect(overlay.packedItems == ["Passport"])
        // The installed schema also had no imported-attention override. Current
        // resolution therefore continues to use the selected Calendar role.
        #expect(overlay.attentionOverrideRaw == nil)
        #expect(overlay.attentionOverride == nil)

        #expect(try context.fetch(FetchDescriptor<ActivityAppearance>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<PreparationRoutine>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<LeaveAlertReceipt>()).count == 1)

        try insertCurrentRoadmapModels(in: context)

        #expect(try context.fetch(FetchDescriptor<Trip>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<TripSegment>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<TripTravelSourceReference>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewedCommandApplication>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<AssistantReviewAuditRecord>()).count == 1)
        #expect(try context.fetch(FetchDescriptor<TravelUpdateDecisionRecord>()).count == 1)
    }

    @Test func corruptStoreOpenThrowsWithoutDeletingOrRecreatingTheStore() throws {
        let location = try temporaryStoreLocation()
        defer { try? FileManager.default.removeItem(at: location.directory) }
        let corruptBytes = Data("not-a-swiftdata-store".utf8)
        try corruptBytes.write(to: location.store, options: .atomic)

        let schema = MinderModelContainer.currentSchema
        let configuration = ModelConfiguration(schema: schema, url: location.store)
        var observedError: Error?
        do {
            _ = try MinderModelContainer.makePersistent(configuration: configuration)
        } catch {
            observedError = error
        }

        #expect(observedError != nil)
        #expect(try Data(contentsOf: location.store) == corruptBytes)
    }

    @Test func preFullItineraryTripStorePreservesFlightLodgingAndSourcesWhileAddingGraphRecords() throws {
        let location = try temporaryStoreLocation()
        defer { try? FileManager.default.removeItem(at: location.directory) }
        try writeHistoricalTripStore(at: location.store)

        let configuration = ModelConfiguration(schema: MinderModelContainer.currentSchema, url: location.store)
        let container = try MinderModelContainer.makePersistent(configuration: configuration)
        let context = ModelContext(container)

        let trip = try #require(try context.fetch(FetchDescriptor<Trip>()).first { $0.id == historicalTripID })
        let legacySegments = try context.fetch(FetchDescriptor<TripSegment>()).filter { $0.tripID == historicalTripID }
        let segmentsByID = Dictionary(uniqueKeysWithValues: legacySegments.map { ($0.id, $0) })
        let flight = try #require(segmentsByID[historicalFlightID])
        let lodging = try #require(segmentsByID[historicalLodgingID])
        let flightStart = legacyDate.addingTimeInterval(86_400)
        let flightEnd = flightStart.addingTimeInterval(7_200)
        let checkIn = flightEnd.addingTimeInterval(3_600)
        let checkOut = checkIn.addingTimeInterval(2 * 86_400)
        #expect(trip.title == "Historical ORD to EWR")
        #expect(trip.segmentIDs == [historicalFlightID, historicalLodgingID])
        #expect(trip.createdAt == legacyDate)
        #expect(trip.updatedAt == legacyDate.addingTimeInterval(60))
        #expect(trip.version == 3)
        #expect(Set(legacySegments.map(\.id)) == [historicalFlightID, historicalLodgingID])
        #expect(flight.tripID == historicalTripID)
        #expect(flight.kindRaw == "flight")
        #expect(flight.title == "ORD to EWR")
        #expect(flight.dedupeIdentity == "flight|ua661|ord|ewr|2026-04-30|window-1")
        #expect(flight.startInstant == flightStart && flight.endInstant == flightEnd)
        #expect(flight.startTimeZoneIdentifier == "America/Chicago" && flight.endTimeZoneIdentifier == "America/New_York")
        #expect(flight.reviewedStartWallTime == "2026-04-30 09:00" && flight.reviewedEndWallTime == "2026-04-30 12:00")
        #expect(flight.scheduleResolutionRaw == "reviewed" && flight.providerRaw == "united")
        #expect(flight.flightNumber == "UA 661" && flight.originAirportCode == "ORD" && flight.destinationAirportCode == "EWR")
        #expect(flight.propertyName == nil && flight.lodgingAddress == nil && flight.lodgingPhone == nil)
        #expect(flight.sourceReferenceIDs == [historicalFlightSourceID])
        #expect(flight.attentionRaw == "priority" && flight.createdAt == legacyDate && flight.updatedAt == legacyDate && flight.version == 2)
        #expect(lodging.tripID == historicalTripID)
        #expect(lodging.kindRaw == "lodging")
        #expect(lodging.title == "Example Hotel")
        #expect(lodging.dedupeIdentity == "lodging|examplehotel|2026-04-30|window-2")
        #expect(lodging.startInstant == checkIn && lodging.endInstant == checkOut)
        #expect(lodging.startTimeZoneIdentifier == "America/New_York" && lodging.endTimeZoneIdentifier == "America/New_York")
        #expect(lodging.reviewedStartWallTime == "2026-04-30 15:00" && lodging.reviewedEndWallTime == "2026-05-02 11:00")
        #expect(lodging.scheduleResolutionRaw == "reviewed" && lodging.providerRaw == "hotel")
        #expect(lodging.flightNumber == nil && lodging.originAirportCode == nil && lodging.destinationAirportCode == nil)
        #expect(lodging.propertyName == "Example Hotel" && lodging.lodgingAddress == "1 Example Way" && lodging.lodgingPhone == "+1 555 0100")
        #expect(lodging.sourceReferenceIDs == [historicalLodgingSourceID])
        #expect(lodging.attentionRaw == "informational" && lodging.createdAt == legacyDate && lodging.updatedAt == legacyDate && lodging.version == 1)
        let sources = try context.fetch(FetchDescriptor<TripTravelSourceReference>()).filter { $0.segmentID == historicalFlightID || $0.segmentID == historicalLodgingID }
        let sourcesByID = Dictionary(uniqueKeysWithValues: sources.map { ($0.id, $0) })
        let flightSource = try #require(sourcesByID[historicalFlightSourceID])
        let lodgingSource = try #require(sourcesByID[historicalLodgingSourceID])
        #expect(flightSource.segmentID == historicalFlightID && flightSource.providerRaw == "united" && flightSource.inputKindRaw == "manualPaste")
        #expect(flightSource.inputFingerprint == "historical-flight-fingerprint" && flightSource.receivedAt == legacyDate && flightSource.reviewedAt == legacyDate)
        #expect(flightSource.extractorVersion == "manual-travel-v1" && flightSource.retainedEvidenceFields == ["carrier", "flightNumber", "schedule"])
        #expect(flightSource.exactSharedHTTPSURLString == "https://www.united.com/trips/historical")
        #expect(lodgingSource.segmentID == historicalLodgingID && lodgingSource.providerRaw == "hotel" && lodgingSource.inputKindRaw == "manualPaste")
        #expect(lodgingSource.inputFingerprint == "historical-lodging-fingerprint" && lodgingSource.receivedAt == legacyDate && lodgingSource.reviewedAt == legacyDate)
        #expect(lodgingSource.extractorVersion == "manual-travel-v1" && lodgingSource.retainedEvidenceFields == ["propertyName", "stayDates", "schedule"])
        #expect(lodgingSource.exactSharedHTTPSURLString == "https://example-hotel.invalid/reservation/historical")

        let graph = try TravelItinerarySegment(
            tripID: historicalTripID,
            kind: .groundTransfer,
            title: "Historical airport transfer",
            sortOrdinal: 2,
            occurrence: try .init(sourceID: "historical-share", sourceOccurrenceID: "transfer-1", version: "v1"),
            sourceEvidence: [try .init(id: "historical-transfer-evidence", sourceID: "historical-share", observedAt: legacyDate, version: "v1")],
            facts: [try .init(kind: .status, value: "scheduled", evidenceID: "historical-transfer-evidence")],
            moments: [
                try .init(kind: .pickup, instant: legacyDate, timeZoneIdentifier: "America/Chicago", evidenceID: "historical-transfer-evidence"),
                try .init(kind: .arrival, instant: legacyDate.addingTimeInterval(1_800), timeZoneIdentifier: "America/Chicago", evidenceID: "historical-transfer-evidence"),
            ]
        )
        _ = try TravelItineraryPersistenceStore.persist(graph, in: context, now: legacyDate)
        #expect(try context.fetch(FetchDescriptor<TravelItineraryPersistenceRecord>()).count == 1)
        #expect(Set(try context.fetch(FetchDescriptor<TripSegment>()).filter { $0.tripID == historicalTripID }.map(\.id)) == [historicalFlightID, historicalLodgingID])
    }

    private func writeLegacyStore(at storeURL: URL) throws {
        // Use the same unversioned Schema initializer as the released app.
        let schema = Schema(LegacyMinderSchemaV1.models)
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)

        context.insert(LegacyMinderSchemaV1.MinderActivity(
            id: legacyActivityID,
            title: "Legacy travel prep",
            scheduleKindRaw: "timed",
            start: legacyDate,
            end: legacyDate.addingTimeInterval(3_600),
            timeZoneIdentifier: "America/Chicago",
            locationName: "O'Hare",
            people: ["Nino"],
            notes: ["Created before roadmap persistence"],
            packingItems: ["Passport", "Charger"],
            packedItemNames: ["Passport"],
            reminders: ["Leave by 7"],
            tasks: ["Check in"],
            emoji: "✈️",
            colorRaw: "sky",
            isComplete: false,
            createdAt: legacyDate.addingTimeInterval(-86_400),
            updatedAt: legacyDate
        ))
        context.insert(LegacyMinderSchemaV1.MinderOverlay(
            occurrenceKey: "legacy-occurrence",
            detailText: "Meet at Terminal 1",
            localPeopleStorage: ["Nino"],
            localNotesStorage: ["Door 2"],
            localRemindersStorage: ["Bring ID"],
            localTasksStorage: ["Check bags"],
            localPackingItemsStorage: ["Passport"],
            packedItems: ["Passport"],
            updatedAt: legacyDate,
            calendarIdentifier: "calendar-1",
            sourceEventIdentifier: "event-1",
            occurrenceStart: legacyDate,
            sourceTitle: "Flight UA 661",
            sourceCalendarTitle: "Travel",
            reviewStateRaw: "linked"
        ))
        context.insert(LegacyMinderSchemaV1.ActivityAppearance(
            stableKey: "10:calendar-17:event-1",
            calendarIdentifier: "calendar-1",
            sourceEventIdentifier: "event-1",
            emoji: "✈️",
            colorRaw: "sky",
            updatedAt: legacyDate
        ))
        context.insert(LegacyMinderSchemaV1.PreparationRoutine(
            id: UUID(uuidString: "22222222-2222-2222-2222-222222222222")!,
            title: "Airport routine",
            activityKind: "travel",
            packingItems: ["Passport"],
            handoffNote: "Use the blue suitcase",
            createdAt: legacyDate,
            updatedAt: legacyDate
        ))
        context.insert(LegacyMinderSchemaV1.LeaveAlertReceipt(
            occurrenceKey: "legacy-occurrence",
            notificationIdentifier: "leave-alert",
            leaveBy: legacyDate.addingTimeInterval(-3_600),
            deliveryDate: legacyDate.addingTimeInterval(-4_500),
            travelSeconds: 2_700,
            estimateCalculatedAt: legacyDate.addingTimeInterval(-7_200),
            sourceStart: legacyDate,
            destinationFingerprint: "terminal-1",
            calendarIdentifier: "calendar-1",
            fingerprint: "legacy-fingerprint",
            updatedAt: legacyDate
        ))
        try context.save()
    }

    private func writeHistoricalTripStore(at storeURL: URL) throws {
        let schema = Schema(LegacyMinderTripSchemaV2.models)
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        let container = try ModelContainer(for: schema, configurations: [configuration])
        let context = ModelContext(container)
        let flightStart = legacyDate.addingTimeInterval(86_400)
        let flightEnd = flightStart.addingTimeInterval(7_200)
        let checkIn = flightEnd.addingTimeInterval(3_600)
        let checkOut = checkIn.addingTimeInterval(2 * 86_400)

        context.insert(LegacyMinderTripSchemaV2.Trip(
            id: historicalTripID,
            title: "Historical ORD to EWR",
            segmentIDs: [historicalFlightID, historicalLodgingID],
            createdAt: legacyDate,
            updatedAt: legacyDate.addingTimeInterval(60),
            version: 3
        ))
        context.insert(LegacyMinderTripSchemaV2.TripSegment(
            id: historicalFlightID, tripID: historicalTripID, kindRaw: "flight", title: "ORD to EWR",
            dedupeIdentity: "flight|ua661|ord|ewr|2026-04-30|window-1",
            startInstant: flightStart, endInstant: flightEnd,
            startTimeZoneIdentifier: "America/Chicago", endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-04-30 09:00", reviewedEndWallTime: "2026-04-30 12:00",
            scheduleResolutionRaw: "reviewed", providerRaw: "united", flightNumber: "UA 661",
            originAirportCode: "ORD", destinationAirportCode: "EWR", propertyName: nil, lodgingAddress: nil, lodgingPhone: nil,
            sourceReferenceIDs: [historicalFlightSourceID], attentionRaw: "priority", createdAt: legacyDate, updatedAt: legacyDate, version: 2
        ))
        context.insert(LegacyMinderTripSchemaV2.TripSegment(
            id: historicalLodgingID, tripID: historicalTripID, kindRaw: "lodging", title: "Example Hotel",
            dedupeIdentity: "lodging|examplehotel|2026-04-30|window-2",
            startInstant: checkIn, endInstant: checkOut,
            startTimeZoneIdentifier: "America/New_York", endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-04-30 15:00", reviewedEndWallTime: "2026-05-02 11:00",
            scheduleResolutionRaw: "reviewed", providerRaw: "hotel", flightNumber: nil,
            originAirportCode: nil, destinationAirportCode: nil, propertyName: "Example Hotel", lodgingAddress: "1 Example Way", lodgingPhone: "+1 555 0100",
            sourceReferenceIDs: [historicalLodgingSourceID], attentionRaw: "informational", createdAt: legacyDate, updatedAt: legacyDate, version: 1
        ))
        context.insert(LegacyMinderTripSchemaV2.TripTravelSourceReference(
            id: historicalFlightSourceID, segmentID: historicalFlightID, providerRaw: "united", inputKindRaw: "manualPaste",
            inputFingerprint: "historical-flight-fingerprint", receivedAt: legacyDate, reviewedAt: legacyDate,
            extractorVersion: "manual-travel-v1", retainedEvidenceFields: ["carrier", "flightNumber", "schedule"],
            exactSharedHTTPSURLString: "https://www.united.com/trips/historical"
        ))
        context.insert(LegacyMinderTripSchemaV2.TripTravelSourceReference(
            id: historicalLodgingSourceID, segmentID: historicalLodgingID, providerRaw: "hotel", inputKindRaw: "manualPaste",
            inputFingerprint: "historical-lodging-fingerprint", receivedAt: legacyDate, reviewedAt: legacyDate,
            extractorVersion: "manual-travel-v1", retainedEvidenceFields: ["propertyName", "stayDates", "schedule"],
            exactSharedHTTPSURLString: "https://example-hotel.invalid/reservation/historical"
        ))
        try context.save()
    }

    private func insertCurrentRoadmapModels(in context: ModelContext) throws {
        let review: ManualTravelIntakeReview
        switch ManualTravelIntakeReview.prepare(
            selectedText: "United Flight UA 661 ORD -> EWR",
            sourceURLText: "https://www.united.com/en/us/manageres/mytrips",
            selectedDay: legacyDate,
            now: legacyDate
        ) {
        case .ready(let prepared): review = prepared
        case .invalidSourceURL, .unsupported:
            Issue.record("Deterministic migration fixture did not produce a travel review")
            return
        }

        let tripDraft = try TripSegmentDraft(
            review: review,
            title: "Chicago to Newark",
            startInstant: legacyDate.addingTimeInterval(86_400),
            endInstant: legacyDate.addingTimeInterval(86_400 + 7_200),
            startTimeZoneIdentifier: "America/Chicago",
            endTimeZoneIdentifier: "America/New_York",
            reviewedStartWallTime: "2026-04-30 09:00",
            reviewedEndWallTime: "2026-04-30 12:00"
        )
        let tripIDs = TripPersistenceIDs(
            tripID: UUID(uuidString: "33333333-3333-3333-3333-333333333333")!,
            segmentID: UUID(uuidString: "44444444-4444-4444-4444-444444444444")!,
            sourceReferenceID: UUID(uuidString: "55555555-5555-5555-5555-555555555555")!
        )
        _ = try TripStore.createTrip(tripDraft, in: context, ids: tripIDs, now: legacyDate)

        let itinerarySegment = try TravelItinerarySegment(
            tripID: tripIDs.tripID,
            kind: .groundTransfer,
            title: "Legacy-trip airport transfer",
            sortOrdinal: 1,
            occurrence: try .init(sourceID: "reviewed-share", sourceOccurrenceID: "transfer-1", version: "v1"),
            sourceEvidence: [try .init(id: "transfer-evidence", sourceID: "reviewed-share", observedAt: legacyDate, version: "v1")],
            facts: [try .init(kind: .status, value: "scheduled", evidenceID: "transfer-evidence")],
            moments: [
                try .init(kind: .pickup, instant: legacyDate, timeZoneIdentifier: "America/Chicago", evidenceID: "transfer-evidence"),
                try .init(kind: .arrival, instant: legacyDate.addingTimeInterval(1_800), timeZoneIdentifier: "America/Chicago", evidenceID: "transfer-evidence"),
            ]
        )
        _ = try TravelItineraryPersistenceStore.persist(itinerarySegment, in: context, now: legacyDate)

        let requestID = UUID(uuidString: "66666666-6666-6666-6666-666666666666")!
        let proposalID = UUID(uuidString: "77777777-7777-7777-7777-777777777777")!
        context.insert(AssistantReviewedCommandApplication(
            requestID: requestID,
            proposalID: proposalID,
            minderActivityID: legacyActivityID
        ))
        context.insert(AssistantReviewAuditRecord(
            contractVersion: AssistantProposalContract.version,
            requestID: requestID,
            proposalID: proposalID,
            target: .minderActivity(legacyActivityID),
            task: .organizeNotes,
            includedFieldNames: [.notes],
            appliedFieldNames: [.notes],
            consentDecision: .consented,
            reviewOutcome: .saved,
            decidedAt: legacyDate,
            savedAt: legacyDate
        ))
        context.insert(TravelUpdateDecisionRecord(
            decisionIdentity: "migration-decision",
            proposalID: UUID(uuidString: "88888888-8888-8888-8888-888888888888")!,
            targetTripID: tripIDs.tripID,
            targetSegmentID: tripIDs.segmentID,
            targetSegmentVersion: 1,
            resultSegmentVersion: nil,
            sourceInputFingerprint: "one-way-fingerprint",
            dedupeIdentity: "flight|united|ua661|ord|ewr|2026-04-30",
            decision: .rejected,
            decidedAt: legacyDate
        ))
        try context.save()
    }

    private func temporaryStoreLocation() throws -> (directory: URL, store: URL) {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("MinderSchemaMigrationTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return (directory, directory.appendingPathComponent("Minder.store"))
    }

    private static let legacyProperties: [String: Set<String>] = [
        "MinderOverlay": [
            "occurrenceKey", "detailText", "localPeopleStorage", "localNotesStorage",
            "localRemindersStorage", "localTasksStorage", "localPackingItemsStorage",
            "packedItems", "isComplete", "updatedAt", "calendarIdentifier",
            "sourceEventIdentifier", "occurrenceStart", "sourceTitle",
            "sourceCalendarTitle", "reviewStateRaw", "reviewReasonRaw",
        ],
        "LeaveAlertReceipt": [
            "occurrenceKey", "notificationIdentifier", "leaveBy", "deliveryDate",
            "travelSeconds", "estimateCalculatedAt", "sourceStart",
            "destinationFingerprint", "calendarIdentifier", "fingerprint", "updatedAt",
        ],
        "ActivityAppearance": [
            "stableKey", "calendarIdentifier", "sourceEventIdentifier", "emoji", "colorRaw", "updatedAt",
        ],
        "MinderActivity": [
            "id", "title", "scheduleKindRaw", "start", "end", "timeZoneIdentifier",
            "locationName", "people", "notes", "packingItems", "packedItemNames",
            "reminders", "tasks", "emoji", "colorRaw", "isComplete", "createdAt", "updatedAt",
        ],
        "PreparationRoutine": [
            "id", "title", "activityKind", "packingItems", "handoffNote", "createdAt", "updatedAt",
        ],
    ]
}
