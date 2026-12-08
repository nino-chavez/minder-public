#if DEBUG
import Foundation

@MainActor
enum UITestFixtures {
    static let calendarIdentifier = "ui-test-family-calendar"
    static let unavailableCalendarIdentifier = "ui-test-removed-calendar"

    /// Distinct Minder-owned values for the exact Maya Gymnastics fixture. Calendar notes on
    /// that occurrence remain separate source facts and are deliberately not repeated here.
    static let importedDetailsDraft = ImportedMinderDetailsDraft(
        arrivalInstructions: "Use the side entrance by Studio B.",
        people: ["Maya", "Coach Renee"],
        localNotes: ["Bring the signed waiver."],
        reminders: ["Leave at 3:25 PM."],
        tasks: ["Check in at the front desk."]
    )

    static var importedDetailsActivity: ActivityOccurrence {
        PilotFixtures.activities.first {
            $0.id.calendarIdentifier == "synthetic-family"
                && $0.id.sourceEventIdentifier == "maya-gymnastics"
                && $0.id.occurrenceStart == PilotFixtures.now.addingTimeInterval(2_700)
        }!
    }

    static let travelGuidanceDuplicateCalendarActivity = ActivityOccurrence(
        id: ActivityIdentity(
            calendarIdentifier: "synthetic-travel",
            sourceEventIdentifier: "ua661-calendar",
            occurrenceStart: PilotFixtures.now.addingTimeInterval(15 * 60)
        ),
        childName: "Unassigned",
        emoji: "✈️",
        color: .lavender,
        title: "Flight UA 661 ORD to EWR",
        start: PilotFixtures.now.addingTimeInterval(15 * 60),
        end: PilotFixtures.now.addingTimeInterval(2 * 60 * 60 + 15 * 60),
        locationName: "O'Hare International Airport",
        locationAddress: "10000 W O'Hare Ave, Chicago, IL",
        packingItems: [],
        notes: [],
        sourceCalendarTitle: "Synthetic travel calendar",
        exactDestination: ExactDestination(
            name: "O'Hare International Airport",
            displayAddress: "10000 W O'Hare Ave, Chicago, IL",
            latitude: 41.9742,
            longitude: -87.9073
        )
    )

    private static let staleDetailStart = Calendar(identifier: .gregorian).date(
        bySettingHour: 10,
        minute: 30,
        second: 0,
        of: .now
    )!

    /// Same human event and exact time, but a replacement Calendar identifier.
    /// Minder may present it as one possible match; attachment still requires a tap.
    static let staleDetailSavedActivity = ActivityOccurrence(
        id: ActivityIdentity(
            calendarIdentifier: calendarIdentifier,
            sourceEventIdentifier: "ui-test-daily-scrum-old",
            occurrenceStart: staleDetailStart
        ),
        childName: "Unassigned",
        emoji: "📅",
        color: .lavender,
        title: "Team Daily Standup",
        start: staleDetailStart,
        end: staleDetailStart.addingTimeInterval(15 * 60),
        locationName: nil,
        locationAddress: nil,
        packingItems: [],
        notes: [],
        sourceCalendarTitle: "Minder Pilot Test"
    )

    static let staleDetailCurrentActivity = ActivityOccurrence(
        id: ActivityIdentity(
            calendarIdentifier: calendarIdentifier,
            sourceEventIdentifier: "ui-test-daily-scrum-current",
            occurrenceStart: staleDetailStart
        ),
        childName: "Unassigned",
        emoji: "📅",
        color: .lavender,
        title: "Team Daily Standup",
        start: staleDetailStart,
        end: staleDetailStart.addingTimeInterval(15 * 60),
        locationName: nil,
        locationAddress: nil,
        packingItems: [],
        notes: [],
        sourceCalendarTitle: "Minder Pilot Test"
    )

