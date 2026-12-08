import Foundation
import XCTest
@testable import Minder

final class DayViewPreferenceStoreTests: XCTestCase {
    func testPersistsOnlySavedViewsAndRestoresActiveSavedView() throws {
        let work = source(id: "work", name: "Work calendar")
        let family = source(id: "family", name: "Family calendar")
        let saved = view(name: "Work", membership: .exact([work.id]), order: 4)
        let storage = InMemoryDayViewPreferenceStore()
        let controller = DayViewPreferenceController(store: storage)

        try controller.save(savedDayViews: [saved], activeSavedViewID: saved.id)
        let restored = DayViewPreferenceController(store: storage)
        let dayViewStore = restored.makeDayViewStore(configuredSources: [work, family])

        XCTAssertEqual(storage.persisted.savedDayViews, [saved])
        XCTAssertEqual(storage.persisted.activeSavedViewID, saved.id)
        XCTAssertEqual(dayViewStore.activeDayViewID, saved.id)
        XCTAssertEqual(dayViewStore.dayViews.map(\.kind), [.builtInAllSources, .saved])
        XCTAssertEqual(dayViewStore.includedSourceIDs, [work.id])
    }

    func testNilActiveSavedViewMeansRuntimeAllSourcesAndBuiltInViewsCannotPersist() throws {
        let work = source(id: "work", name: "Work calendar")
        let saved = view(name: "Work", membership: .exact([work.id]), order: 1)
        let storage = InMemoryDayViewPreferenceStore()
        let controller = DayViewPreferenceController(store: storage)

        try controller.save(savedDayViews: [saved], activeSavedViewID: nil)
        XCTAssertEqual(controller.makeDayViewStore(configuredSources: [work]).activeDayViewID, DayViewStore.allSourcesViewID)

        let builtIn = DayView(
            id: DayViewStore.allSourcesViewID,
            name: "All sources",
            kind: .builtInAllSources,
            membership: .allConfigured,
            sortOrder: 0,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
        XCTAssertThrowsError(try controller.save(savedDayViews: [builtIn], activeSavedViewID: nil))
        XCTAssertEqual(controller.state.savedDayViews, [saved])
    }

    func testReservedAllSourcesIDCannotPersistOrBroadenASavedView() throws {
        let work = source(id: "work", name: "Work calendar")
        let family = source(id: "family", name: "Family calendar")
        let collidingSaved = DayView(
            id: DayViewStore.allSourcesViewID,
            name: "Work only",
            kind: .saved,
            membership: .exact([work.id]),
            sortOrder: 1,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
        let storage = InMemoryDayViewPreferenceStore()
        let controller = DayViewPreferenceController(store: storage)

        XCTAssertThrowsError(try controller.save(savedDayViews: [collidingSaved], activeSavedViewID: collidingSaved.id))
        XCTAssertEqual(controller.state, .init())

        // A pre-existing malformed record is also ignored rather than allowed
        // to select the runtime All sources view through an ID collision.
        storage.persisted = DayViewPreferenceState(savedDayViews: [collidingSaved], activeSavedViewID: collidingSaved.id)
        let restored = DayViewPreferenceController(store: storage)
        let dayViewStore = restored.makeDayViewStore(configuredSources: [work, family])
        XCTAssertEqual(dayViewStore.activeDayViewID, DayViewStore.allSourcesViewID)
        XCTAssertEqual(dayViewStore.includedSourceIDs, [work.id, family.id])
        XCTAssertEqual(dayViewStore.dayViews.map(\.kind), [.builtInAllSources])
    }

    func testUnavailableSavedMemberStaysSelectedAndNeverBroadensScope() throws {
        let work = source(id: "work", name: "Work calendar")
        let removed = ConfiguredSourceScopeID(rawValue: "removed-calendar")
        let saved = view(name: "Work and old family", membership: .exact([work.id, removed]), order: 1)
        let storage = InMemoryDayViewPreferenceStore()
        let controller = DayViewPreferenceController(store: storage)
        try controller.save(savedDayViews: [saved], activeSavedViewID: saved.id)

        let restored = DayViewPreferenceController(store: storage)
        let dayViewStore = restored.makeDayViewStore(configuredSources: [work])

        XCTAssertEqual(dayViewStore.activeDayViewID, saved.id)
        XCTAssertEqual(dayViewStore.activeDayView?.membership, .exact([work.id, removed]))
        XCTAssertEqual(dayViewStore.includedSourceIDs, [work.id, removed])
        XCTAssertEqual(dayViewStore.excludedSourceCount, 0)
    }

    func testUnknownOrCorruptPreferenceFallsClosedToAllSourcesWithoutChangingCalendarSelection() throws {
        let work = source(id: "work", name: "Work calendar")
        let suite = "Minder.DayViewPreferenceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["calendar-is-still-selected"], forKey: CalendarSetupModel.selectionKey)

        let store = UserDefaultsDayViewPreferenceStore(defaults: defaults)
        let unsupported = DayViewPreferenceState(version: 999)
        try store.save(unsupported)
        let unsupportedController = DayViewPreferenceController(store: store)
        XCTAssertEqual(unsupportedController.makeDayViewStore(configuredSources: [work]).activeDayViewID, DayViewStore.allSourcesViewID)
        XCTAssertEqual(defaults.stringArray(forKey: CalendarSetupModel.selectionKey), ["calendar-is-still-selected"])

        defaults.set(Data("not-json".utf8), forKey: UserDefaultsDayViewPreferenceStore.defaultsKey)
        let corruptController = DayViewPreferenceController(store: store)
        XCTAssertEqual(corruptController.makeDayViewStore(configuredSources: [work]).activeDayViewID, DayViewStore.allSourcesViewID)
        XCTAssertEqual(defaults.stringArray(forKey: CalendarSetupModel.selectionKey), ["calendar-is-still-selected"])
    }

    func testFailedSaveAndResetLeavePersistedAndInMemoryStateUntouched() throws {
        let work = source(id: "work", name: "Work calendar")
        let saved = view(name: "Work", membership: .exact([work.id]), order: 1)
        let storage = InMemoryDayViewPreferenceStore()
        let controller = DayViewPreferenceController(store: storage)
        try controller.save(savedDayViews: [saved], activeSavedViewID: saved.id)
        let before = controller.state

        storage.shouldFailSave = true
        XCTAssertThrowsError(try controller.save(savedDayViews: [], activeSavedViewID: nil))
        XCTAssertEqual(controller.state, before)
        XCTAssertEqual(storage.persisted, before)
        XCTAssertThrowsError(try controller.reset())
        XCTAssertEqual(controller.state, before)
        XCTAssertEqual(storage.persisted, before)
    }

    func testResetClearsOnlyDayViewPreferences() throws {
        let work = source(id: "work", name: "Work calendar")
        let saved = view(name: "Work", membership: .exact([work.id]), order: 1)
        let suite = "Minder.DayViewPreferenceResetTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(["calendar"], forKey: CalendarSetupModel.selectionKey)
        defaults.set(true, forKey: "unrelated-preference")
        let controller = DayViewPreferenceController(store: UserDefaultsDayViewPreferenceStore(defaults: defaults))
        try controller.save(savedDayViews: [saved], activeSavedViewID: saved.id)

        try controller.reset()

        XCTAssertEqual(controller.state, .init())
        XCTAssertEqual(defaults.stringArray(forKey: CalendarSetupModel.selectionKey), ["calendar"])
        XCTAssertTrue(defaults.bool(forKey: "unrelated-preference"))
    }

    private func source(id: String, name: String) -> ConfiguredSourceScope {
        ConfiguredSourceScope(
            id: ConfiguredSourceScopeID(rawValue: id),
            adapterKind: .calendar,
            exactSourceIdentity: OpaqueSourceIdentity(rawValue: id),
            displayName: name
        )
    }

    private func view(name: String, membership: DayViewMembership, order: Int) -> DayView {
        DayView(
            id: DayViewID(rawValue: UUID()),
            name: name,
            kind: .saved,
            membership: membership,
            sortOrder: order,
            createdAt: .distantPast,
            updatedAt: .distantPast
        )
    }
}

private final class InMemoryDayViewPreferenceStore: DayViewPreferenceStoring {
    enum Failure: Error {
        case writeFailed
    }

    var persisted = DayViewPreferenceState()
    var shouldFailSave = false

    func load() throws -> DayViewPreferenceState {
        persisted
    }

    func save(_ state: DayViewPreferenceState) throws {
        guard !shouldFailSave else { throw Failure.writeFailed }
        persisted = state
    }
}
