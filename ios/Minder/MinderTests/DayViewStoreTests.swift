import XCTest
@testable import Minder

final class DayViewStoreTests: XCTestCase {
    func testSavedWorkScopeContainsOnlyExactSourcesAndFiltersStaySeparate() {
        let all = makeView(name: "All sources", kind: .builtInAllSources, membership: .allConfigured, order: 0)
        let workSource = source(id: "work", name: "Work calendar")
        let familySource = source(id: "family", name: "Family calendar")
        let work = makeView(name: "Work", kind: .saved, membership: .exact([workSource.id]), order: 1)
        var store = DayViewStore(configuredSources: [workSource, familySource], dayViews: [all, work])

        store.send(.selectDayView(work.id))
        store.send(.setPerson("Nino"))
        store.send(.setRecordKind(.calendarEvent))

        XCTAssertEqual(store.includedSourceIDs, [workSource.id])
        XCTAssertEqual(store.excludedSourceCount, 1)
        XCTAssertEqual(store.temporaryFilters.person, "Nino")
        XCTAssertEqual(store.temporaryFilters.recordKind, .calendarEvent)
    }

    func testClearingTemporaryFiltersDoesNotChangeActiveDayView() {
        let all = makeView(name: "All sources", kind: .builtInAllSources, membership: .allConfigured, order: 0)
        let workSource = source(id: "work", name: "Work calendar")
        let work = makeView(name: "Work", kind: .saved, membership: .exact([workSource.id]), order: 1)
        var store = DayViewStore(configuredSources: [workSource], dayViews: [all, work], activeDayViewID: work.id)

        store.send(.setCategory("Meetings"))
        store.send(.clearTemporaryFilters)

        XCTAssertEqual(store.activeDayViewID, work.id)
        XCTAssertFalse(store.temporaryFilters.isActive)
    }

    func testReturnToAllSourcesNeverChangesConfiguredMembership() {
        let all = makeView(name: "All sources", kind: .builtInAllSources, membership: .allConfigured, order: 0)
        let workSource = source(id: "work", name: "Work calendar")
        let familySource = source(id: "family", name: "Family calendar")
        let work = makeView(name: "Work", kind: .saved, membership: .exact([workSource.id]), order: 1)
        var store = DayViewStore(configuredSources: [workSource, familySource], dayViews: [all, work], activeDayViewID: work.id)

        store.send(.returnToAllSources)

        XCTAssertEqual(store.activeDayViewID, all.id)
        XCTAssertEqual(store.includedSourceIDs, [workSource.id, familySource.id])
    }

    func testAllWorkAndFamilyPresentExactSourceCountsInAuthoredOrder() {
        let workSource = source(id: "work", name: "Work calendar")
        let familySource = source(id: "family", name: "Family calendar")
        let all = makeView(name: "All sources", kind: .builtInAllSources, membership: .allConfigured, order: 0)
        let work = makeView(name: "Work", kind: .saved, membership: .exact([workSource.id]), order: 1)
        let family = makeView(name: "Family", kind: .saved, membership: .exact([familySource.id]), order: 2)
        let store = DayViewStore(configuredSources: [workSource, familySource], dayViews: [family, all, work])

        let presentation = DayViewSelectionPresentation.make(store: store)
        XCTAssertEqual(presentation.map(\.name), ["All sources", "Work", "Family"])
        XCTAssertEqual(presentation.map(\.includedSourceCount), [2, 1, 1])
    }

    func testRestoringPreferencesBuildsAllSourcesAtRuntimeAndResetsTemporaryFilters() {
        let workSource = source(id: "work", name: "Work calendar")
        let familySource = source(id: "family", name: "Family calendar")
        let work = makeView(name: "Work", kind: .saved, membership: .exact([workSource.id]), order: 1)

        var firstLaunch = DayViewStore.restoringPreferences(
            configuredSources: [workSource, familySource],
            savedDayViews: [work],
            activeSavedViewID: work.id
        )
        firstLaunch.send(.setPerson("Nino"))
        let relaunched = DayViewStore.restoringPreferences(
            configuredSources: [workSource, familySource],
            savedDayViews: [work],
            activeSavedViewID: work.id
        )

        XCTAssertEqual(relaunched.activeDayViewID, work.id)
        XCTAssertFalse(relaunched.temporaryFilters.isActive)
        XCTAssertEqual(relaunched.dayViews.first?.id, DayViewStore.allSourcesViewID)
        XCTAssertEqual(relaunched.includedSourceIDs, [workSource.id])
    }

    func testRestoringPreferencesRejectsMalformedSavedViewsBeforeTheyCanBroadenScope() {
        let workSource = source(id: "work", name: "Work calendar")
        let familySource = source(id: "family", name: "Family calendar")
        let malformed = makeView(
            name: "Malformed saved view",
            kind: .saved,
            membership: .allConfigured,
            order: 1
        )

        let store = DayViewStore.restoringPreferences(
            configuredSources: [workSource, familySource],
            savedDayViews: [malformed],
            activeSavedViewID: malformed.id
        )

        XCTAssertEqual(store.activeDayViewID, DayViewStore.allSourcesViewID)
        XCTAssertEqual(store.dayViews.map(\.kind), [.builtInAllSources])
        XCTAssertEqual(store.includedSourceIDs, [workSource.id, familySource.id])
    }

    private func source(id: String, name: String) -> ConfiguredSourceScope {
        ConfiguredSourceScope(id: ConfiguredSourceScopeID(rawValue: id), adapterKind: .calendar, exactSourceIdentity: OpaqueSourceIdentity(rawValue: id), displayName: name)
    }

    private func makeView(name: String, kind: DayViewKind, membership: DayViewMembership, order: Int) -> DayView {
        DayView(id: DayViewID(rawValue: UUID()), name: name, kind: kind, membership: membership, sortOrder: order, createdAt: .distantPast, updatedAt: .distantPast)
    }
}
