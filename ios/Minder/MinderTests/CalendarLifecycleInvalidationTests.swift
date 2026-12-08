import Foundation
import Testing
@testable import Minder

@MainActor
struct CalendarLifecycleInvalidationTests {
    @Test func storeChangeBurstRefetchesOnceAndReplacesTheReceipt() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        #expect(fixture.reader.refreshCount == 1)
        let firstReceipt = try #require(fixture.model.lastCalendarRefresh)

        fixture.reader.emitStoreChange()
        // The receipt is dropped at once; the displayed state is not.
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .storeChanged)
        #expect(fixture.model.hasCompletedConnectedRefresh)
        #expect(fixture.model.isConnected)
        fixture.reader.emitStoreChange()
        fixture.reader.emitStoreChange()

        await fixture.model.pendingStoreChangeRefresh?.value

        #expect(fixture.reader.refreshCount == 2)
        let replacement = try #require(fixture.model.lastCalendarRefresh)
        #expect(replacement.fetchedAt > firstReceipt.fetchedAt)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .active)
        #expect(fixture.model.hasCompletedConnectedRefresh)
        #expect(fixture.model.pendingStoreChangeRefresh == nil)
    }

    @Test func storeChangeMovesARescheduledOccurrenceWithoutLeavingTheOriginal() async throws {
        let fixture = try makeFixture()
        let original = Date(timeIntervalSince1970: 1_800_000_000)
        fixture.reader.occurrences = [Self.occurrence(start: original)]
        await fixture.model.prepare()
        #expect(fixture.model.connectedActivities.map(\.start) == [original])

        let moved = original.addingTimeInterval(86_400)
        fixture.reader.occurrences = [Self.occurrence(start: moved)]
        fixture.reader.emitStoreChange()
        // Until the replacement read lands, Today keeps the last known occurrence.
        #expect(fixture.model.connectedActivities.map(\.start) == [original])

        await fixture.model.pendingStoreChangeRefresh?.value

        #expect(fixture.model.connectedActivities.count == 1)
        #expect(fixture.model.connectedActivities.map(\.start) == [moved])
    }

    @Test func storeChangeRefetchFailureReportsAndDoesNotReuseTheReceipt() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        fixture.reader.shouldFailRefresh = true

        fixture.reader.emitStoreChange()
        await fixture.model.pendingStoreChangeRefresh?.value

        #expect(fixture.reader.refreshCount == 2)
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .refreshFailed)
        #expect(fixture.model.errorMessage != nil)
    }

    @Test func storeChangeWhileSuspendedInvalidatesWithoutReading() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        fixture.model.suspendCalendarRefresh()

        fixture.reader.emitStoreChange()
        await fixture.model.pendingStoreChangeRefresh?.value

        #expect(fixture.reader.refreshCount == 1)
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .suspended)
        #expect(fixture.model.pendingStoreChangeRefresh == nil)
    }

    @Test func suspensionCancelsAScheduledStoreChangeRead() async throws {
        let suite = "CalendarLifecycleInvalidationTests.suspend.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["work"], forKey: CalendarSetupModel.selectionKey)
        let reader = LifecycleReader()
        let model = CalendarSetupModel(reader: reader, defaults: defaults, storeChangeCoalescingInterval: .seconds(60))
        await model.prepare()

        reader.emitStoreChange()
        let scheduled = try #require(model.pendingStoreChangeRefresh)
        model.suspendCalendarRefresh()
        await scheduled.value

        #expect(reader.refreshCount == 1)
        #expect(model.trustedDayFreshnessLifecycle == .suspended)
        #expect(model.pendingStoreChangeRefresh == nil)
    }

    @Test func aCancelledReadNeverClearsTheNewerScheduledRead() async throws {
        // Two changes in a row. The first scheduled read is superseded and must
        // neither read nor drop the reference to the second.
        let fixture = try makeFixture()
        await fixture.model.prepare()

        fixture.reader.emitStoreChange()
        let first = try #require(fixture.model.pendingStoreChangeRefresh)
        fixture.reader.emitStoreChange()
        let second = try #require(fixture.model.pendingStoreChangeRefresh)
        #expect(first != second)

        await first.value
        await second.value
        // prepare() read once; the burst reads once more. A read by the
        // superseded task would make it three.
        #expect(fixture.reader.refreshCount == 2)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .active)
        #expect(fixture.model.pendingStoreChangeRefresh == nil)
    }

    @Test func storeChangeAfterAccessLossDoesNotRead() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        fixture.reader.access = .denied
        await fixture.model.prepare()
        #expect(fixture.model.trustedDayFreshnessLifecycle == .permissionLost)

        fixture.reader.emitStoreChange()
        await fixture.model.pendingStoreChangeRefresh?.value

        #expect(fixture.reader.refreshCount == 1)
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.connectedActivities.isEmpty)
    }

    @Test func refreshInvalidatesBeforeReadAndFailureCannotReuseReceipt() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        fixture.reader.beforeRefresh = { #expect(fixture.model.lastCalendarRefresh == nil) }
        fixture.reader.shouldFailRefresh = true

        await fixture.model.refresh()

        #expect(fixture.reader.refreshCount == 2)
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .refreshFailed)
    }

    @Test func permissionSelectionAndSuspensionInvalidateTheReceipt() async throws {
        let fixture = try makeFixture()
        await fixture.model.prepare()
        fixture.model.toggleCalendar("extra")
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .selectionChanged)

        await fixture.model.refresh()
        fixture.model.suspendCalendarRefresh()
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .suspended)

        fixture.reader.access = .denied
        await fixture.model.prepare()
        #expect(fixture.model.lastCalendarRefresh == nil)
        #expect(fixture.model.trustedDayFreshnessLifecycle == .permissionLost)
    }

    @Test func observerHandlerIsReleasedWithTheModel() async throws {
        let suite = "CalendarLifecycleInvalidationTests.cleanup.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let reader = LifecycleReader()
        weak var released: CalendarSetupModel?
        var pending: Task<Void, Never>?
        do {
            let model = CalendarSetupModel(reader: reader, defaults: defaults, storeChangeCoalescingInterval: .seconds(60))
            released = model
            #expect(reader.storeChangeHandler != nil)
            reader.emitStoreChange()
            pending = model.pendingStoreChangeRefresh
        }
        await Task.yield()
        #expect(released == nil)
        #expect(reader.storeChangeHandler == nil)
        // The scheduled read is cancelled with the model instead of outliving it.
        await pending?.value
        #expect(reader.refreshCount == 0)
    }

    private func makeFixture() throws -> (model: CalendarSetupModel, reader: LifecycleReader) {
        let suite = "CalendarLifecycleInvalidationTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.set(["work"], forKey: CalendarSetupModel.selectionKey)
        let reader = LifecycleReader()
        return (CalendarSetupModel(reader: reader, defaults: defaults, storeChangeCoalescingInterval: .zero), reader)
    }

    private static func occurrence(start: Date) -> ActivityOccurrence {
        ActivityOccurrence(
            id: ActivityIdentity(
                calendarIdentifier: "work",
                sourceEventIdentifier: "weekly-sync",
                occurrenceStart: start
            ),
            childName: "Unassigned",
            emoji: "📅",
            color: .lavender,
            title: "Weekly sync",
            start: start,
            end: start.addingTimeInterval(3_600),
            locationName: nil,
            locationAddress: nil,
            packingItems: [],
            notes: [],
            sourceCalendarTitle: "Work"
        )
    }

    private final class LifecycleReader: CalendarStoreChangeObserving {
        var access: CalendarAccessState = .fullAccess
        var refreshCount = 0
        var shouldFailRefresh = false
        var occurrences: [ActivityOccurrence] = []
        var beforeRefresh: (() -> Void)?
        var storeChangeHandler: (@MainActor () -> Void)?

        func setStoreChangeHandler(_ handler: (@MainActor () -> Void)?) { storeChangeHandler = handler }
        func emitStoreChange() { storeChangeHandler?() }
        func accessState() -> CalendarAccessState { access }
        func requestEventReadAccess() async throws -> CalendarAccessState { access }
        func availableCalendars() throws -> [CalendarChoice] {
            [.init(id: "work", title: "Work", sourceTitle: "iCloud"), .init(id: "extra", title: "Extra", sourceTitle: "iCloud")]
        }
        func refresh(selectedCalendarIDs: Set<String>, interval: DateInterval) throws -> CalendarRefresh {
            beforeRefresh?()
            refreshCount += 1
            if shouldFailRefresh { throw FixtureError.failed }
            return .init(fetchedAt: Date(timeIntervalSince1970: 1_800_000_000 + Double(refreshCount)), eventStoreIdentifier: "test-store", queriedInterval: interval, selectedCalendarIDs: selectedCalendarIDs, occurrences: occurrences, unavailableCalendarIDs: [])
        }
    }

    private enum FixtureError: Error { case failed }
}
