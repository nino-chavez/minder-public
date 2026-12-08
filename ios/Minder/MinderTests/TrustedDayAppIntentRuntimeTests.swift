import Foundation
import Testing
@testable import Minder

struct TrustedDayAppIntentRuntimeTests {
    @Test func catalogHasOnlyBoundedReadOnlyDestinations() {
        #expect(Set(TrustedDayShortcutDestination.allCases) == [.today, .selectedDayView, .allSources])
        #expect(TrustedDayAppIntentCatalog.registeredDestinations == [.today, .selectedDayView, .allSources])
        #expect(TrustedDayShortcutDestination.today.rawValue == "today")
        #expect(TrustedDayShortcutDestination.selectedDayView.rawValue == "selectedDayView")
        #expect(TrustedDayShortcutDestination.allSources.rawValue == "allSources")
        #expect(Mirror(reflecting: TrustedDayAppIntentRoute(request: .openToday, visibleReason: "reason", returnRoute: .returnToAllSources)).children.compactMap(\.label).sorted() == ["request", "returnRoute", "visibleReason"])
    }

    @Test @MainActor func coldLaunchRefreshReadsOnlyThePersistedExactCurrentView() {
        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            let resolution = runtime.resolve(destination: .selectedDayView)
            #expect(openRoute(resolution)?.request == .openNamedDayView(target()))
            #expect(openRoute(resolution)?.returnRoute == .returnToAllSources)
            #expect(openRoute(resolution)?.visibleReason.contains("Work") == true)
        }
    }

    @Test @MainActor func missingStaleOrCorruptPersistedAuthorityFallsBackAndClearsQueuedRoute() {
        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            _ = runtime.resolve(destination: .selectedDayView)
            UserDefaults.standard.removeObject(forKey: UserDefaultsDayViewPreferenceStore.defaultsKey)
            // The queued Work route no longer matches; with no saved view the day
            // is All sources, so Today still opens.
            #expect(runtime.takePendingRoute() == nil)
            #expect(openRoute(runtime.resolve(destination: .today))?.request == .openToday)
        }

        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            _ = runtime.resolve(destination: .selectedDayView)
            write(.init(version: DayViewPreferenceState.currentVersion + 1, savedDayViews: [view()], activeSavedViewID: view().id))
            #expect(runtime.takePendingRoute() == nil)
        }

        withRawPersistedData(Data("corrupt".utf8)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            #expect(runtime.resolve(destination: .allSources) == .manualFallback(.unavailableNavigation))
        }
    }

    /// No saved Day view yet is the ordinary state on every install: the day is
    /// All sources, the default view (FP-17), so each Shortcut opens.
    @Test @MainActor func noSavedDayViewMeansAllSourcesAndEveryShortcutOpens() {
        withNoPersistedState {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            #expect(openRoute(runtime.resolve(destination: .today))?.request == .openToday)
            #expect(openRoute(runtime.resolve(destination: .allSources))?.request == .returnToAllSources)
            let current = openRoute(runtime.resolve(destination: .selectedDayView))
            #expect(current?.request == .returnToAllSources)
            #expect(current?.visibleReason.contains("All Sources") == true)
        }

        withPersistedState(state(active: nil)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            #expect(openRoute(runtime.resolve(destination: .selectedDayView))?.request == .returnToAllSources)
        }
    }

    @Test @MainActor func queuedRouteClearsWhenPersistedViewChangesOrCollides() {
        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            _ = runtime.resolve(destination: .selectedDayView)

            let changed = DayView(id: view().id, name: view().name, kind: .saved, membership: view().membership, sortOrder: 1, createdAt: view().createdAt, updatedAt: view().updatedAt.addingTimeInterval(1))
            write(state(saved: [changed], active: changed.id))
            #expect(runtime.takePendingRoute() == nil)

            write(state(saved: [view(), duplicateNameView()], active: view().id))
            #expect(runtime.resolve(destination: .selectedDayView) == .manualFallback(.changedOrCollidingDayView))
        }
    }

    @Test @MainActor func routesAreOneShotAndTodayAllSourcesHaveNoWriteAuthority() {
        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            #expect(openRoute(runtime.resolve(destination: .today))?.request == .openToday)
            let consumed = runtime.takePendingRoute()
            #expect(consumed?.returnRoute == .returnToAllSources)
            #expect(runtime.takePendingRoute() == nil)

            let allSources = openRoute(runtime.resolve(destination: .allSources))
            #expect(allSources?.request == .returnToAllSources)
            #expect(allSources?.returnRoute == .returnToAllSources)
            #expect(allSources?.visibleReason.contains("All Sources") == true)
        }
    }