    static var missingActivity: ActivityOccurrence {
        let calendar = Calendar(identifier: .gregorian)
        let startOfToday = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: DateComponents(day: 1, hour: 15, minute: 45), to: startOfToday)!
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: calendarIdentifier,
                sourceEventIdentifier: "ui-test-missing-pickup",
                occurrenceStart: start
            ),
            childName: "Test child",
            emoji: "📅",
            color: .lavender,
            title: "Pilot pickup",
            start: start,
            end: start.addingTimeInterval(1_800),
            locationName: "Test school",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Minder Pilot Test"
        )
    }

    static var connectedActivity: ActivityOccurrence {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date.now
        let oneHour = calendar.date(byAdding: .hour, value: 1, to: now)!
        let startOfTomorrow = calendar.startOfDay(for: calendar.date(byAdding: .day, value: 1, to: now)!)
        let start: Date
        if oneHour < startOfTomorrow {
            start = oneHour
        } else if now.addingTimeInterval(5 * 60) < startOfTomorrow {
            start = now.addingTimeInterval(5 * 60)
        } else {
            start = oneHour
        }
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: calendarIdentifier,
                sourceEventIdentifier: "ui-test-connected-event",
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: "Test calendar appointment",
            start: start,
            end: start.addingTimeInterval(1_800),
            locationName: "Test location",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Minder Pilot Test"
        )
    }

    static func calendarModelIfRequested() -> CalendarSetupModel? {
        let arguments = ProcessInfo.processInfo.arguments
        if let trustedDayFixture = TrustedDayDebugRuntimeSeed.calendarFixtureIfRequested() {
            let defaults = UserDefaults(suiteName: "Minder.UITests.Calendar")!
            if arguments.contains("-resetPilotData") {
                defaults.removePersistentDomain(forName: "Minder.UITests.Calendar")
            }
            defaults.set(trustedDayFixture.selectedCalendarIDs.sorted(), forKey: CalendarSetupModel.selectionKey)
            defaults.set(
                Dictionary(uniqueKeysWithValues: trustedDayFixture.attentionRoles.map { id, role in
                    (id, role.rawValue)
                }),
                forKey: CalendarSetupModel.attentionRolesKey
            )
            return CalendarSetupModel(
                reader: UITestCalendarReader(
                    access: .fullAccess,
                    occurrences: trustedDayFixture.occurrences,
                    unavailableCalendarIDs: [],
                    calendarChoices: trustedDayFixture.calendarChoices
                ),
                defaults: defaults
            )
        }
        if let trustedDayFixture = TrustedDayUITestFixture.legacyCalendarFixtureIfRequested() {
            // This isolated UI-test suite only writes its Calendar selection to its own UserDefaults domain.
            // The exact same owned seed supplies its legacy Calendar facts and immutable projection.
            let defaults = UserDefaults(suiteName: "Minder.UITests.Calendar")!
            if arguments.contains("-resetPilotData") {
                defaults.removePersistentDomain(forName: "Minder.UITests.Calendar")
            }
            defaults.set(trustedDayFixture.selectedCalendarIDs.sorted(), forKey: CalendarSetupModel.selectionKey)
            defaults.set(
                Dictionary(uniqueKeysWithValues: trustedDayFixture.attentionRoles.map { id, role in
                    (id, role.rawValue)
                }),
                forKey: CalendarSetupModel.attentionRolesKey
            )
            return CalendarSetupModel(
                reader: UITestCalendarReader(
                    access: .fullAccess,
                    occurrences: trustedDayFixture.occurrences,
                    unavailableCalendarIDs: [],
                    calendarChoices: trustedDayFixture.calendarChoices
                ),
                defaults: defaults
            )
        }
        guard let flagIndex = arguments.firstIndex(of: "-uiTestCalendarFixture"),
              arguments.indices.contains(flagIndex + 1) else { return nil }

        let fixture = arguments[flagIndex + 1]
        let supported = [
            "no-access",
            "denied-access",
            "connected-empty",
            "connected-event",
            "missing-occurrence",
            "stale-detail-review",
            "unavailable-calendar",
        ]
        guard supported.contains(fixture) else { return nil }

        let defaults = UserDefaults(suiteName: "Minder.UITests.Calendar")!
        if arguments.contains("-resetPilotData") {
            defaults.removePersistentDomain(forName: "Minder.UITests.Calendar")
        }
        if fixture != "no-access", fixture != "denied-access",
           defaults.stringArray(forKey: CalendarSetupModel.selectionKey) == nil {
            let selectedCalendarIDs = fixture == "unavailable-calendar"
                ? [calendarIdentifier, unavailableCalendarIdentifier]
                : [calendarIdentifier]
            defaults.set(selectedCalendarIDs, forKey: CalendarSetupModel.selectionKey)
        }
        let occurrences: [ActivityOccurrence]
        switch fixture {
        case "connected-event", "unavailable-calendar":
            occurrences = [connectedActivity]
        case "stale-detail-review":
            occurrences = [staleDetailCurrentActivity]
        default:
            occurrences = []
        }
        let access: CalendarAccessState
        switch fixture {
        case "no-access":
            access = .notDetermined
        case "denied-access":
            access = .denied
        default:
            access = .fullAccess
        }
        let reader = UITestCalendarReader(
            access: access,
            occurrences: occurrences,
            unavailableCalendarIDs: fixture == "unavailable-calendar" ? [unavailableCalendarIdentifier] : [],
            calendarChoices: [CalendarChoice(
                id: calendarIdentifier,
                title: "Minder Pilot Test",
                sourceTitle: "Test source"
            )]
        )
        return CalendarSetupModel(reader: reader, defaults: defaults)
    }

    /// This stays in DEBUG-only launch arguments. It creates no App Group file and
    /// cannot appear in a normal calendar refresh or a release build.
    static func pendingShareEnvelopesIfRequested() -> [SharePendingDraftEnvelope]? {
        guard ProcessInfo.processInfo.arguments.contains("-uiTestPendingShareDraft") else { return nil }
        let context = ShareIntakeContext(localeIdentifier: "en_US", timeZoneIdentifier: "America/Chicago")
        guard let first = try? ShareIntakeParser.parse(
            .plainText(
                "School pickup\n2026-08-25 15:30\nLocation: North Gate\nNotes: Bring the blue backpack\nhttps://example.com/pickup"
            ),
            context: context
        ), let second = try? ShareIntakeParser.parse(
            .plainText("Dentist form\nTomorrow after school\nNotes: Bring insurance card"),
            context: context
        ) else { return nil }
        let createdAt = Date(timeIntervalSince1970: 1_787_313_600)
        return [
            SharePendingDraftEnvelope(
                id: UUID(uuidString: "49D58991-153A-4118-8CC8-B7A5E17F3941")!,
                version: SharePendingDraftEnvelope.currentVersion,
                createdAt: createdAt,
                expiresAt: .distantFuture,
                draft: first
            ),
            SharePendingDraftEnvelope(
                id: UUID(uuidString: "1C7493B8-F703-45A2-BE9F-7D76291531F0")!,
                version: SharePendingDraftEnvelope.currentVersion,
                createdAt: createdAt.addingTimeInterval(1),
                expiresAt: .distantFuture,
                draft: second
            ),
        ]
    }
}

