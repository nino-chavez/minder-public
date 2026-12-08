//
//  MinderTests.swift
//  MinderTests
//
//  Created by Nino Chavez on 8/21/26.
//

import Testing
import SwiftData
import Foundation
@testable import Minder

struct MinderTests {

    @MainActor
    @Test func calendarSelectionIsExplicitPersistedAndLimitsRefresh() async throws {
        let suiteName = "MinderTests.calendar-selection.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let reader = FakeCalendarReader(access: .fullAccess)
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()
        #expect(model.connectedActivities.isEmpty)
        #expect(reader.lastSelectedCalendarIDs == nil)

        model.toggleCalendar("family-calendar")
        await model.saveSelectionAndRefresh()

        #expect(reader.lastSelectedCalendarIDs == ["family-calendar"])
        #expect(defaults.stringArray(forKey: "minder.selected-calendar-identifiers") == ["family-calendar"])
        #expect(model.isConnected)
    }

    @MainActor
    @Test func calendarAttentionRoleDefaultsToMyDayAndPersistsAcrossRelaunch() async throws {
        let suiteName = "MinderTests.calendar-attention-role.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["family-calendar"], forKey: CalendarSetupModel.selectionKey)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let occurrence = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "family-calendar",
                sourceEventIdentifier: "family-event",
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: "Family event",
            start: start,
            end: start.addingTimeInterval(1_800),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Family"
        )
        let reader = FakeCalendarReader(access: .fullAccess, occurrences: [occurrence])
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        #expect(model.attentionRole(for: "family-calendar") == .myDay)

        await model.saveSelectionAndRefresh(
            ["family-calendar"],
            attentionRoles: ["family-calendar": .reference]
        )