#if DEBUG
    @Test @MainActor func productionFeatureOffClearsQueuedRouteAndFallsBack() {
        defer { TrustedDayAppIntentDebugControls.setProductionFlags(nil) }
        withPersistedState(state(active: view().id)) {
            let runtime = TrustedDayAppIntentRuntime()
            runtime.refreshAuthority()
            _ = runtime.resolve(destination: .selectedDayView)
            TrustedDayAppIntentDebugControls.setProductionFlags(.init())
            #expect(runtime.takePendingRoute() == nil)
            #expect(runtime.resolve(destination: .today) == .manualFallback(.unavailableNavigation))
        }
    }
#endif

    private func openRoute(_ resolution: TrustedDayAppIntentResolution) -> TrustedDayAppIntentRoute? {
        guard case let .open(route) = resolution else { return nil }
        return route
    }

    private func state(saved: [DayView]? = nil, active: DayViewID?) -> DayViewPreferenceState {
        .init(savedDayViews: saved ?? [view()], activeSavedViewID: active)
    }

    private func withPersistedState(_ value: DayViewPreferenceState, _ body: () -> Void) {
        withRawPersistedData(try! JSONEncoder().encode(value), body)
    }

    private func withRawPersistedData(_ value: Data, _ body: () -> Void) {
        let defaults = UserDefaults.standard
        let key = UserDefaultsDayViewPreferenceStore.defaultsKey
        let original = defaults.data(forKey: key)
        defer {
            if let original {
                defaults.set(original, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        defaults.set(value, forKey: key)
        body()
    }

    private func withNoPersistedState(_ body: () -> Void) {
        let defaults = UserDefaults.standard
        let key = UserDefaultsDayViewPreferenceStore.defaultsKey
        let original = defaults.data(forKey: key)
        defer {
            if let original {
                defaults.set(original, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        defaults.removeObject(forKey: key)
        body()
    }

    private func write(_ value: DayViewPreferenceState) {
        UserDefaults.standard.set(try! JSONEncoder().encode(value), forKey: UserDefaultsDayViewPreferenceStore.defaultsKey)
    }

    private func view() -> DayView {
        .init(id: .init(rawValue: uuid("AAAAAAAA-AAAA-AAAA-AAAA-AAAAAAAAAAAA")), name: "Work", kind: .saved, membership: .exact([.init(rawValue: "work")]), sortOrder: 1, createdAt: .distantPast, updatedAt: .distantPast)
    }

    private func duplicateNameView() -> DayView {
        .init(id: .init(rawValue: uuid("CCCCCCCC-CCCC-CCCC-CCCC-CCCCCCCCCCCC")), name: "Work", kind: .saved, membership: .exact([.init(rawValue: "family")]), sortOrder: 2, createdAt: .distantPast, updatedAt: .distantPast)
    }

    private func target() -> TrustedDayNamedDayViewTarget {
        let value = view()
        return .init(id: value.id, name: value.name, membership: value.membership, createdAt: value.createdAt, updatedAt: value.updatedAt)
    }

    private func uuid(_ raw: String) -> UUID { UUID(uuidString: raw)! }
}