@MainActor
private final class UITestCalendarReader: CalendarReading {
    let access: CalendarAccessState
    let occurrences: [ActivityOccurrence]
    let unavailableCalendarIDs: Set<String>
    let calendarChoices: [CalendarChoice]

    init(
        access: CalendarAccessState,
        occurrences: [ActivityOccurrence],
        unavailableCalendarIDs: Set<String>,
        calendarChoices: [CalendarChoice]
    ) {
        self.access = access
        self.occurrences = occurrences
        self.unavailableCalendarIDs = unavailableCalendarIDs
        self.calendarChoices = calendarChoices
    }

    func accessState() -> CalendarAccessState { access }

    func requestEventReadAccess() async throws -> CalendarAccessState { access }

    func availableCalendars() throws -> [CalendarChoice] {
        guard access == .fullAccess else { return [] }
        return calendarChoices
    }

    func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh {
        // The EventKit reader derives occurrences from raw event snapshots.
        // Supplying both keeps the trusted projection's source evidence on the
        // same path as production instead of an empty read.
        let rawEventSnapshots = occurrences.map { occurrence in
            CalendarEventSnapshot(
                calendarIdentifier: occurrence.id.calendarIdentifier,
                calendarTitle: occurrence.sourceCalendarTitle ?? "",
                calendarItemIdentifier: occurrence.id.sourceEventIdentifier,
                title: occurrence.title,
                start: occurrence.start,
                end: occurrence.end,
                originalOccurrenceStart: occurrence.id.occurrenceStart,
                location: occurrence.locationName,
                isAllDay: occurrence.isAllDay,
                isCanceled: occurrence.sourceStatus != .active
            )
        }
        return CalendarRefresh(
            fetchedAt: .now,
            eventStoreIdentifier: "ui-test-event-store",
            queriedInterval: interval,
            selectedCalendarIDs: selectedCalendarIDs,
            rawEventSnapshots: rawEventSnapshots,
            occurrences: occurrences,
            unavailableCalendarIDs: unavailableCalendarIDs.intersection(selectedCalendarIDs)
        )
    }
}
#endif