        #expect(model.connectedActivities.first?.sourceAttentionRole == .reference)
        #expect(
            defaults.dictionary(forKey: CalendarSetupModel.attentionRolesKey) as? [String: String]
                == ["family-calendar": CalendarAttentionRole.reference.rawValue]
        )

        let relaunched = CalendarSetupModel(reader: reader, defaults: defaults)
        await relaunched.prepare()

        #expect(relaunched.attentionRole(for: "family-calendar") == .reference)
        #expect(relaunched.connectedActivities.first?.sourceAttentionRole == .reference)
    }

    @MainActor
    @Test func deniedCalendarAccessKeepsConnectedDataOff() async throws {
        let suiteName = "MinderTests.calendar-denied.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let reader = FakeCalendarReader(access: .denied)
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()

        #expect(model.accessState == .denied)
        #expect(!model.isConnected)
        #expect(reader.lastSelectedCalendarIDs == nil)
    }

    @MainActor
    @Test func availableCalendarsAreGroupedByAccountSource() async throws {
        let suiteName = "MinderTests.calendar-groups.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let reader = FakeCalendarReader(
            access: .fullAccess,
            calendars: [
                CalendarChoice(id: "work", title: "Work", sourceID: "google-1", sourceTitle: "Google"),
                CalendarChoice(id: "family", title: "Family", sourceID: "icloud-1", sourceTitle: "iCloud"),
                CalendarChoice(id: "school", title: "School", sourceID: "google-1", sourceTitle: "Google"),
                CalendarChoice(id: "shared", title: "Shared", sourceID: "google-2", sourceTitle: "Google")
            ]
        )
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()

        #expect(model.availableCalendarGroups.map(\.title) == ["Google", "Google", "iCloud"])
        #expect(model.availableCalendarGroups[0].calendars.map(\.title) == ["School", "Work"])
        #expect(model.availableCalendarGroups[1].calendars.map(\.title) == ["Shared"])
    }

    @MainActor
    @Test func unavailableSelectedCalendarFallsBackWithoutDiscardingSelection() async throws {
        let suiteName = "MinderTests.calendar-unavailable.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(["removed-calendar"], forKey: "minder.selected-calendar-identifiers")
        let reader = FakeCalendarReader(
            access: .fullAccess,
            calendars: [],
            unavailableCalendarIDs: ["removed-calendar"]
        )
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()

        #expect(model.hasCompletedConnectedRefresh)
        #expect(!model.isConnected)
        #expect(model.unavailableCalendarIDs == ["removed-calendar"])
        #expect(model.selectedCalendarIDs == ["removed-calendar"])
    }

    @MainActor
    @Test func unavailableCalendarCanBeRemovedWithoutChangingLiveSelections() async throws {
        let suiteName = "MinderTests.calendar-remove-unavailable.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(
            ["family-calendar", "removed-calendar"],
            forKey: CalendarSetupModel.selectionKey
        )
        let reader = FakeCalendarReader(
            access: .fullAccess,
            unavailableCalendarIDs: ["removed-calendar"]
        )
        let model = CalendarSetupModel(reader: reader, defaults: defaults)

        await model.prepare()
        #expect(model.unavailableCalendarIDs == ["removed-calendar"])

        let liveSelection = model.selectedCalendarIDs.subtracting(model.unavailableCalendarIDs)
        await model.saveSelectionAndRefresh(liveSelection)

        #expect(model.selectedCalendarIDs == ["family-calendar"])
        #expect(model.unavailableCalendarIDs.isEmpty)
        #expect(reader.lastSelectedCalendarIDs == ["family-calendar"])
        #expect(defaults.stringArray(forKey: CalendarSetupModel.selectionKey) == ["family-calendar"])
    }

    @Test func calendarMapperUsesOriginalOccurrenceForMovedRecurringEvent() async throws {
        let original = Date(timeIntervalSince1970: 1_800_000_000)
        let moved = original.addingTimeInterval(3_600)
        let snapshot = CalendarEventSnapshot(
            calendarIdentifier: "family-calendar",
            calendarTitle: "Henderson family",
            calendarItemIdentifier: "recurring-soccer",
            title: "Soccer practice",
            start: moved,
            end: moved.addingTimeInterval(3_600),
            originalOccurrenceStart: original,
            location: "Field 4",
            isAllDay: false,
            isCanceled: false
        )

        let occurrence = CalendarOccurrenceMapper.occurrence(from: snapshot)

        #expect(occurrence.id.calendarIdentifier == "family-calendar")
        #expect(occurrence.id.sourceEventIdentifier == "recurring-soccer")
        #expect(occurrence.id.occurrenceStart == original)
        #expect(occurrence.start == moved)
        #expect(occurrence.sourceCalendarTitle == "Henderson family")
    }

    @Test func sameTitleAndTimeNeverCreateTheSameCalendarIdentity() async throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let first = CalendarOccurrenceMapper.occurrence(from: CalendarEventSnapshot(
            calendarIdentifier: "family-calendar",
            calendarTitle: "Family",
            calendarItemIdentifier: "event-a",
            title: "Pickup",
            start: start,
            end: start.addingTimeInterval(900),
            originalOccurrenceStart: nil,
            location: "School",
            isAllDay: false,
            isCanceled: false
        ))
        let second = CalendarOccurrenceMapper.occurrence(from: CalendarEventSnapshot(
            calendarIdentifier: "family-calendar",
            calendarTitle: "Family",
            calendarItemIdentifier: "event-b",
            title: "Pickup",
            start: start,
            end: start.addingTimeInterval(900),
            originalOccurrenceStart: nil,
            location: "School",
            isAllDay: false,
            isCanceled: false
        ))

        #expect(first.id != second.id)
        #expect(first.id.occurrenceKey != second.id.occurrenceKey)
    }

    @Test func canceledAndAllDaySourceStatesArePreserved() async throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let occurrence = CalendarOccurrenceMapper.occurrence(from: CalendarEventSnapshot(
            calendarIdentifier: "family-calendar",
            calendarTitle: "Family",
            calendarItemIdentifier: "all-day",
            title: "School closed",
            start: start,
            end: start.addingTimeInterval(86_400),
            originalOccurrenceStart: nil,
            location: nil,
            isAllDay: true,
            isCanceled: true
        ))

        #expect(occurrence.isAllDay)
        #expect(occurrence.sourceStatus == .canceled)
    }

    @Test func missingOccurrenceIsReviewedOnlyInsideTheQueriedInterval() {
        let activity = PilotFixtures.activities[0]
        let snapshot = overlaySnapshot(for: activity)
        let inside = DateInterval(
            start: activity.start.addingTimeInterval(-3_600),
            end: activity.start.addingTimeInterval(3_600)
        )
        let outside = DateInterval(
            start: activity.start.addingTimeInterval(86_400),
            end: activity.start.addingTimeInterval(172_800)
        )

        let insideCandidates = OverlayReviewClassifier.candidates(
            overlays: [snapshot],
            occurrences: [],
            selectedCalendarIDs: [activity.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: inside
        )
        let outsideCandidates = OverlayReviewClassifier.candidates(
            overlays: [snapshot],
            occurrences: [],
            selectedCalendarIDs: [activity.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: outside
        )

        #expect(insideCandidates.map(\.reason) == [.missingOccurrence])
        #expect(outsideCandidates.isEmpty)
    }

    @Test func canceledExactOccurrenceNeedsReviewWhileMovedOccurrenceStaysLinked() {
        let activity = PilotFixtures.activities[0]
        let snapshot = overlaySnapshot(for: activity)
        var canceled = activity
        canceled.sourceStatus = .canceled
        var moved = activity
        moved = ActivityOccurrence(
            id: activity.id,
            childName: activity.childName,
            emoji: activity.emoji,
            color: activity.color,
            title: activity.title,
            start: activity.start.addingTimeInterval(3_600),
            end: activity.end.addingTimeInterval(3_600),
            locationName: activity.locationName,
            locationAddress: activity.locationAddress,
            packingItems: activity.packingItems,
            notes: activity.notes,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            isAllDay: activity.isAllDay,
            sourceStatus: .active
        )
        let interval = DateInterval(
            start: activity.start.addingTimeInterval(-3_600),
            end: activity.start.addingTimeInterval(7_200)
        )

        let canceledCandidates = OverlayReviewClassifier.candidates(
            overlays: [snapshot],
            occurrences: [canceled],
            selectedCalendarIDs: [activity.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: interval
        )
        let movedCandidates = OverlayReviewClassifier.candidates(
            overlays: [snapshot],
            occurrences: [moved],
            selectedCalendarIDs: [activity.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: interval
        )

        #expect(canceledCandidates.map(\.reason) == [.canceledOccurrence])
        #expect(movedCandidates.isEmpty)
    }

    @Test func exactOccurrenceIsNeverPresentedAsAPossibleMatch() {
        let activity = PilotFixtures.activities[0]
        let candidates = OverlayReviewClassifier.candidates(
            overlays: [overlaySnapshot(for: activity)],
            occurrences: [activity],
            selectedCalendarIDs: [activity.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: activity.start.addingTimeInterval(-60), end: activity.end)
        )

        #expect(candidates.isEmpty)
    }

    @Test func uniqueSameCalendarNormalizedTitleAndAdjacentSecondIsAPossibleMatch() throws {
        let stale = PilotFixtures.activities[0]
        let current = activity(
            from: stale,
            sourceEventIdentifier: "replaced-event-id",
            title: "  GYMNASTICS  ",
            start: stale.id.occurrenceStart.addingTimeInterval(OverlayReviewClassifier.possibleMatchTimeTolerance)
        )
        let candidates = OverlayReviewClassifier.candidates(
            overlays: [overlaySnapshot(for: stale)],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        )
        let candidate = try #require(candidates.first)

        #expect(candidate.reason == .missingOccurrence)
        #expect(candidate.possibleMatch == current)
        #expect(OverlayReviewClassifier.uniqueReviewCandidate(forPossibleMatch: current, in: candidates) == candidate)
    }

    @Test func wrongCalendarTitleOrTimeDoNotProducePossibleMatches() throws {
        let stale = PilotFixtures.activities[0]
        let wrongCalendar = activity(from: stale, sourceEventIdentifier: "other-calendar", calendarIdentifier: "other-calendar")
        let wrongTitle = activity(from: stale, sourceEventIdentifier: "renamed", title: "Different activity")
        let outsideWindow = activity(
            from: stale,
            sourceEventIdentifier: "moved-later",
            start: stale.id.occurrenceStart.addingTimeInterval(OverlayReviewClassifier.possibleMatchTimeTolerance + 1)
        )

        for occurrence in [wrongCalendar, wrongTitle, outsideWindow] {
            let candidates = OverlayReviewClassifier.candidates(
                overlays: [overlaySnapshot(for: stale)],
                occurrences: [occurrence],
                selectedCalendarIDs: [stale.id.calendarIdentifier],
                unavailableCalendarIDs: [],
                queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
            )
            #expect(try #require(candidates.first).possibleMatch == nil)
        }
    }

    @Test func multiplePlausibleOccurrencesDoNotProducePossibleMatch() throws {
        let stale = PilotFixtures.activities[0]
        let first = activity(from: stale, sourceEventIdentifier: "replacement-a")
        let second = activity(
            from: stale,
            sourceEventIdentifier: "replacement-b",
            start: stale.id.occurrenceStart.addingTimeInterval(OverlayReviewClassifier.possibleMatchTimeTolerance)
        )
        let candidates = OverlayReviewClassifier.candidates(
            overlays: [overlaySnapshot(for: stale)],
            occurrences: [first, second],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        )

        #expect(try #require(candidates.first).possibleMatch == nil)
    }

    @Test func unrelatedUnmatchedOverlaysKeepTheirExistingReviewPresentation() throws {
        let stale = PilotFixtures.activities[0]
        let unrelated = activity(
            from: stale,
            sourceEventIdentifier: "unrelated-event",
            title: "Dentist",
            start: stale.id.occurrenceStart.addingTimeInterval(86_400)
        )
        let current = activity(from: stale, sourceEventIdentifier: "replaced-event-id")
        let interval = DateInterval(start: stale.start.addingTimeInterval(-60), end: unrelated.end.addingTimeInterval(60))
        let candidates = OverlayReviewClassifier.candidates(
            overlays: [overlaySnapshot(for: stale), overlaySnapshot(for: unrelated)],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: interval
        )

        let staleCandidate = try #require(candidates.first { $0.snapshot.occurrenceKey == stale.id.occurrenceKey })
        let unrelatedCandidate = try #require(candidates.first { $0.snapshot.occurrenceKey == unrelated.id.occurrenceKey })
        #expect(staleCandidate.possibleMatch == current)
        #expect(unrelatedCandidate.reason == .missingOccurrence)
        #expect(unrelatedCandidate.possibleMatch == nil)
    }

    @Test @MainActor func explicitReattachmentPreservesCompleteOverlayAndSupportsSafeUndo() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let stale = PilotFixtures.activities[0]
        let current = activity(from: stale, sourceEventIdentifier: "replaced-event-id")
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(
                arrivalInstructions: "Use the east entrance.",
                people: ["Maya", "Coach Kim"],
                localNotes: ["Bring the signed form."],
                reminders: ["Leave at 3:15."],
                tasks: ["Text the caregiver."]
            ),
            for: stale,
            in: context
        )
        _ = try MinderOverlayStore.setPackedItems(["Leotard"], for: stale, in: context)
        _ = try MinderOverlayStore.setCompletion(true, for: stale, in: context)
        _ = try MinderOverlayStore.setAttention(.hiddenToday, for: stale, in: context)
        let source = try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        source.localPackingItems = ["Water bottle"]
        try context.save()
        let original = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context)))
        let candidate = try #require(OverlayReviewClassifier.candidates(
            overlays: [original],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        ).first)

        let reattachment = try MinderOverlayStore.attachReviewedOverlay(
            candidate,
            to: current,
            currentOccurrences: [current],
            in: context,
            now: stale.start
        )
        let attached = try #require(try MinderOverlayStore.overlay(for: current.id, in: context))

        #expect(reattachment.previousOverlay == original)
        #expect(try MinderOverlayStore.overlay(for: stale.id, in: context) == nil)
        #expect(attached.detailText == original.detailText)
        #expect(attached.localPeople == original.localPeople)
        #expect(attached.localNotes == original.localNotes)
        #expect(attached.localReminders == original.localReminders)
        #expect(attached.localTasks == original.localTasks)
        #expect(attached.localPackingItems == original.localPackingItems)
        #expect(attached.packedItems == original.packedItems)
        #expect(attached.isComplete == original.isComplete)
        #expect(attached.attentionOverride == original.attentionOverride)
        #expect(attached.reviewState == .linked)
        #expect(attached.reviewReason == nil)

        try MinderOverlayStore.undoReattachment(reattachment, in: context)
        let restored = try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        #expect(MinderOverlayStore.snapshot(of: restored) == original)
        #expect(try MinderOverlayStore.overlay(for: current.id, in: context) == nil)
    }

    @Test @MainActor func reattachmentConflictLeavesBothExistingOverlaysUntouched() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let stale = PilotFixtures.activities[0]
        let current = activity(from: stale, sourceEventIdentifier: "replaced-event-id")
        _ = try MinderOverlayStore.saveLocalDetails(.init(localNotes: ["Keep stale detail"]), for: stale, in: context)
        _ = try MinderOverlayStore.saveLocalDetails(.init(localNotes: ["Keep current detail"]), for: current, in: context)
        let sourceBefore = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context)))
        let destinationBefore = MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: current.id, in: context)))
        let candidate = try #require(OverlayReviewClassifier.candidates(
            overlays: [sourceBefore, destinationBefore],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        ).first)

        #expect(throws: MinderOverlayStore.Error.attachmentDestinationAlreadyHasOverlay) {
            try MinderOverlayStore.attachReviewedOverlay(
                candidate,
                to: current,
                currentOccurrences: [current],
                in: context
            )
        }
        #expect(MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))) == sourceBefore)
        #expect(MinderOverlayStore.snapshot(of: try #require(try MinderOverlayStore.overlay(for: current.id, in: context))) == destinationBefore)
    }

    @Test @MainActor func reattachmentRefusesWhenReviewedSourceWasDeleted() throws {
        let fixture = try reviewedReattachmentFixture()
        _ = try MinderOverlayStore.removeSnapshot(
            occurrenceKey: fixture.stale.id.occurrenceKey,
            in: fixture.context
        )

        #expect(throws: MinderOverlayStore.Error.attachmentSourceMissing) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.current],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentRefusesWhenReviewedSourceChanged() throws {
        let fixture = try reviewedReattachmentFixture()
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Changed after review"]),
            for: fixture.stale,
            in: fixture.context
        )

        #expect(throws: MinderOverlayStore.Error.attachmentSourceChanged) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.current],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentRefusesWhenExactSourceOccurrenceReturned() throws {
        let fixture = try reviewedReattachmentFixture()

        #expect(throws: MinderOverlayStore.Error.attachmentSourceOccurrenceNoLongerMissing) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.stale, fixture.current],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) != nil)
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentRefusesWhenReviewedDestinationDisappeared() throws {
        let fixture = try reviewedReattachmentFixture()

        #expect(throws: MinderOverlayStore.Error.attachmentDestinationMissing) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) != nil)
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentRefusesWhenReviewedDestinationChanged() throws {
        let fixture = try reviewedReattachmentFixture()
        var changedDestination = fixture.current
        changedDestination.sourceCalendarTitle = "Updated family calendar"

        #expect(throws: MinderOverlayStore.Error.attachmentDestinationChanged) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [changedDestination],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) != nil)
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentRefusesWhenDestinationOverlayChanged() throws {
        let fixture = try reviewedReattachmentFixture()
        _ = try MinderOverlayStore.setAttention(.hiddenToday, for: fixture.current, in: fixture.context)

        #expect(throws: MinderOverlayStore.Error.attachmentDestinationOverlayChanged) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.current],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) != nil)
        #expect(try #require(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context)).attentionOverride == .hiddenToday)
    }

    @Test @MainActor func reattachmentRefusesWhenAnotherPossibleDestinationAppeared() throws {
        let fixture = try reviewedReattachmentFixture()
        let competingDestination = activity(
            from: fixture.stale,
            sourceEventIdentifier: "competing-replacement",
            start: fixture.stale.id.occurrenceStart.addingTimeInterval(OverlayReviewClassifier.possibleMatchTimeTolerance)
        )

        #expect(throws: MinderOverlayStore.Error.attachmentNoLongerUniquePossibleMatch) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.current, competingDestination],
                in: fixture.context
            )
        }
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) != nil)
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentPreservesAttentionOnlyDestinationAndUndoRestoresBothOverlays() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let stale = PilotFixtures.activities[0]
        let current = activity(from: stale, sourceEventIdentifier: "replaced-event-id")
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Bring the daily status notes."], tasks: ["Share blockers."]),
            for: stale,
            in: context
        )
        _ = try MinderOverlayStore.setAttention(.hiddenToday, for: current, in: context)
        let sourceBefore = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        )
        let destinationBefore = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: current.id, in: context))
        )
        let candidate = try #require(OverlayReviewClassifier.candidates(
            overlays: [sourceBefore, destinationBefore],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        ).first)

        let receipt = try MinderOverlayStore.attachReviewedOverlay(
            candidate,
            to: current,
            currentOccurrences: [current],
            in: context,
            now: stale.start
        )
        let attached = try #require(try MinderOverlayStore.overlay(for: current.id, in: context))

        #expect(receipt.previousDestination == destinationBefore)
        #expect(attached.localNotes == sourceBefore.localNotes)
        #expect(attached.localTasks == sourceBefore.localTasks)
        #expect(attached.attentionOverride == .hiddenToday)
        #expect(try MinderOverlayStore.overlay(for: stale.id, in: context) == nil)

        try MinderOverlayStore.undoReattachment(receipt, in: context)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        ) == sourceBefore)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: current.id, in: context))
        ) == destinationBefore)
    }

    @Test @MainActor func reattachmentUndoRefusesToOverwriteNewerDestinationChanges() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let stale = PilotFixtures.activities[0]
        let current = activity(from: stale, sourceEventIdentifier: "replaced-event-id")
        _ = try MinderOverlayStore.saveLocalDetails(.init(localNotes: ["Original note"]), for: stale, in: context)
        let source = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        )
        let candidate = try #require(OverlayReviewClassifier.candidates(
            overlays: [source],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(start: stale.start.addingTimeInterval(-60), end: stale.end.addingTimeInterval(60))
        ).first)
        let receipt = try MinderOverlayStore.attachReviewedOverlay(
            candidate,
            to: current,
            currentOccurrences: [current],
            in: context
        )
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Newer reviewed note"]),
            for: current,
            in: context,
            now: .now.addingTimeInterval(1)
        )

        #expect(throws: MinderOverlayStore.Error.attachmentUndoNoLongerSafe) {
            try MinderOverlayStore.undoReattachment(receipt, in: context)
        }
        #expect(try MinderOverlayStore.overlay(for: stale.id, in: context) == nil)
        #expect(try #require(try MinderOverlayStore.overlay(for: current.id, in: context)).localNotes == ["Newer reviewed note"])
    }

    @Test @MainActor func reattachmentSaveFailureRollsBackSourceDeletionAndDestinationInsertion() throws {
        let fixture = try reviewedReattachmentFixture()
        let sourceBefore = fixture.candidate.snapshot

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.attachReviewedOverlay(
                fixture.candidate,
                to: fixture.current,
                currentOccurrences: [fixture.current],
                in: fixture.context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!fixture.context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context))
        ) == sourceBefore)
        #expect(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context) == nil)
    }

    @Test @MainActor func reattachmentUndoSaveFailureRollsBackSourceInsertionAndDestinationDeletion() throws {
        let fixture = try reviewedReattachmentFixture()
        let receipt = try MinderOverlayStore.attachReviewedOverlay(
            fixture.candidate,
            to: fixture.current,
            currentOccurrences: [fixture.current],
            in: fixture.context
        )
        let destinationBefore = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.undoReattachment(
                receipt,
                in: fixture.context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!fixture.context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: fixture.stale.id, in: fixture.context) == nil)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: fixture.current.id, in: fixture.context))
        ) == destinationBefore)
    }

    @Test @MainActor func removeSnapshotSaveFailureRollsBackDeletion() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let beforeRemoval = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.removeSnapshotWithReceipt(
                occurrenceKey: activity.id.occurrenceKey,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == beforeRemoval)
    }

    @Test @MainActor func keepAsNoteReceiptCapturesExactSavedAndRemovedStates() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let original = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )
        let keptAt = activity.start.addingTimeInterval(60)

        let keepReceipt = try #require(try MinderOverlayStore.keepAsNoteWithReceipt(
            occurrenceKey: activity.id.occurrenceKey,
            reason: .missingOccurrence,
            in: context,
            now: keptAt
        ))

        #expect(keepReceipt.previous == original)
        #expect(keepReceipt.current?.reviewState == .keptAsNote)
        #expect(keepReceipt.current?.reviewReason == .missingOccurrence)
        #expect(keepReceipt.current?.updatedAt == keptAt)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == keepReceipt.current)

        let removeReceipt = try #require(try MinderOverlayStore.removeSnapshotWithReceipt(
            occurrenceKey: activity.id.occurrenceKey,
            in: context
        ))

        #expect(removeReceipt.previous == keepReceipt.current)
        #expect(removeReceipt.current == nil)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func keepAsNoteSaveFailureRollsBackBeforeAnUnrelatedLaterSave() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let unrelated = PilotFixtures.activities[1]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let original = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.keepAsNoteWithReceipt(
                occurrenceKey: activity.id.occurrenceKey,
                reason: .missingOccurrence,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Unrelated later save"]),
            for: unrelated,
            in: context,
            now: unrelated.start
        )

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == original)
        #expect(try MinderOverlayStore.overlay(for: unrelated.id, in: context)?.localNotes == ["Unrelated later save"])
    }

    @Test @MainActor func restoreSaveFailureRollsBackNewInsertion() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let snapshot = overlaySnapshot(for: activity)

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.restore(
                snapshot,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func restoreSaveFailureRollsBackExistingOverlayMutation() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let original = try MinderOverlayStore.save(
            detailText: "Original local detail",
            for: activity,
            in: context
        )
        let snapshotToRestore = MinderOverlayStore.snapshot(of: original)
        _ = try MinderOverlayStore.save(
            detailText: "Newer local detail",
            for: activity,
            in: context
        )
        let beforeRestore = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.restore(
                snapshotToRestore,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == beforeRestore)
    }

    @Test @MainActor func packingSaveFailureRollsBackNewOverlayInsertion() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setPackedItemsWithReceipt(
                ["Leotard"],
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func packingSaveFailureRollsBackExistingOverlayMutation() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let beforePacking = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setPackedItemsWithReceipt(
                ["Leotard"],
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == beforePacking)
    }

    @Test @MainActor func completionSaveFailureRollsBackNewOverlayInsertion() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setCompletionWithReceipt(
                true,
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func completionSaveFailureRollsBackExistingOverlayMutation() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let beforeCompletion = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setCompletionWithReceipt(
                true,
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == beforeCompletion)
    }

    @Test @MainActor func keepAndRemoveUndoRestoreTheCompleteOverlaySnapshot() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let overlay = try MinderOverlayStore.save(
            detailText: "Use the east entrance — ring twice.",
            for: activity,
            in: context
        )
        overlay.packedItems = ["Leotard", "Water bottle"]
        overlay.isComplete = true
        try context.save()
        let original = MinderOverlayStore.snapshot(of: overlay)

        let keepResult = try MinderOverlayStore.keepAsNote(
            occurrenceKey: activity.id.occurrenceKey,
            reason: .missingOccurrence,
            in: context
        )
        let beforeKeep = try #require(keepResult)
        #expect(beforeKeep == original)
        let keptOverlay = try MinderOverlayStore.overlay(for: activity.id, in: context)
        #expect(keptOverlay?.reviewState == .keptAsNote)

        try MinderOverlayStore.restore(beforeKeep, in: context)
        let restoredAfterKeep = try MinderOverlayStore.overlay(for: activity.id, in: context)
        let requiredAfterKeep = try #require(restoredAfterKeep)
        #expect(MinderOverlayStore.snapshot(of: requiredAfterKeep) == original)

        let removeResult = try MinderOverlayStore.removeSnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            in: context
        )
        let removed = try #require(removeResult)
        #expect(removed == original)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)

        try MinderOverlayStore.restore(removed, in: context)
        let restoredAfterRemove = try MinderOverlayStore.overlay(for: activity.id, in: context)
        let requiredAfterRemove = try #require(restoredAfterRemove)
        #expect(MinderOverlayStore.snapshot(of: requiredAfterRemove) == original)
    }
    @Test func activityIdentityIncludesTheDatedOccurrence() {
        let activity = PilotFixtures.activities[0]

        #expect(activity.id.calendarIdentifier == "synthetic-family")
        #expect(activity.id.sourceEventIdentifier == "maya-gymnastics")
        #expect(activity.id.occurrenceStart == activity.start)
    }

    @Test func pilotActivitiesHaveExactMapDestinations() {
        #expect(PilotFixtures.activities.allSatisfy { activity in
            activity.locationName?.isEmpty == false && activity.locationAddress?.isEmpty == false
        })
    }

    @Test func sourceIdentityDoesNotDependOnDisplayTitle() {
        let activity = PilotFixtures.activities[0]
        let renamed = ActivityOccurrence(
            id: activity.id,
            childName: activity.childName,
            emoji: activity.emoji,
            color: activity.color,
            title: "Renamed by parent",
            start: activity.start,
            end: activity.end,
            locationName: activity.locationName,
            locationAddress: activity.locationAddress,
            packingItems: activity.packingItems,
            notes: activity.notes
        )

        #expect(activity.id == renamed.id)
        #expect(activity.title != renamed.title)
    }

    @Test func occurrenceKeyIncludesTheExactDatedOccurrence() {
        let first = PilotFixtures.activities[0].id
        let repeated = ActivityIdentity(
            calendarIdentifier: first.calendarIdentifier,
            sourceEventIdentifier: first.sourceEventIdentifier,
            occurrenceStart: first.occurrenceStart.addingTimeInterval(86_400)
        )

        #expect(first.occurrenceKey != repeated.occurrenceKey)
    }

    @Test @MainActor func reviewedTextIsSavedExactlyToOneOccurrence() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let identity = PilotFixtures.activities[0].id
        let reviewed = "Use the east entrance by 3:30 PM"

        try MinderOverlayStore.save(detailText: reviewed, for: identity, in: context)
        let fetched = try MinderOverlayStore.overlay(for: identity, in: context)
        let stored = try #require(fetched)

        #expect(stored.detailText == reviewed)
        #expect(stored.occurrenceKey == identity.occurrenceKey)
    }

    @Test @MainActor func importedCompletionPersistsWithExactSourceIdentityAndCanBeRestored() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        let previous = try MinderOverlayStore.setCompletion(true, for: activity, in: context)
        #expect(previous == nil)
        let fetchedCompletion = try MinderOverlayStore.overlay(for: activity.id, in: context)
        let completed = try #require(fetchedCompletion)
        #expect(completed.isComplete)
        #expect(completed.calendarIdentifier == activity.id.calendarIdentifier)
        #expect(completed.sourceEventIdentifier == activity.id.sourceEventIdentifier)
        #expect(completed.occurrenceStart == activity.id.occurrenceStart)

        let clearingSnapshot = try MinderOverlayStore.setCompletion(false, for: activity, in: context)
        let beforeClearing = try #require(clearingSnapshot)
        #expect(beforeClearing.isComplete)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.isComplete == false)

        try MinderOverlayStore.restore(beforeClearing, in: context)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.isComplete == true)
    }

    @Test @MainActor func packingAndCompletionReceiptsReturnExactSavedSnapshots() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let packingDate = activity.start
        let completionDate = activity.start.addingTimeInterval(30)

        let packingReceipt = try MinderOverlayStore.togglePackedItemWithReceipt(
            "Leotard",
            for: activity,
            in: context,
            now: packingDate
        )

        #expect(packingReceipt.previous == nil)
        #expect(packingReceipt.current.occurrenceKey == activity.id.occurrenceKey)
        #expect(packingReceipt.current.packedItems == ["Leotard"])
        #expect(packingReceipt.current.updatedAt == packingDate)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == packingReceipt.current)

        let completionReceipt = try MinderOverlayStore.setCompletionWithReceipt(
            true,
            for: activity,
            in: context,
            now: completionDate
        )

        #expect(completionReceipt.previous == packingReceipt.current)
        #expect(completionReceipt.current.isComplete)
        #expect(completionReceipt.current.packedItems == ["Leotard"])
        #expect(completionReceipt.current.updatedAt == completionDate)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == completionReceipt.current)
    }

    @Test @MainActor func importedAttentionReceiptCapturesExactFullBeforeAndAfterOverlays() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let originalDate = activity.start
        let changedDate = activity.start.addingTimeInterval(60)

        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this local note"]),
            for: activity,
            in: context,
            now: originalDate
        )
        let original = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        let receipt = try MinderOverlayStore.setAttentionWithReceipt(
            .hiddenToday,
            for: activity,
            in: context,
            now: changedDate
        )

        #expect(receipt.previous == original)
        #expect(receipt.current.attentionOverride == .hiddenToday)
        #expect(receipt.current.localNotes == ["Keep this local note"])
        #expect(receipt.current.updatedAt == changedDate)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == receipt.current)

        _ = try MinderOverlayStore.setCompletionWithReceipt(
            true,
            for: activity,
            in: context,
            now: changedDate.addingTimeInterval(60)
        )
        let current = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )
        // This exact comparison is the material a caller needs to refuse a
        // stale Undo rather than restore `receipt.previous` over completion.
        #expect(current != receipt.current)
    }

    @Test @MainActor func importedAttentionLegacyAPIReturnsPreviousOverlay() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        #expect(try MinderOverlayStore.setAttention(.hiddenToday, for: activity, in: context) == nil)
        let previous = try #require(
            try MinderOverlayStore.setAttention(.priority, for: activity, in: context)
        )

        #expect(previous.attentionOverride == .hiddenToday)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.attentionOverride == .priority)
    }

    @Test @MainActor func importedAttentionSaveFailureRollsBackFirstOverlayInsertion() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setAttentionWithReceipt(
                .hiddenToday,
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        #expect(!context.hasChanges)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func importedAttentionSaveFailureRollsBackExistingStateBeforeUnrelatedSave() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let unrelated = PilotFixtures.activities[1]
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Keep this local note"]),
            for: activity,
            in: context,
            now: activity.start
        )
        let original = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        )

        #expect(throws: OverlayPersistenceFailure.expected) {
            try MinderOverlayStore.setAttentionWithReceipt(
                .hiddenToday,
                for: activity,
                in: context,
                persist: { _ in throw OverlayPersistenceFailure.expected }
            )
        }

        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Unrelated later save"]),
            for: unrelated,
            in: context,
            now: unrelated.start
        )

        #expect(!context.hasChanges)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == original)
        #expect(try MinderOverlayStore.overlay(for: unrelated.id, in: context)?.localNotes == ["Unrelated later save"])
    }

    @Test @MainActor func localDetailReceiptsReturnExactSavedSnapshots() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let packingDate = activity.start
        let detailDate = activity.start.addingTimeInterval(30)
        let removalDate = activity.start.addingTimeInterval(60)
        let packingReceipt = try MinderOverlayStore.setPackedItemsWithReceipt(
            ["Water bottle"],
            for: activity,
            in: context,
            now: packingDate
        )

        let saveReceipt = try MinderOverlayStore.saveLocalDetailsWithReceipt(
            .init(
                arrivalInstructions: "Use the east entrance.",
                people: ["Maya"],
                localNotes: ["Bring the signed form."],
                reminders: ["Leave at 3:15."],
                tasks: ["Text the caregiver."]
            ),
            for: activity,
            in: context,
            now: detailDate
        )

        #expect(saveReceipt.previous == packingReceipt.current)
        #expect(saveReceipt.current.detailText == "Use the east entrance.")
        #expect(saveReceipt.current.localPeople == ["Maya"])
        #expect(saveReceipt.current.localNotes == ["Bring the signed form."])
        #expect(saveReceipt.current.localReminders == ["Leave at 3:15."])
        #expect(saveReceipt.current.localTasks == ["Text the caregiver."])
        #expect(saveReceipt.current.packedItems == ["Water bottle"])
        #expect(saveReceipt.current.updatedAt == detailDate)

        let removeReceipt = try #require(try MinderOverlayStore.removeLocalDetailsWithReceipt(
            for: activity,
            in: context,
            now: removalDate
        ))

        #expect(removeReceipt.previous == saveReceipt.current)
        #expect(removeReceipt.current.detailText.isEmpty)
        #expect(removeReceipt.current.localPeople.isEmpty)
        #expect(removeReceipt.current.localNotes.isEmpty)
        #expect(removeReceipt.current.localReminders.isEmpty)
        #expect(removeReceipt.current.localTasks.isEmpty)
        #expect(removeReceipt.current.packedItems == ["Water bottle"])
        #expect(removeReceipt.current.updatedAt == removalDate)
        #expect(MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        ) == removeReceipt.current)
    }

    @Test @MainActor func importedPackingPersistsAcrossAContextReloadWithoutChangingOtherLocalDetails() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let overlay = try MinderOverlayStore.save(
            detailText: "Use the east entrance — ring twice.",
            for: activity,
            in: context
        )
        overlay.isComplete = true
        overlay.reviewState = .needsReview
        overlay.reviewReason = .missingOccurrence
        try context.save()

        let previous = try MinderOverlayStore.setPackedItems(
            ["Leotard", "Water bottle"],
            for: activity,
            in: context,
            now: activity.start
        )
        let beforePacking = try #require(previous)
        #expect(beforePacking.detailText == "Use the east entrance — ring twice.")
        #expect(beforePacking.isComplete)
        #expect(beforePacking.reviewState == .needsReview)

        let reloadedContext = ModelContext(container)
        let reloaded = try #require(try MinderOverlayStore.overlay(for: activity.id, in: reloadedContext))
        #expect(reloaded.packedItems == ["Leotard", "Water bottle"])
        #expect(reloaded.detailText == "Use the east entrance — ring twice.")
        #expect(reloaded.isComplete)
        #expect(reloaded.reviewState == .needsReview)
        #expect(reloaded.reviewReason == .missingOccurrence)
    }

    @Test @MainActor func importedPackingIsIsolatedToTheExactDatedOccurrence() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let repeated = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: activity.id.calendarIdentifier,
                sourceEventIdentifier: activity.id.sourceEventIdentifier,
                occurrenceStart: activity.id.occurrenceStart.addingTimeInterval(86_400)
            ),
            childName: activity.childName,
            emoji: activity.emoji,
            color: activity.color,
            title: activity.title,
            start: activity.start.addingTimeInterval(86_400),
            end: activity.end.addingTimeInterval(86_400),
            locationName: activity.locationName,
            locationAddress: activity.locationAddress,
            packingItems: activity.packingItems,
            notes: activity.notes,
            sourceCalendarTitle: activity.sourceCalendarTitle
        )

        try MinderOverlayStore.setPackedItems(["Leotard"], for: activity, in: context)
        try MinderOverlayStore.setPackedItems(["Water bottle"], for: repeated, in: context)

        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.packedItems == ["Leotard"])
        #expect(try MinderOverlayStore.overlay(for: repeated.id, in: context)?.packedItems == ["Water bottle"])
    }

    @Test @MainActor func togglingImportedPackingOnAndOffStoresOnlyOneItemState() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        let created = try MinderOverlayStore.togglePackedItem("Leotard", for: activity, in: context)
        #expect(created == nil)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.packedItems == ["Leotard"])

        let previous = try MinderOverlayStore.togglePackedItem("Leotard", for: activity, in: context)
        let beforeToggleOff = try #require(previous)
        #expect(beforeToggleOff.packedItems == ["Leotard"])
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.packedItems == [])
    }

    @Test @MainActor func importedPackingUndoRestoresTheCompletePreviousOverlay() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let overlay = try MinderOverlayStore.save(detailText: "Bring the signed form.", for: activity, in: context)
        overlay.packedItems = ["Water bottle"]
        overlay.isComplete = true
        try context.save()
        let original = MinderOverlayStore.snapshot(of: overlay)

        let previous = try MinderOverlayStore.setPackedItems(["Leotard"], for: activity, in: context)
        try MinderOverlayStore.restore(try #require(previous), in: context)

        let restored = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        #expect(MinderOverlayStore.snapshot(of: restored) == original)
    }

    @Test @MainActor func importedPackingUpgradesLegacyDetailOnlyOverlaysWithoutLosingTheirText() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        try MinderOverlayStore.save(detailText: "Legacy local detail", for: activity.id, in: context)
        try MinderOverlayStore.setPackedItems(["Leotard", "Leotard"], for: activity, in: context)

        let overlay = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        #expect(overlay.detailText == "Legacy local detail")
        #expect(overlay.packedItems == ["Leotard"])
        #expect(overlay.calendarIdentifier == activity.id.calendarIdentifier)
        #expect(overlay.sourceEventIdentifier == activity.id.sourceEventIdentifier)
        #expect(overlay.occurrenceStart == activity.id.occurrenceStart)
    }

    @Test @MainActor func removingImportedDetailPreservesPackingCompletionAndReviewState() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let overlay = try MinderOverlayStore.save(detailText: "Use the east entrance.", for: activity, in: context)
        overlay.packedItems = ["Leotard"]
        overlay.isComplete = true
        overlay.reviewState = .needsReview
        overlay.reviewReason = .missingOccurrence
        try context.save()

        let previous = try #require(
            try MinderOverlayStore.removeDetail(for: activity, in: context, now: activity.end)
        )
        let saved = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))

        #expect(previous.detailText == "Use the east entrance.")
        #expect(saved.detailText.isEmpty)
        #expect(saved.packedItems == ["Leotard"])
        #expect(saved.isComplete)
        #expect(saved.reviewState == .needsReview)
        #expect(saved.reviewReason == .missingOccurrence)
        #expect(saved.calendarIdentifier == activity.id.calendarIdentifier)
        #expect(saved.sourceEventIdentifier == activity.id.sourceEventIdentifier)
        #expect(saved.occurrenceStart == activity.id.occurrenceStart)
    }

    @Test @MainActor func undoImportedDetailEditRestoresCompleteOverlaySnapshot() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let overlay = try MinderOverlayStore.save(detailText: "Original detail", for: activity, in: context)
        overlay.packedItems = ["Water bottle"]
        overlay.isComplete = true
        overlay.reviewState = .keptAsNote
        overlay.reviewReason = .missingOccurrence
        try context.save()
        let original = MinderOverlayStore.snapshot(of: overlay)

        let previous = try #require(
            try MinderOverlayStore.setDetailText("Updated detail", for: activity, in: context, now: activity.end)
        )
        #expect(previous == original)
        try MinderOverlayStore.restore(previous, in: context)

        let restored = try #require(try MinderOverlayStore.overlay(for: activity.id, in: context))
        #expect(MinderOverlayStore.snapshot(of: restored) == original)
    }

    @Test @MainActor func firstDetailUndoCanRemoveOnlyTheNewOverlay() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]

        let previous = try MinderOverlayStore.setDetailText(
            "First local detail",
            for: activity,
            in: context,
            now: activity.end
        )
        #expect(previous == nil)
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) != nil)

        let removed = try MinderOverlayStore.removeSnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            in: context
        )
        #expect(removed?.detailText == "First local detail")
        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context) == nil)
    }

    @Test @MainActor func importedDetailRemainsScopedToExactDatedOccurrence() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let activity = PilotFixtures.activities[0]
        let repeated = ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: activity.id.calendarIdentifier,
                sourceEventIdentifier: activity.id.sourceEventIdentifier,
                occurrenceStart: activity.id.occurrenceStart.addingTimeInterval(86_400)
            ),
            childName: activity.childName,
            emoji: activity.emoji,
            color: activity.color,
            title: activity.title,
            start: activity.start.addingTimeInterval(86_400),
            end: activity.end.addingTimeInterval(86_400),
            locationName: activity.locationName,
            locationAddress: activity.locationAddress,
            packingItems: activity.packingItems,
            notes: activity.notes,
            sourceCalendarTitle: activity.sourceCalendarTitle
        )

        try MinderOverlayStore.setDetailText("First occurrence", for: activity, in: context)
        try MinderOverlayStore.setDetailText("Repeated occurrence", for: repeated, in: context)
        try MinderOverlayStore.removeDetail(for: activity, in: context)

        #expect(try MinderOverlayStore.overlay(for: activity.id, in: context)?.detailText == "")
        #expect(try MinderOverlayStore.overlay(for: repeated.id, in: context)?.detailText == "Repeated occurrence")
    }

    @Test @MainActor func editingUpdatesTheExistingOverlayInsteadOfCreatingAnother() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let identity = PilotFixtures.activities[0].id

        try MinderOverlayStore.save(detailText: "Use the east entrance", for: identity, in: context)
        try MinderOverlayStore.save(detailText: "Use the west entrance", for: identity, in: context)

        let descriptor = FetchDescriptor<MinderOverlay>()
        let overlays = try context.fetch(descriptor)
        #expect(overlays.count == 1)
        #expect(overlays.first?.detailText == "Use the west entrance")
    }

    @Test @MainActor func removingAChangeLeavesNoOverlayForTheOccurrence() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let identity = PilotFixtures.activities[0].id

        try MinderOverlayStore.save(detailText: "Use the east entrance", for: identity, in: context)
        let removedText = try MinderOverlayStore.remove(for: identity, in: context)

        #expect(removedText == "Use the east entrance")
        #expect(try MinderOverlayStore.overlay(for: identity, in: context) == nil)
    }

    @Test @MainActor func undoAfterRemovalRestoresTheExactText() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let identity = PilotFixtures.activities[0].id
        let original = "Use the east entrance — ring twice.  Wait by Mat 3."

        try MinderOverlayStore.save(detailText: original, for: identity, in: context)
        let removalResult = try MinderOverlayStore.remove(for: identity, in: context)
        let removedText = try #require(removalResult)
        try MinderOverlayStore.save(detailText: removedText, for: identity, in: context)

        #expect(try MinderOverlayStore.overlay(for: identity, in: context)?.detailText == original)
    }

    @Test @MainActor func removingOneDatedOccurrenceLeavesTheRepeatedOccurrenceAlone() throws {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let first = PilotFixtures.activities[0].id
        let repeated = ActivityIdentity(
            calendarIdentifier: first.calendarIdentifier,
            sourceEventIdentifier: first.sourceEventIdentifier,
            occurrenceStart: first.occurrenceStart.addingTimeInterval(86_400)
        )

        try MinderOverlayStore.save(detailText: "First occurrence", for: first, in: context)
        try MinderOverlayStore.save(detailText: "Repeated occurrence", for: repeated, in: context)
        try MinderOverlayStore.remove(for: first, in: context)

        #expect(try MinderOverlayStore.overlay(for: first, in: context) == nil)
        #expect(try MinderOverlayStore.overlay(for: repeated, in: context)?.detailText == "Repeated occurrence")
    }

    @Test @MainActor func removingAMissingOverlayReturnsNoUndoPayload() throws {
        let container = try inMemoryContainer()
        let identity = PilotFixtures.activities[0].id

        #expect(try MinderOverlayStore.remove(for: identity, in: container.mainContext) == nil)
    }

    @Test func calendarCoordinatesBecomeAnExactDestination() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let occurrence = CalendarOccurrenceMapper.occurrence(from: CalendarEventSnapshot(
            calendarIdentifier: "test",
            calendarTitle: "Minder test",
            calendarItemIdentifier: "event",
            title: "Practice",
            start: start,
            end: start.addingTimeInterval(3_600),
            originalOccurrenceStart: nil,
            location: "North Field",
            locationLatitude: 41.881,
            locationLongitude: -87.623,
            isAllDay: false,
            isCanceled: false
        ))

        #expect(occurrence.exactDestination?.name == "North Field")
        #expect(occurrence.exactDestination?.latitude == 41.881)
    }

    @Test func aTypedLocationWithoutCoordinatesIsNotGuessed() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let occurrence = CalendarOccurrenceMapper.occurrence(from: CalendarEventSnapshot(
            calendarIdentifier: "test",
            calendarTitle: "Minder test",
            calendarItemIdentifier: "event",
            title: "Practice",
            start: start,
            end: start.addingTimeInterval(3_600),
            originalOccurrenceStart: nil,
            location: "North Field",
            isAllDay: false,
            isCanceled: false
        ))

        #expect(occurrence.exactDestination == nil)
    }

    @Test func leaveAlertUsesFreshEstimateAndStableOccurrenceIdentity() throws {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let activity = ActivityOccurrence(
            id: ActivityIdentity(calendarIdentifier: "cal", sourceEventIdentifier: "event", occurrenceStart: now.addingTimeInterval(7_200)),
            childName: "Unassigned",
            emoji: "calendar",
            color: .lavender,
            title: "Practice",
            start: now.addingTimeInterval(7_200),
            end: now.addingTimeInterval(10_800),
            locationName: "North Field",
            locationAddress: nil,
            packingItems: [],
            notes: [],
            exactDestination: ExactDestination(name: "North Field", displayAddress: nil, latitude: 41.881, longitude: -87.623)
        )
        let estimate = TravelEstimate(
            occurrenceKey: activity.id.occurrenceKey,
            destinationFingerprint: activity.exactDestination!.fingerprintSource,
            expectedTravelSeconds: 1_200,
            distanceMeters: 12_000,
            expectedDepartureDate: now.addingTimeInterval(5_700),
            expectedArrivalDate: now.addingTimeInterval(6_900),
            calculatedAt: now
        )

        let first = try LeaveAlertPlanner.plan(activity: activity, estimate: estimate, now: now)
        let second = try LeaveAlertPlanner.plan(activity: activity, estimate: estimate, now: now)

        #expect(first.deliveryDate == now.addingTimeInterval(5_400))
        #expect(first.notificationIdentifier == second.notificationIdentifier)
    }

    @Test @MainActor func savingARecalculatedAlertReplacesItsLocalReceipt() throws {
        let schema = Schema([LeaveAlertReceipt.self])
        let container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)]
        )
        let initial = LeaveAlertPlan(
            occurrenceKey: "occurrence",
            notificationIdentifier: "stable",
            activityTitle: "Practice",
            leaveBy: Date(timeIntervalSince1970: 2_000),
            arrivalTarget: Date(timeIntervalSince1970: 2_300),
            deliveryDate: Date(timeIntervalSince1970: 1_700),
            travelSeconds: 600,
            estimateCalculatedAt: Date(timeIntervalSince1970: 1_000),
            sourceStart: Date(timeIntervalSince1970: 2_400),
            destinationFingerprint: "1|1",
            calendarIdentifier: "calendar"
        )
        let updated = LeaveAlertPlan(
            occurrenceKey: "occurrence",
            notificationIdentifier: "stable",
            activityTitle: "Practice",
            leaveBy: Date(timeIntervalSince1970: 2_200),
            arrivalTarget: Date(timeIntervalSince1970: 2_400),
            deliveryDate: Date(timeIntervalSince1970: 1_900),
            travelSeconds: 800,
            estimateCalculatedAt: Date(timeIntervalSince1970: 1_200),
            sourceStart: Date(timeIntervalSince1970: 2_500),
            destinationFingerprint: "2|2",
            calendarIdentifier: "calendar"
        )

        try LeaveAlertReceiptStore.save(initial, in: container.mainContext)
        try LeaveAlertReceiptStore.save(updated, in: container.mainContext)

        let receipts = try container.mainContext.fetch(FetchDescriptor<LeaveAlertReceipt>())
        #expect(receipts.count == 1)
        #expect(receipts.first?.deliveryDate == updated.deliveryDate)
    }

    @MainActor
    private func inMemoryContainer() throws -> ModelContainer {
        let schema = Schema([MinderOverlay.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func overlaySnapshot(for activity: ActivityOccurrence) -> MinderOverlaySnapshot {
        MinderOverlaySnapshot(
            occurrenceKey: activity.id.occurrenceKey,
            detailText: "Use the east entrance",
            packedItems: [],
            isComplete: false,
            updatedAt: activity.start,
            calendarIdentifier: activity.id.calendarIdentifier,
            sourceEventIdentifier: activity.id.sourceEventIdentifier,
            occurrenceStart: activity.id.occurrenceStart,
            sourceTitle: activity.title,
            sourceCalendarTitle: activity.sourceCalendarTitle,
            reviewState: .linked,
            reviewReason: nil
        )
    }

    @MainActor
    private func reviewedReattachmentFixture() throws -> (
        container: ModelContainer,
        context: ModelContext,
        stale: ActivityOccurrence,
        current: ActivityOccurrence,
        candidate: OverlayReviewCandidate
    ) {
        let container = try inMemoryContainer()
        let context = container.mainContext
        let stale = PilotFixtures.activities[0]
        let current = activity(from: stale, sourceEventIdentifier: "replacement-event")
        _ = try MinderOverlayStore.saveLocalDetails(
            .init(localNotes: ["Review snapshot"]),
            for: stale,
            in: context,
            now: stale.start
        )
        let source = MinderOverlayStore.snapshot(
            of: try #require(try MinderOverlayStore.overlay(for: stale.id, in: context))
        )
        let candidate = try #require(OverlayReviewClassifier.candidates(
            overlays: [source],
            occurrences: [current],
            selectedCalendarIDs: [stale.id.calendarIdentifier],
            unavailableCalendarIDs: [],
            queriedInterval: DateInterval(
                start: stale.start.addingTimeInterval(-60),
                end: stale.end.addingTimeInterval(60)
            )
        ).first)
        return (container, context, stale, current, candidate)
    }

    private func activity(
        from source: ActivityOccurrence,
        sourceEventIdentifier: String,
        calendarIdentifier: String? = nil,
        title: String? = nil,
        start: Date? = nil
    ) -> ActivityOccurrence {
        let occurrenceStart = start ?? source.id.occurrenceStart
        return ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: calendarIdentifier ?? source.id.calendarIdentifier,
                sourceEventIdentifier: sourceEventIdentifier,
                occurrenceStart: occurrenceStart
            ),
            childName: source.childName,
            emoji: source.emoji,
            color: source.color,
            title: title ?? source.title,
            start: occurrenceStart,
            end: occurrenceStart.addingTimeInterval(source.end.timeIntervalSince(source.start)),
            locationName: source.locationName,
            locationAddress: source.locationAddress,
            packingItems: source.packingItems,
            notes: source.notes,
            sourceCalendarTitle: source.sourceCalendarTitle,
            isAllDay: source.isAllDay,
            sourceStatus: source.sourceStatus,
            exactDestination: source.exactDestination
        )
    }
}

private enum OverlayPersistenceFailure: Error {
    case expected
}

@MainActor
private final class FakeCalendarReader: CalendarReading {
    var access: CalendarAccessState
    var lastSelectedCalendarIDs: Set<String>?
    var calendars: [CalendarChoice]
    var unavailableCalendarIDs: Set<String>
    var occurrences: [ActivityOccurrence]

    init(
        access: CalendarAccessState,
        calendars: [CalendarChoice] = [CalendarChoice(id: "family-calendar", title: "Family", sourceTitle: "iCloud")],
        unavailableCalendarIDs: Set<String> = [],
        occurrences: [ActivityOccurrence] = []
    ) {
        self.access = access
        self.calendars = calendars
        self.unavailableCalendarIDs = unavailableCalendarIDs
        self.occurrences = occurrences
    }

    func accessState() -> CalendarAccessState { access }

    func requestEventReadAccess() async throws -> CalendarAccessState { access }

    func availableCalendars() throws -> [CalendarChoice] {
        guard access == .fullAccess else { return [] }
        return calendars
    }

    func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh {
        lastSelectedCalendarIDs = selectedCalendarIDs
        return CalendarRefresh(
            fetchedAt: .now,
            eventStoreIdentifier: "test-store",
            queriedInterval: interval,
            selectedCalendarIDs: selectedCalendarIDs,
            occurrences: occurrences,
            unavailableCalendarIDs: unavailableCalendarIDs.intersection(selectedCalendarIDs)
        )
    }
}
